import 'package:booknook/core/database/migrations.dart';
import 'package:booknook/features/ebooks/data/ebook_repository.dart';
import 'package:booknook/features/ebooks/domain/ebook_record.dart';
import 'package:booknook/features/ebooks/domain/ebook_text.dart';
import 'package:booknook/features/ebooks/domain/free_ebook.dart';
import 'package:booknook/features/library/data/book_repository.dart';
import 'package:booknook/shared/models/book_format.dart';
import 'package:booknook/shared/models/reading_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_database.dart';

/// An Open Library `search.json` answer: one work with a Project
/// Gutenberg edition (two, in fact) and one without.
const _openLibraryPage = {
  'numFound': 2,
  'docs': [
    {
      'key': '/works/OL66554W',
      'title': 'Pride and Prejudice',
      'author_name': ['Jane Austen'],
      'subject': ['England -- Fiction', 'Courtship -- Fiction'],
      'language': ['eng'],
      'cover_i': 14348537,
      'id_project_gutenberg': ['42671', '1342'],
    },
    {
      'key': '/works/OL1W',
      'title': 'Not free',
      'author_name': ['Someone'],
    },
  ],
};

const _rawText = '''
\uFEFFThe Project Gutenberg eBook of Test Book

This header should disappear.

*** START OF THE PROJECT GUTENBERG EBOOK TEST BOOK ***

CHAPTER I.

It is a truth universally
acknowledged, that a single man.

Second paragraph here.

*** END OF THE PROJECT GUTENBERG EBOOK TEST BOOK ***

License text that should disappear.
''';

void main() {
  group('free classics from Open Library', () {
    test('keeps works with a Project Gutenberg edition', () {
      final page = EbookCatalog.fromOpenLibrary(_openLibraryPage, page: 1);
      expect(page.books, hasLength(1));
      final book = page.books.single;
      expect(book.id, 1342, reason: 'the lowest Gutenberg number is kept');
      expect(book.authors, ['Jane Austen']);
      expect(book.textUrl, 'https://www.gutenberg.org/ebooks/1342.txt.utf-8');
      expect(
        book.coverUrl,
        'https://covers.openlibrary.org/b/id/14348537-M.jpg',
      );
      expect(book.genre, 'England');
      expect(book.languageLabel, 'English');
    });

    test('a work without a cover uses Project Gutenberg\'s cover', () {
      final book = FreeEbook.fromOpenLibrary({
        'title': 'Frankenstein',
        'id_project_gutenberg': ['84'],
      })!;
      expect(
        book.coverUrl,
        'https://www.gutenberg.org/cache/epub/84/pg84.cover.medium.jpg',
      );
      expect(FreeEbook.fromOpenLibrary({'title': 'No id'}), isNull);
      expect(
        FreeEbook.fromOpenLibrary({
          'id_project_gutenberg': ['84'],
        }),
        isNull,
      );
    });

    test('the same book listed twice appears once', () {
      final page = EbookCatalog.fromOpenLibrary({
        'numFound': 2,
        'docs': [
          {
            'title': 'A',
            'id_project_gutenberg': ['5'],
          },
          {
            'title': 'A again',
            'id_project_gutenberg': ['5'],
          },
        ],
      }, page: 1);
      expect(page.books, hasLength(1));
    });

    test('a page knows how many pages there are, up to 10', () {
      final page = EbookCatalog.fromOpenLibrary({
        ..._openLibraryPage,
        'numFound': 70000,
      }, page: 3);
      expect(page.page, 3);
      expect(page.pageCount, EbookCatalog.maxPages);
      expect(
        EbookCatalog.fromOpenLibrary({
          'numFound': 40,
          'docs': [],
        }, page: 1).pageCount,
        2,
      );
      expect(
        EbookCatalog.fromOpenLibrary({
          'numFound': 0,
          'docs': [],
        }, page: 1).pageCount,
        1,
      );
    });

    test('author names read naturally', () {
      expect(FreeEbook.displayName('Austen, Jane'), 'Jane Austen');
      expect(
        FreeEbook.displayName('Doyle, Arthur Conan'),
        'Arthur Conan Doyle',
      );
      expect(FreeEbook.displayName('Homer'), 'Homer');
      expect(
        FreeEbook.displayName('Shelley, Mary Wollstonecraft (1797-1851)'),
        'Mary Wollstonecraft Shelley',
      );
    });

    test('a downloaded ebook becomes an eBook in the library', () {
      final ebook = EbookCatalog.fromOpenLibrary(
        _openLibraryPage,
        page: 1,
      ).books.single;
      final book = ebook.toBook(totalPages: 210, coverPath: 'covers/c.jpg');
      expect(book.title, 'Pride and Prejudice');
      expect(book.author, 'Jane Austen');
      expect(book.format, BookFormat.ebook);
      expect(book.status, ReadingStatus.wantToRead);
      expect(book.totalPages, 210);
      expect(book.publisher, 'Project Gutenberg');
    });
  });

  group('ebook text', () {
    test('removes the Gutenberg header and license', () {
      final body = EbookText.body(_rawText);
      expect(body, startsWith('CHAPTER I.'));
      expect(body, isNot(contains('header should disappear')));
      expect(body, isNot(contains('License text')));
    });

    test('joins hard-wrapped lines into paragraphs', () {
      final paragraphs = EbookText.paragraphs(EbookText.body(_rawText));
      expect(paragraphs, [
        'CHAPTER I.',
        'It is a truth universally acknowledged, that a single man.',
        'Second paragraph here.',
      ]);
    });

    test('groups paragraphs into pages of about the target size', () {
      final paragraphs = List.generate(40, (i) => 'Sentence number $i. ' * 10);
      final pages = EbookText.paginate(paragraphs, target: 1000);
      expect(pages.length, greaterThan(5));
      for (final page in pages.take(pages.length - 1)) {
        expect(page.length, lessThanOrEqualTo(2200));
      }
      expect(pages.join('\n\n'), contains('Sentence number 39.'));
    });

    test('splits a huge paragraph between sentences', () {
      final huge = List.generate(300, (i) => 'Line $i ends here.').join(' ');
      final pages = EbookText.paginate([huge], target: 500);
      expect(pages.length, greaterThan(5));
      expect(pages.first, endsWith('.'));
    });

    test('a file without Gutenberg markers is read whole', () {
      expect(EbookText.pagesFromRaw('Just one line.'), ['Just one line.']);
    });
  });

  group('database', () {
    late Database db;

    setUp(() async {
      db = await openTestDatabase();
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'stores downloads, positions and removes them with the book',
      () async {
        final books = BookRepository(db, clock: () => testNow);
        final ebooks = EbookRepository(db);
        final book = await books.insert(
          testBook(
            'Emma',
            author: 'Jane Austen',
          ).copyWith(format: BookFormat.ebook, totalPages: 300),
        );
        final record = await ebooks.insert(
          EbookRecord(
            bookId: book.id!,
            source: FreeEbook.source,
            sourceId: '158',
            filePath: 'ebooks/pg158.txt',
            sizeBytes: 900000,
            totalPages: 300,
            downloadedAt: testNow,
          ),
        );
        expect(record.id, isNotNull);
        expect((await ebooks.forBook(book.id!))?.sourceId, '158');
        expect(await ebooks.downloadedSourceIds(FreeEbook.source), {'158'});

        await ebooks.updatePosition(record.id!, 149, testNow);
        final downloaded = await ebooks.downloaded();
        expect(downloaded, hasLength(1));
        expect(downloaded.single.book.title, 'Emma');
        expect(downloaded.single.ebook.position, 149);
        expect(downloaded.single.ebook.progress, closeTo(0.5, 0.01));

        await books.delete(book.id!);
        expect(await ebooks.forBook(book.id!), isNull);
      },
    );

    test(
      'a linked book without a file is not listed until downloaded',
      () async {
        final books = BookRepository(db, clock: () => testNow);
        final ebooks = EbookRepository(db);
        final book = await books.insert(testBook('Rated first'));
        final link = await ebooks.insert(
          EbookRecord(
            bookId: book.id!,
            source: FreeEbook.source,
            sourceId: '84',
            filePath: '',
            downloadedAt: testNow,
          ),
        );
        expect(link.isDownloaded, isFalse);
        expect(await ebooks.downloaded(), isEmpty);
        expect(await ebooks.downloadedSourceIds(FreeEbook.source), isEmpty);

        await ebooks.updateFile(
          link.id!,
          filePath: 'ebooks/pg84.txt',
          sizeBytes: 400000,
          totalPages: 120,
          downloadedAt: testNow,
        );
        final downloaded = await ebooks.downloaded();
        expect(downloaded.single.ebook.isDownloaded, isTrue);
        expect(downloaded.single.ebook.totalPages, 120);

        await ebooks.clearFile(link.id!);
        final cleared = await ebooks.bySource(FreeEbook.source, '84');
        expect(cleared, isNotNull);
        expect(cleared!.isDownloaded, isFalse);
        expect(await ebooks.downloaded(), isEmpty);
      },
    );

    test('archived books are not listed as downloaded ebooks', () async {
      final books = BookRepository(db, clock: () => testNow);
      final ebooks = EbookRepository(db);
      final book = await books.insert(testBook('Hidden'));
      await ebooks.insert(
        EbookRecord(
          bookId: book.id!,
          source: FreeEbook.source,
          sourceId: '1',
          filePath: 'ebooks/pg1.txt',
          downloadedAt: testNow,
        ),
      );
      await books.setArchived(book.id!, true);
      expect(await ebooks.downloaded(), isEmpty);
    });
  });

  test('upgrading from version 1 keeps every book', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onCreate: (db, version) =>
            DatabaseMigrations.upgrade(db, from: 0, to: 1),
      ),
    );
    final books = BookRepository(db, clock: () => testNow);
    await books.insert(testBook('Kept safe'));

    await DatabaseMigrations.upgrade(db, from: 1, to: 2);

    final all = await db.query('books');
    expect(all, hasLength(1));
    expect(all.single['title'], 'Kept safe');
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'ebooks'",
    );
    expect(tables, hasLength(1));
    await db.close();
  });
}
