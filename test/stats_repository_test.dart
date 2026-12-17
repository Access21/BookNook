import 'package:booknook/features/library/data/book_repository.dart';
import 'package:booknook/features/statistics/data/stats_repository.dart';
import 'package:booknook/shared/models/book_format.dart';
import 'package:booknook/shared/models/reading_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_database.dart';

void main() {
  late Database db;
  late BookRepository books;
  late StatsRepository stats;

  setUp(() async {
    db = await openTestDatabase();
    books = BookRepository(db, clock: () => testNow);
    stats = StatsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seed() async {
    // Completed this month, 10 days to read.
    await books.insert(
      testBook('One', author: 'Ann Leckie').copyWith(
        totalPages: 300,
        status: ReadingStatus.completed,
        dateStarted: DateTime(2026, 6, 1),
        dateFinished: DateTime(2026, 6, 11),
        genre: 'Sci-fi',
        rating: 4,
      ),
    );
    // Completed in March, 4 days to read.
    await books.insert(
      testBook('Two', author: 'ann leckie').copyWith(
        totalPages: 200,
        status: ReadingStatus.completed,
        dateStarted: DateTime(2026, 3, 1),
        dateFinished: DateTime(2026, 3, 5),
        genre: 'sci-fi',
        rating: 2,
      ),
    );
    // Completed last year.
    await books.insert(
      testBook('Three', author: 'Other').copyWith(
        totalPages: 100,
        status: ReadingStatus.completed,
        dateFinished: DateTime(2025, 12, 20),
      ),
    );
    // In progress.
    await books.insert(
      testBook('Four').copyWith(
        totalPages: 500,
        currentPage: 120,
        status: ReadingStatus.reading,
        isFavorite: true,
      ),
    );
    // Audiobooks don't add pages.
    await books.insert(
      testBook('Five').copyWith(
        format: BookFormat.audiobook,
        totalPages: 999,
        currentPage: 999,
        totalMinutes: 600,
        listenedMinutes: 60,
        status: ReadingStatus.reading,
      ),
    );
    // Want to read.
    await books.insert(testBook('Six'));
    // Archived books are left out.
    final archived = await books.insert(
      testBook(
        'Hidden',
      ).copyWith(totalPages: 1000, status: ReadingStatus.completed),
    );
    await books.setArchived(archived.id!, true);
  }

  test('dashboard figures come from stored records', () async {
    await seed();
    final dashboard = await stats.dashboard(testNow);

    expect(dashboard.totalBooks, 6);
    expect(dashboard.count(ReadingStatus.completed), 3);
    expect(dashboard.count(ReadingStatus.reading), 2);
    expect(dashboard.count(ReadingStatus.wantToRead), 1);
    expect(dashboard.pagesRead, 300 + 200 + 100 + 120);
    expect(dashboard.finishedThisMonth, 1);
    expect(dashboard.finishedThisYear, 2);
    expect(
      dashboard.currentlyReading.map((b) => b.title),
      unorderedEquals(['Four', 'Five']),
    );
    expect(dashboard.recentlyAdded, hasLength(6));

    expect(dashboard.monthlyFinished, hasLength(6));
    expect(dashboard.monthlyFinished.last.month, 6);
    expect(dashboard.monthlyFinished.last.count, 1);
    final march = dashboard.monthlyFinished.firstWhere((m) => m.month == 3);
    expect(march.count, 1);
  });

  test('statistics figures come from stored records', () async {
    await seed();
    final library = await stats.statistics(testNow);

    expect(library.totalBooks, 6);
    expect(library.completed, 3);
    expect(library.formatCounts[BookFormat.audiobook], 1);
    expect(library.formatCounts[BookFormat.physical], 5);
    expect(library.averageRating, 3);
    expect(library.ratedBooks, 2);
    expect(library.averageDurationDays, 7);
    expect(library.topAuthor?.count, 2);
    expect(library.topGenre?.name.toLowerCase(), 'sci-fi');
    expect(library.favoriteCount, 1);
    expect(library.monthlyCompleted, hasLength(12));
    expect(library.yearlyCompleted.map((y) => y.year), [2026, 2025]);
    expect(library.yearlyCompleted.first.count, 2);
  });

  test('an empty library has zeroes, not errors', () async {
    final dashboard = await stats.dashboard(testNow);
    expect(dashboard.isEmpty, isTrue);
    expect(dashboard.pagesRead, 0);
    expect(dashboard.monthlyFinished.every((m) => m.count == 0), isTrue);

    final library = await stats.statistics(testNow);
    expect(library.averageRating, isNull);
    expect(library.averageDurationDays, isNull);
    expect(library.topAuthor, isNull);
  });
}
