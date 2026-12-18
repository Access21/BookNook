import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/services/cover_downloader.dart';
import '../../shared/models/book.dart';
import '../ebooks/data/catalog_cache.dart';
import '../ebooks/ebook_providers.dart';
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

/// One page of the books trending on Open Library, or why it couldn't be
/// loaded.
class TrendingPage {
  const TrendingPage({
    this.books = const [],
    required this.page,
    this.savedAt,
    this.error,
  });

  final List<BookSearchResult> books;
  final int page;

  /// When this page was saved on the phone, if it came from the saved copy.
  final DateTime? savedAt;
  final Object? error;

  bool get failed => error != null;

  /// Pages that can be browsed: always 10, the list is long.
  int get pageCount => BookSearchService.trendingMaxPages;

  String toJsonText() => jsonEncode({
    'v': 1,
    'page': page,
    'books': [for (final book in books) book.toJson()],
  });

  static TrendingPage? fromJsonText(String text, {DateTime? savedAt}) {
    try {
      final json = jsonDecode(text);
      if (json is! Map || json['v'] != 1 || json['books'] is! List) {
        return null;
      }
      final page = json['page'];
      final books = (json['books'] as List)
          .map(BookSearchResult.fromJson)
          .whereType<BookSearchResult>()
          .toList(growable: false);
      if (page is! int || books.isEmpty) {
        return null;
      }
      return TrendingPage(books: books, page: page, savedAt: savedAt);
    } on FormatException {
      return null;
    }
  }
}

/// A page (1-10) of the books trending on Open Library this month, for
/// Home. Like the free classics, a saved copy shows at once (also offline)
/// and is refreshed quietly when it is more than a day old. Never throws.
final trendingBooksPageProvider = FutureProvider.family<TrendingPage, int>((
  ref,
  page,
) async {
  final service = ref.watch(bookSearchServiceProvider);
  final cache = ref.watch(catalogCacheProvider);
  final key = CatalogCache.trendingKey(page);

  TrendingPage? saved;
  try {
    final text = await cache.readText(key);
    if (text != null) {
      saved = TrendingPage.fromJsonText(text.$1, savedAt: text.$2);
    }
  } on Object {
    saved = null;
  }
  final savedAt = saved?.savedAt;
  if (saved != null && savedAt != null) {
    if (!CatalogCache.isFresh(savedAt, DateTime.now())) {
      unawaited(_refreshTrending(ref, service, cache, key, page));
    }
    return saved;
  }

  try {
    final books = await service.trending(page);
    final fresh = TrendingPage(books: books, page: page);
    if (books.isNotEmpty) {
      try {
        await cache.writeText(key, fresh.toJsonText(), DateTime.now());
      } on Object {
        // Saving is a convenience; the page is shown either way.
      }
    }
    return fresh;
  } on Object catch (error) {
    return TrendingPage(page: page, error: error);
  }
});

Future<void> _refreshTrending(
  Ref ref,
  BookSearchService service,
  CatalogCache cache,
  String key,
  int page,
) async {
  try {
    final books = await service.trending(page);
    if (books.isEmpty) {
      return;
    }
    await cache.writeText(
      key,
      TrendingPage(books: books, page: page).toJsonText(),
      DateTime.now(),
    );
  } on Object {
    return; // Keep showing the saved copy.
  }
  if (ref.mounted) {
    ref.invalidateSelf();
  }
}

/// What identifies a found book when looking it up elsewhere.
typedef BookLookupKey = ({
  String title,
  String author,
  String? isbn13,
  String? isbn10,
  String? workKey,
  bool needsDescription,
});

BookLookupKey bookLookupKey(BookSearchResult result) => (
  title: result.title,
  author: result.firstAuthor,
  isbn13: result.isbn13,
  isbn10: result.isbn10,
  workKey: result.openLibraryKey,
  needsDescription: result.description == null,
);

/// Open Library readers' ratings (5 to 1 stars), the synopsis and, when
/// missing, a Google Books description of a found book. Never throws:
/// failures come back with an error.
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
              needsDescription: key.needsDescription,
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
