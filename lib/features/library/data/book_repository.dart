import 'package:sqflite/sqflite.dart';

import '../../../core/utils/app_dates.dart';
import '../../../core/utils/isbn.dart';
import '../../../shared/models/book.dart';
import '../domain/book_rules.dart';
import '../domain/library_query.dart';

/// Reads and writes books in SQLite. Every write is validated with
/// [BookRules] first, so invalid data never reaches the database.
class BookRepository {
  BookRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const String table = 'books';

  final DatabaseExecutor _db;
  final DateTime Function() _clock;

  /// Reading progress as a 0-1 SQL expression, matching [BookRules.progress].
  static const String progressSql = '''
    (CASE
      WHEN status = 'completed' THEN 1.0
      WHEN format = 'audiobook' THEN
        (CASE WHEN total_minutes > 0
          THEN MIN(1.0, listened_minutes * 1.0 / total_minutes) ELSE 0.0 END)
      ELSE
        (CASE WHEN total_pages > 0
          THEN MIN(1.0, current_page * 1.0 / total_pages) ELSE 0.0 END)
    END)''';

  Future<Book?> getById(int id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Book.fromMap(rows.first);
  }

  /// Saves a new book and returns it with its database id.
  Future<Book> insert(Book book) async {
    final now = _clock();
    final prepared = BookRules.prepareForSave(
      book.copyWith(id: null, createdAt: now, updatedAt: now),
      now,
    );
    BookRules.validateOrThrow(prepared, now);
    final values = prepared.toMap()..remove('id');
    final id = await _db.insert(table, values);
    return prepared.copyWith(id: id);
  }

  /// Saves changes to an existing book.
  Future<Book> update(Book book) async {
    final id = book.id;
    if (id == null) {
      throw ArgumentError('Cannot update a book that has not been saved yet');
    }
    final now = _clock();
    final prepared = BookRules.prepareForSave(
      book.copyWith(updatedAt: now),
      now,
    );
    BookRules.validateOrThrow(prepared, now);
    final values = prepared.toMap()
      ..remove('id')
      ..remove('created_at');
    final count = await _db.update(
      table,
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) {
      throw StateError('This book no longer exists');
    }
    return prepared;
  }

  Future<void> setFavorite(int id, bool favorite) =>
      _updateFlag(id, 'is_favorite', favorite);

  Future<void> setArchived(int id, bool archived) =>
      _updateFlag(id, 'is_archived', archived);

  Future<void> _updateFlag(int id, String column, bool value) async {
    await _db.update(
      table,
      {column: value ? 1 : 0, 'updated_at': AppDates.toDbTimestamp(_clock())},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Permanently deletes a book.
  Future<void> delete(int id) async {
    await _db.delete(table, where: 'id = ?', whereArgs: [id]);
  }

  /// Books matching the library search, filters and sort order.
  Future<List<Book>> query(LibraryQuery query) async {
    final where = <String>['is_archived = ?'];
    final args = <Object?>[query.archived ? 1 : 0];

    final search = query.search.trim();
    if (search.isNotEmpty) {
      final like = '%${_escapeLike(search.toLowerCase())}%';
      final isbnLike = '%${_escapeLike(Isbn.normalize(search))}%';
      where.add(
        "(LOWER(title) LIKE ? ESCAPE '\\' OR LOWER(author) LIKE ? ESCAPE '\\' "
        "OR isbn13 LIKE ? ESCAPE '\\' OR isbn10 LIKE ? ESCAPE '\\')",
      );
      args.addAll([like, like, isbnLike, isbnLike]);
    }
    if (query.statuses.isNotEmpty) {
      where.add('status IN (${_placeholders(query.statuses.length)})');
      args.addAll(query.statuses.map((s) => s.dbValue));
    }
    if (query.formats.isNotEmpty) {
      where.add('format IN (${_placeholders(query.formats.length)})');
      args.addAll(query.formats.map((f) => f.dbValue));
    }
    final genre = query.genre;
    if (genre != null) {
      where.add('LOWER(genre) = LOWER(?)');
      args.add(genre);
    }
    final minRating = query.minRating;
    if (minRating != null) {
      where.add('rating >= ?');
      args.add(minRating);
    }
    if (query.favoritesOnly) {
      where.add('is_favorite = 1');
    }

    final rows = await _db.query(
      table,
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: _orderBy(query),
    );
    return rows.map(Book.fromMap).toList(growable: false);
  }

  /// Existing books that look like the same book (same ISBN, or the same
  /// title by the same author). Used to warn before adding a duplicate.
  Future<List<Book>> findPossibleDuplicates(Book book) async {
    final title = book.title.trim().toLowerCase();
    final isbn13 = book.isbn13 == null ? null : Isbn.normalize(book.isbn13!);
    final isbn10 = book.isbn10 == null ? null : Isbn.normalize(book.isbn10!);
    final conditions = <String>[];
    final args = <Object?>[];
    if (title.isNotEmpty) {
      // A broad first pass in SQL; the precise comparison happens in Dart.
      final words = title.split(RegExp(r'\s+')).where((w) => w.length > 2);
      final keyword = words.isEmpty
          ? title
          : words.reduce((a, b) => a.length >= b.length ? a : b);
      conditions.add("LOWER(title) LIKE ? ESCAPE '\\'");
      args.add('%${_escapeLike(keyword)}%');
    }
    if (isbn13 != null && isbn13.isNotEmpty) {
      conditions.add('isbn13 = ?');
      args.add(isbn13);
    }
    if (isbn10 != null && isbn10.isNotEmpty) {
      conditions.add('isbn10 = ?');
      args.add(isbn10);
    }
    if (conditions.isEmpty) {
      return const [];
    }
    final rows = await _db.query(
      table,
      where: '(${conditions.join(' OR ')})',
      whereArgs: args,
      limit: 200,
    );
    return rows
        .map(Book.fromMap)
        .where((other) => BookRules.looksLikeDuplicate(book, other))
        .toList(growable: false);
  }

  /// Distinct genres in use, for filters and suggestions.
  Future<List<String>> genres() async {
    final rows = await _db.rawQuery('''
      SELECT MIN(TRIM(genre)) AS genre FROM books
      WHERE genre IS NOT NULL AND TRIM(genre) != ''
      GROUP BY LOWER(TRIM(genre))
      ORDER BY LOWER(TRIM(genre))
    ''');
    return rows
        .map((row) => row['genre'])
        .whereType<String>()
        .toList(growable: false);
  }

  static String _orderBy(LibraryQuery query) {
    final dir = query.descending ? 'DESC' : 'ASC';
    const byTitle = 'title COLLATE NOCASE ASC';
    switch (query.sort) {
      case LibrarySort.title:
        return 'title COLLATE NOCASE $dir, author COLLATE NOCASE ASC';
      case LibrarySort.author:
        return "(author = '') ASC, author COLLATE NOCASE $dir, $byTitle";
      case LibrarySort.dateAdded:
        return 'date_added $dir, created_at $dir, id $dir';
      case LibrarySort.dateStarted:
        return '(date_started IS NULL) ASC, date_started $dir, $byTitle';
      case LibrarySort.dateFinished:
        return '(date_finished IS NULL) ASC, date_finished $dir, $byTitle';
      case LibrarySort.progress:
        return '$progressSql $dir, $byTitle';
      case LibrarySort.rating:
        return '(rating IS NULL) ASC, rating $dir, $byTitle';
    }
  }

  static String _placeholders(int count) => List.filled(count, '?').join(', ');

  static String _escapeLike(String input) => input
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}
