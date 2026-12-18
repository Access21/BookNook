import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/services/cover_downloader.dart';
import '../../shared/models/book.dart';
import '../library/library_providers.dart';
import 'data/book_search_service.dart';
import 'domain/book_search_result.dart';
import 'domain/community_info.dart';

/// Books matching a search on Home, from Google Books and Open Library.
/// Answers are kept for the session, so going back to a search is instant.
/// Never throws: failures come back as a [SearchOutcome] with an error.
final anyBookSearchProvider = FutureProvider.family<SearchOutcome, String>((
  ref,
  query,
) async {
  try {
    return await ref.watch(bookSearchServiceProvider).search(query);
  } on Object catch (error) {
    return SearchOutcome(results: const [], error: error);
  }
});

/// What identifies a found book when looking it up elsewhere.
typedef BookLookupKey = ({
  String title,
  String author,
  String? isbn13,
  String? isbn10,
  String? workKey,
});

BookLookupKey bookLookupKey(BookSearchResult result) => (
  title: result.title,
  author: result.firstAuthor,
  isbn13: result.isbn13,
  isbn10: result.isbn10,
  workKey: result.openLibraryKey,
);

/// Open Library readers' ratings (5 to 1 stars) and the synopsis of a
/// found book. Never throws: failures come back with an error.
final communityInfoProvider =
    FutureProvider.family<CommunityInfo, BookLookupKey>((ref, key) async {
      try {
        return await ref
            .watch(bookSearchServiceProvider)
            .communityInfo(
              workKey: key.workKey,
              title: key.title,
              author: key.author,
              isbn13: key.isbn13,
              isbn10: key.isbn10,
            );
      } on Object catch (error) {
        return CommunityInfo(error: error);
      }
    });

/// What identifies a found book when looking for it in the library.
typedef BookMatchKey = ({
  String title,
  String author,
  String? isbn13,
  String? isbn10,
});

BookMatchKey bookMatchKey(BookSearchResult result) => (
  title: result.title,
  author: result.authorLine,
  isbn13: result.isbn13,
  isbn10: result.isbn10,
);

/// The library book that is the same as a found book (same ISBN, or same
/// title and author), or null. Refreshes when the library changes. Never
/// throws.
final libraryMatchProvider = FutureProvider.family<Book?, BookMatchKey>((
  ref,
  key,
) async {
  ref.watch(dataRevisionProvider);
  try {
    final matches = await ref
        .watch(bookRepositoryProvider)
        .findPossibleDuplicates(_probe(key));
    return matches.isEmpty ? null : matches.first;
  } on Object {
    return null;
  }
});

Book _probe(BookMatchKey key) => Book.create(
  title: key.title,
  author: key.author,
).copyWith(isbn13: key.isbn13, isbn10: key.isbn10);

/// Rating and reviewing a found book, which adds it to the library first
/// when it isn't there yet.
class FoundBookActions extends Notifier<void> {
  @override
  void build() {}

  /// The library copy of [result]: the existing one, or a new Want to Read
  /// book with its details, synopsis and cover.
  Future<Book> ensureInLibrary(BookSearchResult result) async {
    final library = ref.read(bookActionsProvider.notifier);
    final matches = await library.findPossibleDuplicates(
      _probe(bookMatchKey(result)),
    );
    if (matches.isNotEmpty) {
      return matches.first;
    }
    final coverPath = await ref
        .read(coverDownloaderProvider)
        .download(result.coverUrl);
    try {
      return await library.add(result.toBook(coverPath: coverPath));
    } on Object {
      await ref.read(coverStorageProvider).delete(coverPath);
      rethrow;
    }
  }

  /// Rates [result] from 1 to 5 stars, or clears the rating with null.
  Future<Book> rate(BookSearchResult result, int? rating) async {
    final book = await ensureInLibrary(result);
    return ref.read(bookActionsProvider.notifier).setRating(book, rating);
  }

  /// Saves the reader's own review of [result] (empty clears it).
  Future<Book> saveReview(BookSearchResult result, String review) async {
    final book = await ensureInLibrary(result);
    final text = review.trim();
    return ref
        .read(bookActionsProvider.notifier)
        .save(book.copyWith(review: text.isEmpty ? null : text));
  }
}

final foundBookActionsProvider = NotifierProvider<FoundBookActions, void>(
  FoundBookActions.new,
);
