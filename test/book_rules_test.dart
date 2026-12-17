import 'package:booknook/features/library/domain/book_rules.dart';
import 'package:booknook/shared/models/book.dart';
import 'package:booknook/shared/models/book_format.dart';
import 'package:booknook/shared/models/reading_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/test_database.dart';

void main() {
  final today = DateTime(2026, 6, 15);

  Book book({
    int totalPages = 300,
    int currentPage = 0,
    ReadingStatus status = ReadingStatus.wantToRead,
    BookFormat format = BookFormat.physical,
    int totalMinutes = 0,
    int listenedMinutes = 0,
    DateTime? started,
    DateTime? finished,
  }) {
    return testBook('Rules').copyWith(
      totalPages: totalPages,
      currentPage: currentPage,
      status: status,
      format: format,
      totalMinutes: totalMinutes,
      listenedMinutes: listenedMinutes,
      dateStarted: started,
      dateFinished: finished,
    );
  }

  group('progress', () {
    test('is current page / total pages', () {
      expect(BookRules.progress(book(currentPage: 75)), 0.25);
      expect(BookRules.progressPercent(book(currentPage: 75)), 25);
    });

    test('is safe for books without a page count', () {
      expect(BookRules.progress(book(totalPages: 0, currentPage: 12)), 0);
      expect(BookRules.pagesRemaining(book(totalPages: 0)), 0);
    });

    test('never exceeds 100% and never shows 100% unfinished', () {
      expect(BookRules.progress(book(currentPage: 999)), 1);
      expect(BookRules.progressPercent(book(currentPage: 299)), 99);
    });

    test('is 100% for completed books', () {
      final done = book(currentPage: 10, status: ReadingStatus.completed);
      expect(BookRules.progress(done), 1);
      expect(BookRules.progressPercent(done), 100);
      expect(BookRules.pagesRemaining(done), 0);
    });

    test('uses minutes for audiobooks', () {
      final audio = book(
        format: BookFormat.audiobook,
        totalMinutes: 600,
        listenedMinutes: 150,
      );
      expect(BookRules.progress(audio), 0.25);
      expect(BookRules.minutesRemaining(audio), 450);
    });

    test('pages remaining is total - current', () {
      expect(BookRules.pagesRemaining(book(currentPage: 120)), 180);
    });
  });

  group('reading duration', () {
    test('is finish date - start date', () {
      final done = book(
        status: ReadingStatus.completed,
        started: DateTime(2026, 6, 1),
        finished: DateTime(2026, 6, 11),
      );
      expect(BookRules.readingDurationDays(done, today), 10);
    });

    test('uses today for books still being read', () {
      final reading = book(
        status: ReadingStatus.reading,
        started: DateTime(2026, 6, 10),
      );
      expect(BookRules.readingDurationDays(reading, today), 5);
    });

    test('is null without a start date', () {
      expect(BookRules.readingDurationDays(book(), today), isNull);
    });

    test('is not thrown off by daylight saving changes', () {
      final done = book(
        status: ReadingStatus.completed,
        started: DateTime(2026, 3, 1),
        finished: DateTime(2026, 4, 1),
      );
      expect(BookRules.readingDurationDays(done, today), 31);
    });
  });

  group('status changes', () {
    test('starting records the start date once', () {
      final started = BookRules.applyStatus(
        book(),
        ReadingStatus.reading,
        today,
      );
      expect(started.dateStarted, today);

      final earlier = book(started: DateTime(2026, 1, 2));
      final restarted = BookRules.applyStatus(
        earlier,
        ReadingStatus.reading,
        today,
      );
      expect(restarted.dateStarted, DateTime(2026, 1, 2));
    });

    test('completing records the finish date and sets 100%', () {
      final done = BookRules.applyStatus(
        book(currentPage: 40, started: DateTime(2026, 6, 1)),
        ReadingStatus.completed,
        today,
      );
      expect(done.dateFinished, today);
      expect(done.currentPage, 300);
      expect(BookRules.progress(done), 1);
    });

    test('reopening a completed book clears its finish date', () {
      final done = book(
        status: ReadingStatus.completed,
        started: DateTime(2026, 6, 1),
        finished: DateTime(2026, 6, 10),
      );
      final reopened = BookRules.applyStatus(
        done,
        ReadingStatus.reading,
        today,
      );
      expect(reopened.status, ReadingStatus.reading);
      expect(reopened.dateFinished, isNull);
      expect(reopened.dateStarted, DateTime(2026, 6, 1));
    });

    test('progress on an unstarted book starts it', () {
      final updated = BookRules.withProgress(
        book(),
        currentPage: 20,
        now: today,
      );
      expect(updated.status, ReadingStatus.reading);
      expect(updated.dateStarted, today);
      expect(updated.currentPage, 20);
    });

    test('progress is clamped to the book length', () {
      final updated = BookRules.withProgress(
        book(status: ReadingStatus.reading),
        currentPage: 900,
        now: today,
      );
      expect(updated.currentPage, 300);
      expect(BookRules.reachedEnd(updated), isTrue);
    });
  });

  group('prepareForSave', () {
    test('trims text and derives the ISBN-13 from an ISBN-10', () {
      final prepared = BookRules.prepareForSave(
        book().copyWith(
          title: '  Dune  ',
          isbn10: '0-306-40615-2',
          genre: '  ',
        ),
        today,
      );
      expect(prepared.title, 'Dune');
      expect(prepared.isbn10, '0306406152');
      expect(prepared.isbn13, '9780306406157');
      expect(prepared.genre, isNull);
    });

    test('completed books get a finish date and full progress', () {
      final prepared = BookRules.prepareForSave(
        book(status: ReadingStatus.completed, currentPage: 3),
        today,
      );
      expect(prepared.dateFinished, today);
      expect(prepared.currentPage, 300);
    });

    test('books that are not completed have no finish date', () {
      final prepared = BookRules.prepareForSave(
        book(status: ReadingStatus.paused, finished: today),
        today,
      );
      expect(prepared.dateFinished, isNull);
      expect(prepared.dateStarted, today);
    });
  });

  group('validation', () {
    test('accepts a simple book', () {
      expect(BookRules.validate(book(), today), isEmpty);
    });

    test('requires a title', () {
      final errors = BookRules.validate(book().copyWith(title: '  '), today);
      expect(errors, contains('Please enter a title.'));
    });

    test('rejects a finish date before the start date', () {
      final errors = BookRules.validate(
        book(
          status: ReadingStatus.completed,
          started: DateTime(2026, 6, 10),
          finished: DateTime(2026, 6, 1),
        ),
        today,
      );
      expect(
        errors,
        contains('The finish date cannot be earlier than the start date.'),
      );
    });

    test('rejects dates in the future', () {
      final errors = BookRules.validate(
        book(started: DateTime(2026, 7, 1)),
        today,
      );
      expect(errors, contains('The start date cannot be in the future.'));
    });

    test('rejects a current page beyond the total', () {
      final errors = BookRules.validate(book(currentPage: 301), today);
      expect(
        errors,
        contains('The current page cannot be more than the total pages.'),
      );
    });

    test('rejects invalid ISBNs and ratings', () {
      final errors = BookRules.validate(
        book().copyWith(isbn13: '9780306406158', rating: 6),
        today,
      );
      expect(
        errors,
        contains('The ISBN-13 is not valid. Please check the digits.'),
      );
      expect(errors, contains('Ratings go from 1 to 5 stars.'));
    });
  });

  group('duplicates', () {
    test('match on ISBN', () {
      final a = book().copyWith(isbn13: '9780306406157');
      final b = testBook('Another title').copyWith(isbn13: '978-0-306-40615-7');
      expect(BookRules.looksLikeDuplicate(a, b), isTrue);
    });

    test('match on title and author, ignoring case and articles', () {
      final a = testBook('The Hobbit', author: 'J.R.R. Tolkien');
      final b = testBook('hobbit!', author: 'J. R. R. Tolkien');
      expect(BookRules.looksLikeDuplicate(a, b), isTrue);
    });

    test('different authors are different books', () {
      final a = testBook('Persuasion', author: 'Jane Austen');
      final b = testBook('Persuasion', author: 'Someone Else');
      expect(BookRules.looksLikeDuplicate(a, b), isFalse);
    });
  });
}
