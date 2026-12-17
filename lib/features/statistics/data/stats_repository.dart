import 'package:sqflite/sqflite.dart';

import '../../../core/utils/app_dates.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/book_format.dart';
import '../../../shared/models/reading_status.dart';
import '../domain/reading_stats.dart';

/// Computes dashboard and statistics figures straight from the database.
///
/// Only active (not archived) books are counted. Every number comes from
/// stored records; nothing is estimated or hard-coded.
class StatsRepository {
  StatsRepository(this._db);

  final DatabaseExecutor _db;

  static const String _active = 'is_archived = 0';
  static const String _completed = "status = 'completed'";

  static const String _pagesReadSql = '''
    SELECT COALESCE(SUM(
      CASE WHEN status = 'completed' THEN MAX(total_pages, current_page)
      ELSE current_page END
    ), 0) AS pages
    FROM books
    WHERE is_archived = 0 AND format != 'audiobook'
  ''';

  Future<DashboardStats> dashboard(DateTime now) async {
    final statusCounts = await _statusCounts();
    final total = statusCounts.values.fold<int>(0, (a, b) => a + b);
    final monthStart = AppDates.toDbDate(DateTime(now.year, now.month));
    final yearStart = AppDates.toDbDate(DateTime(now.year));
    final sixMonthsAgo = AppDates.toDbDate(DateTime(now.year, now.month - 5));

    final reading = await _db.query(
      'books',
      where: "$_active AND status = 'reading'",
      orderBy: 'updated_at DESC',
      limit: 12,
    );
    final recent = await _db.query(
      'books',
      where: _active,
      orderBy: 'date_added DESC, created_at DESC, id DESC',
      limit: 12,
    );

    return DashboardStats(
      totalBooks: total,
      statusCounts: statusCounts,
      pagesRead: await _intValue(_pagesReadSql),
      finishedThisMonth: await _completedSince(monthStart),
      finishedThisYear: await _completedSince(yearStart),
      currentlyReading: reading.map(Book.fromMap).toList(growable: false),
      recentlyAdded: recent.map(Book.fromMap).toList(growable: false),
      monthlyFinished: lastMonths(
        now,
        6,
        await _monthlyCompleted(sixMonthsAgo),
      ),
    );
  }

  Future<LibraryStatistics> statistics(DateTime now) async {
    final statusCounts = await _statusCounts();
    final total = statusCounts.values.fold<int>(0, (a, b) => a + b);

    final formatRows = await _db.rawQuery(
      'SELECT format, COUNT(*) AS c FROM books WHERE $_active GROUP BY format',
    );
    final formatCounts = <BookFormat, int>{};
    for (final row in formatRows) {
      final format = BookFormat.fromDb(row['format']);
      formatCounts[format] = (formatCounts[format] ?? 0) + _asInt(row['c']);
    }

    final ratingRows = await _db.rawQuery(
      'SELECT AVG(rating) AS avg, COUNT(rating) AS c FROM books '
      'WHERE $_active AND rating IS NOT NULL',
    );
    final ratedBooks = _asInt(ratingRows.first['c']);
    final averageRating = ratedBooks == 0
        ? null
        : (ratingRows.first['avg'] as num?)?.toDouble();

    final durationRows = await _db.rawQuery(
      'SELECT date_started, date_finished FROM books '
      'WHERE $_active AND $_completed '
      'AND date_started IS NOT NULL AND date_finished IS NOT NULL',
    );
    var durationTotal = 0;
    var durationCount = 0;
    for (final row in durationRows) {
      final start = AppDates.fromDbDate(row['date_started']);
      final finish = AppDates.fromDbDate(row['date_finished']);
      if (start == null || finish == null) {
        continue;
      }
      final days = AppDates.daysBetween(start, finish);
      if (days >= 0) {
        durationTotal += days;
        durationCount++;
      }
    }

    final twelveMonthsAgo = AppDates.toDbDate(
      DateTime(now.year, now.month - 11),
    );
    final yearlyRows = await _db.rawQuery(
      'SELECT substr(date_finished, 1, 4) AS y, COUNT(*) AS c FROM books '
      'WHERE $_active AND $_completed AND date_finished IS NOT NULL '
      'GROUP BY y ORDER BY y DESC',
    );

    return LibraryStatistics(
      totalBooks: total,
      statusCounts: statusCounts,
      formatCounts: formatCounts,
      pagesRead: await _intValue(_pagesReadSql),
      averageRating: averageRating,
      ratedBooks: ratedBooks,
      averageDurationDays: durationCount == 0
          ? null
          : durationTotal / durationCount,
      topAuthor: await _topName('author'),
      topGenre: await _topName('genre'),
      favoriteCount: await _intValue(
        'SELECT COUNT(*) FROM books WHERE $_active AND is_favorite = 1',
      ),
      monthlyCompleted: lastMonths(
        now,
        12,
        await _monthlyCompleted(twelveMonthsAgo),
      ),
      yearlyCompleted: [
        for (final row in yearlyRows)
          if (int.tryParse('${row['y']}') case final year?)
            YearlyCount(year: year, count: _asInt(row['c'])),
      ],
    );
  }

  Future<Map<ReadingStatus, int>> _statusCounts() async {
    final rows = await _db.rawQuery(
      'SELECT status, COUNT(*) AS c FROM books WHERE $_active GROUP BY status',
    );
    final counts = <ReadingStatus, int>{};
    for (final row in rows) {
      final status = ReadingStatus.fromDb(row['status']);
      counts[status] = (counts[status] ?? 0) + _asInt(row['c']);
    }
    return counts;
  }

  Future<int> _completedSince(String fromDate) => _intValue(
    'SELECT COUNT(*) FROM books WHERE $_active AND $_completed '
    'AND date_finished >= ?',
    [fromDate],
  );

  Future<Map<String, int>> _monthlyCompleted(String fromDate) async {
    final rows = await _db.rawQuery(
      'SELECT substr(date_finished, 1, 7) AS ym, COUNT(*) AS c FROM books '
      'WHERE $_active AND $_completed AND date_finished >= ? GROUP BY ym',
      [fromDate],
    );
    return {
      for (final row in rows)
        if (row['ym'] case final String key) key: _asInt(row['c']),
    };
  }

  /// The author or genre with the most completed books.
  Future<RankedName?> _topName(String column) async {
    final rows = await _db.rawQuery('''
      SELECT MIN(TRIM($column)) AS name, COUNT(*) AS c FROM books
      WHERE $_active AND $_completed
        AND $column IS NOT NULL AND TRIM($column) != ''
      GROUP BY LOWER(TRIM($column))
      ORDER BY c DESC, name COLLATE NOCASE ASC
      LIMIT 1
    ''');
    if (rows.isEmpty) {
      return null;
    }
    final name = rows.first['name'];
    if (name is! String) {
      return null;
    }
    return RankedName(name: name, count: _asInt(rows.first['c']));
  }

  Future<int> _intValue(String sql, [List<Object?>? args]) async {
    final rows = await _db.rawQuery(sql, args);
    if (rows.isEmpty || rows.first.isEmpty) {
      return 0;
    }
    return _asInt(rows.first.values.first);
  }

  static int _asInt(Object? value) => value is num ? value.toInt() : 0;
}
