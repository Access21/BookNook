import '../../../shared/models/book.dart';
import '../../../shared/models/book_format.dart';
import '../../../shared/models/reading_status.dart';

/// A count for one calendar month.
class MonthlyCount {
  const MonthlyCount({
    required this.year,
    required this.month,
    required this.count,
  });

  final int year;
  final int month;
  final int count;

  DateTime get date => DateTime(year, month);
}

/// A count for one calendar year.
class YearlyCount {
  const YearlyCount({required this.year, required this.count});

  final int year;
  final int count;
}

/// A name (author or genre) and how many completed books it has.
class RankedName {
  const RankedName({required this.name, required this.count});

  final String name;
  final int count;
}

/// Everything the Home dashboard shows, computed from stored records.
class DashboardStats {
  const DashboardStats({
    required this.totalBooks,
    required this.statusCounts,
    required this.pagesRead,
    required this.finishedThisMonth,
    required this.finishedThisYear,
    required this.currentlyReading,
    required this.recentlyAdded,
    required this.monthlyFinished,
  });

  factory DashboardStats.empty(DateTime now) => DashboardStats(
    totalBooks: 0,
    statusCounts: const {},
    pagesRead: 0,
    finishedThisMonth: 0,
    finishedThisYear: 0,
    currentlyReading: const [],
    recentlyAdded: const [],
    monthlyFinished: lastMonths(now, 6, const {}),
  );

  /// Active (not archived) books.
  final int totalBooks;
  final Map<ReadingStatus, int> statusCounts;

  /// Pages of printed and e-books read so far: full length for completed
  /// books plus the current page of everything else.
  final int pagesRead;
  final int finishedThisMonth;
  final int finishedThisYear;
  final List<Book> currentlyReading;
  final List<Book> recentlyAdded;

  /// Books finished per month, oldest first.
  final List<MonthlyCount> monthlyFinished;

  bool get isEmpty => totalBooks == 0;

  int count(ReadingStatus status) => statusCounts[status] ?? 0;
}

/// The full statistics screen, computed from stored records.
class LibraryStatistics {
  const LibraryStatistics({
    required this.totalBooks,
    required this.statusCounts,
    required this.formatCounts,
    required this.pagesRead,
    required this.averageRating,
    required this.ratedBooks,
    required this.averageDurationDays,
    required this.topAuthor,
    required this.topGenre,
    required this.favoriteCount,
    required this.monthlyCompleted,
    required this.yearlyCompleted,
  });

  factory LibraryStatistics.empty(DateTime now) => LibraryStatistics(
    totalBooks: 0,
    statusCounts: const {},
    formatCounts: const {},
    pagesRead: 0,
    averageRating: null,
    ratedBooks: 0,
    averageDurationDays: null,
    topAuthor: null,
    topGenre: null,
    favoriteCount: 0,
    monthlyCompleted: lastMonths(now, 12, const {}),
    yearlyCompleted: const [],
  );

  final int totalBooks;
  final Map<ReadingStatus, int> statusCounts;
  final Map<BookFormat, int> formatCounts;
  final int pagesRead;
  final double? averageRating;
  final int ratedBooks;

  /// Average days from start to finish across completed books with both
  /// dates recorded.
  final double? averageDurationDays;
  final RankedName? topAuthor;
  final RankedName? topGenre;
  final int favoriteCount;

  /// Books completed per month for the last 12 months, oldest first.
  final List<MonthlyCount> monthlyCompleted;

  /// Books completed per year, newest first.
  final List<YearlyCount> yearlyCompleted;

  bool get isEmpty => totalBooks == 0;

  int count(ReadingStatus status) => statusCounts[status] ?? 0;

  int get completed => count(ReadingStatus.completed);
}

/// Builds [months] consecutive monthly buckets ending with the month of
/// [now]. [counts] is keyed by `yyyy-MM`; missing months count as zero.
List<MonthlyCount> lastMonths(
  DateTime now,
  int months,
  Map<String, int> counts,
) {
  return List<MonthlyCount>.generate(months, (index) {
    final date = DateTime(now.year, now.month - (months - 1 - index));
    final key =
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}';
    return MonthlyCount(
      year: date.year,
      month: date.month,
      count: counts[key] ?? 0,
    );
  }, growable: false);
}
