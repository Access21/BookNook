import 'dart:convert';

import 'package:booknook/core/database/migrations.dart';
import 'package:booknook/core/services/network.dart';
import 'package:booknook/features/ebooks/data/catalog_cache.dart';
import 'package:booknook/features/ebooks/data/ebook_repository.dart';
import 'package:booknook/features/ebooks/data/open_library_free_books.dart';
import 'package:booknook/features/ebooks/domain/ebook_record.dart';
import 'package:booknook/features/ebooks/domain/free_ebook.dart';
import 'package:booknook/features/ebooks/ebook_providers.dart';
import 'package:booknook/features/library/data/book_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_database.dart';

Map<String, Object?> _openLibraryWork(int id, String title) => {
  'key': '/works/OL${id}W',
  'title': title,
  'author_name': ['Jane Austen'],
  'language': ['eng'],
  'subject': ['Courtship -- Fiction'],
  'cover_i': 777,
  'id_project_gutenberg': ['$id'],
};

String _openLibraryPage(String title, {int count = 64}) => jsonEncode({
  'numFound': count,
  'docs': [_openLibraryWork(1342, title)],
});

http.Response _json(String body) =>
    http.Response(body, 200, headers: {'content-type': 'application/json'});

EbookCatalog _catalog(String title, {int page = 1}) =>
    EbookCatalog.fromOpenLibrary(
      jsonDecode(_openLibraryPage(title)),
      page: page,
    );

void main() {
  group('saved catalog pages', () {
    test('a page survives a save and load unchanged', () {
      final original = _catalog('Pride and Prejudice', page: 3);
      final copy = EbookCatalog.fromJson(
        jsonDecode(jsonEncode(original.toJson())),
        savedAt: testNow,
      )!;
      expect(copy.page, 3);
      expect(copy.totalCount, 64);
      expect(copy.pageCount, 2);
      expect(copy.savedAt, testNow);
      final book = copy.books.single;
      final before = original.books.single;
      expect(book.id, before.id);
      expect(book.title, before.title);
      expect(book.authors, ['Jane Austen']);
      expect(book.textUrl, before.textUrl);
      expect(book.coverUrl, before.coverUrl);
      expect(book.genre, before.genre);
      expect(book.languageLabel, 'English');
    });

    test('unusable saved data is ignored', () {
      expect(EbookCatalog.fromJson(null), isNull);
      expect(EbookCatalog.fromJson({'v': 99}), isNull);
      expect(
        EbookCatalog.fromJson({'v': 1, 'page': 1, 'count': 1, 'books': []}),
        isNull,
      );
      expect(
        FreeEbook.fromJson({'id': 1, 'title': 'No text', 'text': null}),
        isNull,
      );
      expect(
        FreeEbook.fromJson({'id': 1, 'title': 'Insecure', 'text': 'http://x'}),
        isNull,
      );
    });

    test('pages stay fresh for a day', () {
      expect(CatalogCache.isFresh(testNow, testNow), isTrue);
      expect(
        CatalogCache.isFresh(testNow, testNow.add(const Duration(hours: 23))),
        isTrue,
      );
      expect(
        CatalogCache.isFresh(testNow, testNow.add(const Duration(hours: 25))),
        isFalse,
      );
      // A date in the future (clock changed) is treated as stale.
      expect(
        CatalogCache.isFresh(testNow.add(const Duration(days: 2)), testNow),
        isFalse,
      );
    });

    test('the database keeps saved pages and replaces old ones', () async {
      final db = await openTestDatabase();
      addTearDown(db.close);
      final cache = SqliteCatalogCache(db);
      final key = CatalogCache.popularKey(1);
      expect(await cache.read(key), isNull);

      await cache.write(key, _catalog('First'), testNow);
      final later = testNow.add(const Duration(hours: 1));
      await cache.write(key, _catalog('Second'), later);

      final saved = await cache.read(key);
      expect(saved!.books.single.title, 'Second');
      expect(saved.savedAt, later);
      expect(await db.query(SqliteCatalogCache.table), hasLength(1));
    });

    test('failed or empty pages are never saved', () async {
      final cache = InMemoryCatalogCache();
      await cache.write(
        'a',
        const EbookCatalog(error: NetworkException(NetworkErrorKind.timeout)),
        testNow,
      );
      await cache.write('b', const EbookCatalog(), testNow);
      expect(await cache.read('a'), isNull);
      expect(await cache.read('b'), isNull);
    });
  });

  group('free classics from Open Library', () {
    test('a failed request is tried a second time', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        return calls == 1
            ? http.Response('busy', 503)
            : _json(_openLibraryPage('Second try'));
      });
      final api = OpenLibraryFreeBooks(client, retryDelay: Duration.zero);
      final page = await api.popularPage(1);
      expect(calls, 2);
      expect(page.books.single.title, 'Second try');
    });

    test('it gives up after two attempts', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        return http.Response('busy', 503);
      });
      final api = OpenLibraryFreeBooks(client, retryDelay: Duration.zero);
      await expectLater(
        api.popularPage(1),
        throwsA(
          isA<NetworkException>().having(
            (e) => e.kind,
            'kind',
            NetworkErrorKind.server,
          ),
        ),
      );
      expect(calls, 2);
    });

    test('a slow answer times out and is retried', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        if (calls == 1) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        return _json(_openLibraryPage('Quick second answer'));
      });
      final api = OpenLibraryFreeBooks(
        client,
        timeout: const Duration(milliseconds: 50),
        retryDelay: Duration.zero,
      );
      final page = await api.popularPage(2);
      expect(calls, 2);
      expect(page.page, 2);
      expect(page.books.single.title, 'Quick second answer');
    });

    test('an unexpected answer is not retried', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        return http.Response('not found', 404);
      });
      final api = OpenLibraryFreeBooks(client, retryDelay: Duration.zero);
      await expectLater(api.popularPage(1), throwsA(isA<NetworkException>()));
      expect(calls, 1);
    });

    test(
      'popular asks for the most-read works with a Gutenberg edition',
      () async {
        Uri? asked;
        final client = MockClient((request) async {
          asked = request.url;
          return _json(_openLibraryPage('Any'));
        });
        await OpenLibraryFreeBooks(client).popularPage(2);
        expect(asked!.host, 'openlibrary.org');
        expect(asked!.path, '/search.json');
        final query = asked!.queryParameters;
        expect(query['q'], 'ebook_provider:project_gutenberg');
        expect(query['language'], 'eng');
        expect(query['sort'], 'readinglog');
        expect(query['page'], '2');
        expect(query['limit'], '${EbookCatalog.pageSize}');
        expect(query['fields'], contains('id_project_gutenberg'));
      },
    );

    test('a search keeps the words and the Gutenberg filter', () async {
      Uri? asked;
      final client = MockClient((request) async {
        asked = request.url;
        return _json(_openLibraryPage('Any'));
      });
      await OpenLibraryFreeBooks(client).searchPage('  austen ', 1);
      expect(
        asked!.queryParameters['q'],
        'austen ebook_provider:project_gutenberg',
      );
      expect(asked!.queryParameters.containsKey('language'), isFalse);
    });
  });

  group('popular pages on Home', () {
    ProviderContainer containerWith(CatalogCache cache, http.Client client) {
      final container = ProviderContainer(
        overrides: [
          catalogCacheProvider.overrideWithValue(cache),
          freeBooksApiProvider.overrideWithValue(
            OpenLibraryFreeBooks(client, retryDelay: Duration.zero),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('a fresh saved page shows without going online', () async {
      final cache = InMemoryCatalogCache();
      final now = DateTime.now();
      await cache.write(CatalogCache.popularKey(1), _catalog('Saved'), now);
      var calls = 0;
      final container = containerWith(
        cache,
        MockClient((request) async {
          calls++;
          return _json(_openLibraryPage('Online'));
        }),
      );

      final page = await container.read(popularEbooksPageProvider(1).future);
      expect(page.books.single.title, 'Saved');
      expect(page.savedAt, isNotNull);
      expect(calls, 0);
    });

    test('without a saved page it loads online and saves it', () async {
      final cache = InMemoryCatalogCache();
      final container = containerWith(
        cache,
        MockClient((request) async => _json(_openLibraryPage('Online'))),
      );

      final page = await container.read(popularEbooksPageProvider(1).future);
      expect(page.books.single.title, 'Online');
      expect(page.savedAt, isNull);
      final saved = await cache.read(CatalogCache.popularKey(1));
      expect(saved!.books.single.title, 'Online');
    });

    test('an old saved page shows at once and is refreshed', () async {
      final cache = InMemoryCatalogCache();
      final old = DateTime.now().subtract(const Duration(days: 3));
      await cache.write(CatalogCache.popularKey(1), _catalog('Old'), old);
      final container = containerWith(
        cache,
        MockClient((request) async => _json(_openLibraryPage('New'))),
      );

      final first = await container.read(popularEbooksPageProvider(1).future);
      expect(first.books.single.title, 'Old');

      // Let the quiet refresh finish.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final saved = await cache.read(CatalogCache.popularKey(1));
      expect(saved!.books.single.title, 'New');
      final refreshed = await container.read(
        popularEbooksPageProvider(1).future,
      );
      expect(refreshed.books.single.title, 'New');
    });

    test('when the service fails, the old saved page stays', () async {
      final cache = InMemoryCatalogCache();
      final old = DateTime.now().subtract(const Duration(days: 3));
      await cache.write(CatalogCache.popularKey(1), _catalog('Old'), old);
      final container = containerWith(
        cache,
        MockClient((request) async => http.Response('down', 502)),
      );

      final page = await container.read(popularEbooksPageProvider(1).future);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(page.books.single.title, 'Old');
      expect(page.failed, isFalse);
      final saved = await cache.read(CatalogCache.popularKey(1));
      expect(saved!.books.single.title, 'Old');
    });

    test('with nothing saved and no service, it reports the error', () async {
      final container = containerWith(
        InMemoryCatalogCache(),
        MockClient((request) async => http.Response('down', 502)),
      );
      final page = await container.read(popularEbooksPageProvider(1).future);
      expect(page.failed, isTrue);
      expect(page.books, isEmpty);
    });
  });

  test('upgrading from version 2 keeps books and ebooks', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 2,
        singleInstance: false,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) =>
            DatabaseMigrations.upgrade(db, from: 0, to: 2),
      ),
    );
    addTearDown(db.close);
    final books = BookRepository(db, clock: () => testNow);
    final book = await books.insert(testBook('Kept safe'));
    await EbookRepository(db).insert(
      EbookRecord(
        bookId: book.id!,
        source: FreeEbook.source,
        sourceId: '1342',
        filePath: 'ebooks/pg1342.txt',
        position: 42,
        downloadedAt: testNow,
      ),
    );

    await DatabaseMigrations.upgrade(db, from: 2, to: 3);

    expect((await db.query('books')).single['title'], 'Kept safe');
    final ebook = (await db.query('ebooks')).single;
    expect(ebook['position'], 42);
    expect(ebook['file_path'], 'ebooks/pg1342.txt');
    final cache = SqliteCatalogCache(db);
    await cache.write(CatalogCache.popularKey(1), _catalog('Works'), testNow);
    expect((await cache.read(CatalogCache.popularKey(1)))!.books, hasLength(1));
    expect(DatabaseMigrations.latestVersion, 3);
  });
}
