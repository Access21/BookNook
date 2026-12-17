import 'package:booknook/features/library/data/book_repository.dart';
import 'package:booknook/features/library/domain/book_rules.dart';
import 'package:booknook/features/library/domain/library_query.dart';
import 'package:booknook/shared/models/book_format.dart';
import 'package:booknook/shared/models/reading_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_database.dart';

void main() {
  late Database db;
  late BookRepository repository;

  setUp(() async {
    db = await openTestDatabase();
    repository = BookRepository(db, clock: () => testNow);
  });

  tearDown(() async {
    await db.close();
  });

  test('saves and loads every field', () async {
    final saved = await repository.insert(
      testBook('Piranesi', author: 'Susanna Clarke').copyWith(
        isbn13: '9780306406157',
        publisher: 'Bloomsbury',
        publishedDate: '2020',
        genre: 'Fantasy',
        description: 'A house of endless halls.',
        language: 'English',
        format: BookFormat.ebook,
        totalPages: 272,
        currentPage: 100,
        status: ReadingStatus.reading,
        dateStarted: DateTime(2026, 6, 1),
        rating: 5,
        review: 'Wonderful',
        notes: 'Read slowly',
        isFavorite: true,
      ),
    );

    expect(saved.id, isNotNull);
    final loaded = await repository.getById(saved.id!);
    expect(loaded, isNotNull);
    expect(loaded!.title, 'Piranesi');
    expect(loaded.author, 'Susanna Clarke');
    expect(loaded.isbn13, '9780306406157');
    expect(loaded.isbn10, '0306406152');
    expect(loaded.format, BookFormat.ebook);
    expect(loaded.currentPage, 100);
    expect(loaded.status, ReadingStatus.reading);
    expect(loaded.dateStarted, DateTime(2026, 6, 1));
    expect(loaded.rating, 5);
    expect(loaded.isFavorite, isTrue);
    expect(loaded.uuid, saved.uuid);
  });

  test('refuses invalid books', () async {
    await expectLater(
      repository.insert(testBook('   ')),
      throwsA(isA<BookValidationException>()),
    );
    await expectLater(
      repository.insert(
        testBook('Bad dates').copyWith(
          status: ReadingStatus.completed,
          dateStarted: DateTime(2026, 6, 10),
          dateFinished: DateTime(2026, 6, 1),
        ),
      ),
      throwsA(isA<BookValidationException>()),
    );
    expect(await repository.query(const LibraryQuery()), isEmpty);
  });

  test('completing through an update records the finish date', () async {
    final saved = await repository.insert(
      testBook('Emma').copyWith(totalPages: 400, currentPage: 10),
    );
    final updated = await repository.update(
      saved.copyWith(status: ReadingStatus.completed),
    );
    expect(updated.dateFinished, DateTime(2026, 6, 15));
    expect(updated.currentPage, 400);
  });

  test('search matches title, author and ISBN', () async {
    await repository.insert(
      testBook('The Night Circus', author: 'Erin Morgenstern'),
    );
    await repository.insert(
      testBook(
        'Circe',
        author: 'Madeline Miller',
      ).copyWith(isbn13: '9780306406157'),
    );
    await repository.insert(testBook('Dune', author: 'Frank Herbert'));

    Future<List<String>> titles(String search) async => (await repository.query(
      LibraryQuery(search: search, sort: LibrarySort.title, descending: false),
    )).map((b) => b.title).toList();

    expect(await titles('circ'), ['Circe', 'The Night Circus']);
    expect(await titles('herbert'), ['Dune']);
    expect(await titles('978-0306'), ['Circe']);
    expect(await titles('100%_'), isEmpty);
  });

  test('filters by status, format, favorites, rating and genre', () async {
    await repository.insert(
      testBook('A').copyWith(status: ReadingStatus.reading, genre: 'Fantasy'),
    );
    await repository.insert(
      testBook(
        'B',
      ).copyWith(format: BookFormat.audiobook, isFavorite: true, rating: 4),
    );
    await repository.insert(
      testBook('C').copyWith(rating: 2, genre: 'fantasy'),
    );

    Future<List<String>> titles(LibraryQuery query) async =>
        (await repository.query(
          query.copyWith(sort: LibrarySort.title, descending: false),
        )).map((b) => b.title).toList();

    expect(
      await titles(const LibraryQuery(statuses: {ReadingStatus.reading})),
      ['A'],
    );
    expect(await titles(const LibraryQuery(formats: {BookFormat.audiobook})), [
      'B',
    ]);
    expect(await titles(const LibraryQuery(favoritesOnly: true)), ['B']);
    expect(await titles(const LibraryQuery(minRating: 3)), ['B']);
    expect(await titles(const LibraryQuery(genre: 'FANTASY')), ['A', 'C']);
    expect(await repository.genres(), hasLength(1));
  });

  test('sorts by progress and rating with blanks last', () async {
    await repository.insert(
      testBook('Half').copyWith(totalPages: 100, currentPage: 50, rating: 3),
    );
    await repository.insert(
      testBook('Done').copyWith(status: ReadingStatus.completed, rating: 5),
    );
    await repository.insert(testBook('Fresh').copyWith(totalPages: 100));

    Future<List<String>> titles(LibrarySort sort) async =>
        (await repository.query(
          LibraryQuery(sort: sort, descending: true),
        )).map((b) => b.title).toList();

    expect(await titles(LibrarySort.progress), ['Done', 'Half', 'Fresh']);
    expect(await titles(LibrarySort.rating), ['Done', 'Half', 'Fresh']);
  });

  test('archived books leave the library and can be restored', () async {
    final saved = await repository.insert(testBook('Quiet'));
    await repository.setArchived(saved.id!, true);

    expect(await repository.query(const LibraryQuery()), isEmpty);
    expect(
      await repository.query(const LibraryQuery(archived: true)),
      hasLength(1),
    );

    await repository.setArchived(saved.id!, false);
    expect(await repository.query(const LibraryQuery()), hasLength(1));
  });

  test('finds possible duplicates before adding', () async {
    await repository.insert(testBook('The Hobbit', author: 'J.R.R. Tolkien'));
    final matches = await repository.findPossibleDuplicates(
      testBook('Hobbit', author: 'J. R. R. Tolkien'),
    );
    expect(matches, hasLength(1));

    final none = await repository.findPossibleDuplicates(
      testBook('The Silmarillion', author: 'J.R.R. Tolkien'),
    );
    expect(none, isEmpty);
  });

  test('deletes books', () async {
    final saved = await repository.insert(testBook('Gone'));
    await repository.delete(saved.id!);
    expect(await repository.getById(saved.id!), isNull);
  });
}
