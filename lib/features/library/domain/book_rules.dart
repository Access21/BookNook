import 'dart:math';

import '../../../core/utils/app_dates.dart';
import '../../../core/utils/isbn.dart';
import '../../../core/utils/text_keys.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/reading_status.dart';

/// Thrown when a book breaks a business rule and cannot be saved.
class BookValidationException implements Exception {
  BookValidationException(this.errors);

  final List<String> errors;

  String get message => errors.join('\n');

  @override
  String toString() => 'BookValidationException: $message';
}

/// Business rules for books: progress maths, status transitions and
/// validation. Everything here is pure so it can be unit tested.
abstract final class BookRules {
  static const int maxPages = 100000;
  static const int maxMinutes = 100000;
  static const int maxTitleLength = 300;
  static const int maxAuthorLength = 200;
  static const int maxShortTextLength = 120;
  static const int maxLongTextLength = 20000;

  /// Reading progress from 0.0 to 1.0.
  ///
  /// Progress = current page / total pages (or listened / total minutes for
  /// audiobooks). Completed books are always 100%. Books with an unknown
  /// length report 0% instead of dividing by zero.
  static double progress(Book book) {
    if (book.status == ReadingStatus.completed) {
      return 1;
    }
    if (book.format.isAudio) {
      if (book.totalMinutes <= 0) {
        return 0;
      }
      return (book.listenedMinutes / book.totalMinutes).clamp(0.0, 1.0);
    }
    if (book.totalPages <= 0) {
      return 0;
    }
    return (book.currentPage / book.totalPages).clamp(0.0, 1.0);
  }

  /// Whole percent. Rounds down so an unfinished book never shows 100%.
  static int progressPercent(Book book) {
    if (book.status == ReadingStatus.completed) {
      return 100;
    }
    return (progress(book) * 100).floor();
  }

  /// Total pages - current page, never negative.
  static int pagesRemaining(Book book) {
    if (book.totalPages <= 0 || book.status == ReadingStatus.completed) {
      return 0;
    }
    return max(0, book.totalPages - book.currentPage);
  }

  static int minutesRemaining(Book book) {
    if (book.totalMinutes <= 0 || book.status == ReadingStatus.completed) {
      return 0;
    }
    return max(0, book.totalMinutes - book.listenedMinutes);
  }

  /// Whether the book's length is known, so progress can be measured.
  static bool hasLength(Book book) =>
      book.format.isAudio ? book.totalMinutes > 0 : book.totalPages > 0;

  /// Reading duration in days: finish date - start date. For books still in
  /// progress (or paused) it is measured up to [today]. Null when there is no
  /// start date or the book has not been started.
  static int? readingDurationDays(Book book, DateTime today) {
    final start = book.dateStarted;
    if (start == null || book.status == ReadingStatus.wantToRead) {
      return null;
    }
    final DateTime end;
    if (book.status == ReadingStatus.completed) {
      final finished = book.dateFinished;
      if (finished == null) {
        return null;
      }
      end = finished;
    } else {
      end = book.dateFinished ?? today;
    }
    return max(0, AppDates.daysBetween(start, end));
  }

  /// Applies a status change and the automatic date and progress rules:
  ///
  /// - Starting (reading or paused) records the start date if missing.
  /// - Completing records the finish date if missing and sets 100% progress.
  /// - Leaving "completed" clears the finish date so it can be corrected.
  static Book applyStatus(Book book, ReadingStatus status, DateTime now) {
    final today = AppDates.dateOnly(now);
    switch (status) {
      case ReadingStatus.reading:
      case ReadingStatus.paused:
        return book.copyWith(
          status: status,
          dateStarted: book.dateStarted ?? today,
          dateFinished: null,
        );
      case ReadingStatus.completed:
        final finished = book.dateFinished ?? today;
        final started = book.dateStarted;
        return book.copyWith(
          status: status,
          dateFinished: finished,
          dateStarted: started != null && AppDates.isAfterDay(started, finished)
              ? finished
              : started,
          currentPage: book.totalPages > 0 ? book.totalPages : book.currentPage,
          listenedMinutes: book.totalMinutes > 0
              ? book.totalMinutes
              : book.listenedMinutes,
        );
      case ReadingStatus.wantToRead:
      case ReadingStatus.abandoned:
        return book.copyWith(status: status, dateFinished: null);
    }
  }

  /// Records new progress. Progress is clamped to the book's length, and
  /// making progress on a book that was not being read starts it.
  static Book withProgress(
    Book book, {
    int? currentPage,
    int? listenedMinutes,
    required DateTime now,
  }) {
    var updated = book;
    if (currentPage != null) {
      var page = max(0, currentPage);
      if (book.totalPages > 0) {
        page = min(page, book.totalPages);
      }
      updated = updated.copyWith(currentPage: page);
    }
    if (listenedMinutes != null) {
      var minutes = max(0, listenedMinutes);
      if (book.totalMinutes > 0) {
        minutes = min(minutes, book.totalMinutes);
      }
      updated = updated.copyWith(listenedMinutes: minutes);
    }
    final hasProgress = updated.format.isAudio
        ? updated.listenedMinutes > 0
        : updated.currentPage > 0;
    if (hasProgress &&
        (updated.status == ReadingStatus.wantToRead ||
            updated.status == ReadingStatus.paused)) {
      updated = applyStatus(updated, ReadingStatus.reading, now);
    }
    return updated;
  }

  /// Whether the latest progress reached the end of the book.
  static bool reachedEnd(Book book) {
    if (book.status == ReadingStatus.completed || !hasLength(book)) {
      return false;
    }
    return book.format.isAudio
        ? book.listenedMinutes >= book.totalMinutes
        : book.currentPage >= book.totalPages;
  }

  /// Cleans up a book before it is saved: trims text, normalises ISBNs,
  /// keeps progress within 0-100% and enforces the status date rules.
  static Book prepareForSave(Book book, DateTime now) {
    final today = AppDates.dateOnly(now);
    var isbn10 = _cleanIsbn(book.isbn10);
    var isbn13 = _cleanIsbn(book.isbn13);
    if (isbn13 == null && isbn10 != null) {
      isbn13 = Isbn.isbn10To13(isbn10);
    }
    if (isbn10 == null && isbn13 != null) {
      isbn10 = Isbn.isbn13To10(isbn13);
    }

    var prepared = book.copyWith(
      title: book.title.trim(),
      author: book.author.trim(),
      isbn10: isbn10,
      isbn13: isbn13,
      publisher: cleanText(book.publisher),
      publishedDate: cleanText(book.publishedDate),
      genre: cleanText(book.genre),
      description: cleanText(book.description),
      language: cleanText(book.language),
      review: cleanText(book.review),
      notes: cleanText(book.notes),
      totalPages: max(0, book.totalPages),
      currentPage: max(0, book.currentPage),
      totalMinutes: max(0, book.totalMinutes),
      listenedMinutes: max(0, book.listenedMinutes),
      dateAdded: AppDates.dateOnly(book.dateAdded),
    );

    if (prepared.totalPages > 0 && prepared.currentPage > prepared.totalPages) {
      prepared = prepared.copyWith(currentPage: prepared.totalPages);
    }
    if (prepared.totalMinutes > 0 &&
        prepared.listenedMinutes > prepared.totalMinutes) {
      prepared = prepared.copyWith(listenedMinutes: prepared.totalMinutes);
    }

    switch (prepared.status) {
      case ReadingStatus.completed:
        prepared = prepared.copyWith(
          dateFinished: prepared.dateFinished ?? today,
          currentPage: prepared.totalPages > 0
              ? prepared.totalPages
              : prepared.currentPage,
          listenedMinutes: prepared.totalMinutes > 0
              ? prepared.totalMinutes
              : prepared.listenedMinutes,
        );
      case ReadingStatus.reading:
      case ReadingStatus.paused:
        prepared = prepared.copyWith(
          dateStarted: prepared.dateStarted ?? today,
          dateFinished: null,
        );
      case ReadingStatus.wantToRead:
      case ReadingStatus.abandoned:
        prepared = prepared.copyWith(dateFinished: null);
    }
    return prepared;
  }

  /// Returns every rule the book breaks. An empty list means it can be saved.
  static List<String> validate(Book book, DateTime now) {
    final today = AppDates.dateOnly(now);
    final errors = <String>[];

    final title = book.title.trim();
    if (title.isEmpty) {
      errors.add('Please enter a title.');
    } else if (title.length > maxTitleLength) {
      errors.add('The title is too long (max $maxTitleLength characters).');
    }
    if (book.author.trim().length > maxAuthorLength) {
      errors.add(
        'The author name is too long (max $maxAuthorLength characters).',
      );
    }

    if (book.totalPages < 0 || book.totalPages > maxPages) {
      errors.add('Total pages must be between 0 and $maxPages.');
    }
    if (book.currentPage < 0) {
      errors.add('The current page cannot be negative.');
    } else if (book.totalPages > 0 && book.currentPage > book.totalPages) {
      errors.add('The current page cannot be more than the total pages.');
    }
    if (book.totalMinutes < 0 || book.totalMinutes > maxMinutes) {
      errors.add('The audiobook length is not valid.');
    }
    if (book.listenedMinutes < 0) {
      errors.add('Listening progress cannot be negative.');
    } else if (book.totalMinutes > 0 &&
        book.listenedMinutes > book.totalMinutes) {
      errors.add('Listening progress cannot be longer than the audiobook.');
    }

    final started = book.dateStarted;
    final finished = book.dateFinished;
    if (started != null && AppDates.isAfterDay(started, today)) {
      errors.add('The start date cannot be in the future.');
    }
    if (finished != null && AppDates.isAfterDay(finished, today)) {
      errors.add('The finish date cannot be in the future.');
    }
    if (started != null &&
        finished != null &&
        AppDates.isAfterDay(started, finished)) {
      errors.add('The finish date cannot be earlier than the start date.');
    }

    final rating = book.rating;
    if (rating != null && (rating < 1 || rating > 5)) {
      errors.add('Ratings go from 1 to 5 stars.');
    }

    final isbn10 = _cleanIsbn(book.isbn10);
    if (isbn10 != null && !Isbn.isValidIsbn10(isbn10)) {
      errors.add('The ISBN-10 is not valid. Please check the digits.');
    }
    final isbn13 = _cleanIsbn(book.isbn13);
    if (isbn13 != null && !Isbn.isValidIsbn13(isbn13)) {
      errors.add('The ISBN-13 is not valid. Please check the digits.');
    }

    final shortFields = {
      'Publisher': book.publisher,
      'Publication date': book.publishedDate,
      'Genre': book.genre,
      'Language': book.language,
    };
    for (final entry in shortFields.entries) {
      final value = entry.value;
      if (value != null && value.trim().length > maxShortTextLength) {
        errors.add(
          '${entry.key} is too long (max $maxShortTextLength characters).',
        );
      }
    }
    final longFields = {
      'Description': book.description,
      'Review': book.review,
      'Notes': book.notes,
    };
    for (final entry in longFields.entries) {
      final value = entry.value;
      if (value != null && value.length > maxLongTextLength) {
        errors.add(
          '${entry.key} is too long (max $maxLongTextLength characters).',
        );
      }
    }
    return errors;
  }

  static void validateOrThrow(Book book, DateTime now) {
    final errors = validate(book, now);
    if (errors.isNotEmpty) {
      throw BookValidationException(errors);
    }
  }

  /// Whether [other] looks like the same book as [book]: same ISBN, or the
  /// same title by the same (or an unknown) author.
  static bool looksLikeDuplicate(Book book, Book other) {
    if (book.id != null && book.id == other.id) {
      return false;
    }
    final isbn13 = _cleanIsbn(book.isbn13);
    final isbn10 = _cleanIsbn(book.isbn10);
    if (isbn13 != null && isbn13 == _cleanIsbn(other.isbn13)) {
      return true;
    }
    if (isbn10 != null && isbn10 == _cleanIsbn(other.isbn10)) {
      return true;
    }
    final titleKey = comparisonKey(book.title);
    if (titleKey.isEmpty || titleKey != comparisonKey(other.title)) {
      return false;
    }
    final authorKey = comparisonKey(book.author);
    final otherAuthorKey = comparisonKey(other.author);
    return authorKey.isEmpty ||
        otherAuthorKey.isEmpty ||
        authorKey == otherAuthorKey;
  }

  static String? _cleanIsbn(String? value) {
    final cleaned = cleanText(value);
    return cleaned == null ? null : Isbn.normalize(cleaned);
  }
}
