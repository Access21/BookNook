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

const _gutendexPage = {
  'count': 2,
  'results': [
    {
      'id': 1342,
      'title': 'Pride and Prejudice',
      'authors': [
        {'name': 'Austen, Jane', 'birth_year': 1775, 'death_year': 1817},
      ],
      'subjects': ['England -- Fiction', 'Courtship -- Fiction'],
      'bookshelves': ['Category: Novels', 'Best Books Ever Listings'],
      'languages': ['en'],
      'copyright': false,
      'formats': {
        'text/html': 'https://www.gutenberg.org/ebooks/1342.html.images',
        'text/plain; charset=us-ascii':
            'https://www.gutenberg.org/ebooks/1342.txt.ascii',
        'text/plain; charset=utf-8':
            'https://www.gutenberg.org/ebooks/1342.txt.utf-8',
        'application/zip': 'https://www.gutenberg.org/cache/1342.zip',
        'image/jpeg': 'https://www.gutenberg.org/cache/epub/1342/cover.jpg',
      },
      'download_count': 50000,
    },
    {
      'id': 99,
      'title': 'Audio only',
      'authors': [],
      'formats': {'audio/mpeg': 'https://example.com/a.mp3'},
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
  group('Gutendex catalog', () {
    test('parses books and skips ones without plain text', () {
      final books = FreeEbook.parseCatalog(_gutendexPage);
      expect(books, hasLength(1));
      final book = books.single;
      expect(book.id, 1342);
      expect(book.authors, ['Jane Austen']);
      expect(book.textUrl, 'https://www.gutenberg.org/ebooks/1342.txt.utf-8');
      expect(book.coverUrl, endsWith('cover.jpg'));
      expect(book.genre, 'Novels');
      expect(book.languageLabel, 'English');
      expect(book.downloadCount, 50000);
    });

    test('a page knows how many pages there are, up to 10', () {
      final page = EbookCatalog.fromGutendex({
        ..._gutendexPage,
        'count': 70000,
      }, page: 3);
      expect(page.page, 3);
      expect(page.pageCount, EbookCatalog.maxPages);
      expect(
        EbookCatalog.fromGutendex({
          'count': 40,
          'results': [],
        }, page: 1).pageCount,
        2,
      );
      expect(
        EbookCatalog.fromGutendex({
          'count': 0,
          'results': [],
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
      final ebook = FreeEbook.parseCatalog(_gutendexPage).single;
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
