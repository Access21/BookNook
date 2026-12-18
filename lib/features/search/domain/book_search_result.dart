import '../../../core/utils/isbn.dart';
import '../../../core/utils/languages.dart';
import '../../../core/utils/text_keys.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/book_format.dart';
import '../../library/domain/book_rules.dart';

enum SearchSource {
  googleBooks('Google Books'),
  openLibrary('Open Library');

  const SearchSource(this.label);

  final String label;
}

/// A book found online. Every field may be missing; the reader can correct
/// anything before saving.
class BookSearchResult {
  const BookSearchResult({
    required this.source,
    required this.title,
    this.authors = const [],
    this.isbn10,
    this.isbn13,
    this.publisher,
    this.publishedDate,
    this.description,
    this.pageCount,
    this.language,
    this.genre,
    this.coverUrl,
    this.openLibraryKey,
    this.averageRating,
    this.ratingsCount,
    this.gutenbergId,
  });

  final SearchSource source;
  final String title;
  final List<String> authors;
  final String? isbn10;
  final String? isbn13;
  final String? publisher;
  final String? publishedDate;
  final String? description;
  final int? pageCount;

  /// A language name such as "English".
  final String? language;
  final String? genre;
  final String? coverUrl;

  /// Open Library work key such as `/works/OL82563W`, used to fetch the
  /// synopsis when the search answer had none.
  final String? openLibraryKey;

  /// Readers' average star rating (1-5) reported by the search service.
  final double? averageRating;

  /// How many ratings [averageRating] is based on.
  final int? ratingsCount;

  /// The book's Project Gutenberg number when a free, public-domain
  /// edition exists there (it can then be read in BookNook).
  final int? gutenbergId;

  /// The first author, used to look the book up elsewhere.
  String get firstAuthor => authors.isEmpty ? '' : authors.first;

  String get authorLine => authors.join(', ');

  /// Two results with the same key describe the same book.
  String get dedupeKey {
    final isbn = isbn13 ?? (isbn10 == null ? null : Isbn.isbn10To13(isbn10!));
    if (isbn != null) {
      return 'isbn:$isbn';
    }
    final author = authors.isEmpty ? '' : authors.first;
    return 'title:${comparisonKey(title)}|${comparisonKey(author)}';
  }

  /// Fills any missing fields from [other].
  BookSearchResult mergeWith(BookSearchResult other) {
    return BookSearchResult(
      source: source,
      title: title.isNotEmpty ? title : other.title,
      authors: authors.isNotEmpty ? authors : other.authors,
      isbn10: isbn10 ?? other.isbn10,
      isbn13: isbn13 ?? other.isbn13,
      publisher: publisher ?? other.publisher,
      publishedDate: publishedDate ?? other.publishedDate,
      description: description ?? other.description,
      pageCount: pageCount ?? other.pageCount,
      language: language ?? other.language,
      genre: genre ?? other.genre,
      coverUrl: coverUrl ?? other.coverUrl,
      openLibraryKey: openLibraryKey ?? other.openLibraryKey,
      // Keep the rating based on more readers.
      averageRating: (ratingsCount ?? 0) >= (other.ratingsCount ?? 0)
          ? averageRating ?? other.averageRating
          : other.averageRating,
      ratingsCount: (ratingsCount ?? 0) >= (other.ratingsCount ?? 0)
          ? ratingsCount ?? other.ratingsCount
          : other.ratingsCount,
      gutenbergId: gutenbergId ?? other.gutenbergId,
    );
  }

  /// The fields kept when a page of results is saved on the phone.
  Map<String, Object?> toJson() => {
    'source': source.name,
    'title': title,
    'authors': authors,
    'isbn10': isbn10,
    'isbn13': isbn13,
    'publisher': publisher,
    'published': publishedDate,
    'description': description,
    'pages': pageCount,
    'language': language,
    'genre': genre,
    'cover': coverUrl,
    'work': openLibraryKey,
    'rating': averageRating,
    'ratings': ratingsCount,
    'gutenberg': gutenbergId,
  };

  /// Reads a result saved by [toJson], or null if it is unusable.
  static BookSearchResult? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    final title = json['title'];
    if (title is! String || title.trim().isEmpty) {
      return null;
    }
    String? text(String key) {
      final value = json[key];
      return value is String && value.trim().isNotEmpty ? value : null;
    }

    int? whole(String key) {
      final value = json[key];
      return value is int && value > 0 ? value : null;
    }

    final authors = json['authors'];
    final rating = json['rating'];
    final cover = text('cover');
    return BookSearchResult(
      source: SearchSource.values.firstWhere(
        (source) => source.name == json['source'],
        orElse: () => SearchSource.openLibrary,
      ),
      title: title,
      authors: authors is List
          ? authors.whereType<String>().toList(growable: false)
          : const [],
      isbn10: text('isbn10'),
      isbn13: text('isbn13'),
      publisher: text('publisher'),
      publishedDate: text('published'),
      description: text('description'),
      pageCount: whole('pages'),
      language: text('language'),
      genre: text('genre'),
      coverUrl: cover != null && cover.startsWith('https://') ? cover : null,
      openLibraryKey: text('work'),
      averageRating: rating is num && rating > 0 && rating <= 5
          ? rating.toDouble()
          : null,
      ratingsCount: whole('ratings'),
      gutenbergId: whole('gutenberg'),
    );
  }

  /// This result with [synopsis] as its description, when it had none.
  BookSearchResult withSynopsis(String? synopsis) {
    if (description != null || synopsis == null || synopsis.trim().isEmpty) {
      return this;
    }
    return mergeWith(
      BookSearchResult(source: source, title: '', description: synopsis),
    );
  }

  /// A new, unsaved book pre-filled with this result, trimmed to the
  /// limits BookRules accepts.
  Book toBook({String? coverPath, DateTime? now}) {
    final pages = pageCount ?? 0;
    return Book.create(
      title: limitText(title, BookRules.maxTitleLength) ?? title,
      author: limitText(authorLine, BookRules.maxAuthorLength) ?? '',
      now: now,
    ).copyWith(
      format: BookFormat.physical,
      totalPages: pages > 0 && pages <= BookRules.maxPages ? pages : 0,
      isbn10: isbn10,
      isbn13: isbn13,
      publisher: limitText(publisher, BookRules.maxShortTextLength),
      publishedDate: limitText(publishedDate, BookRules.maxShortTextLength),
      description: limitText(description, BookRules.maxLongTextLength),
      language: limitText(language, BookRules.maxShortTextLength),
      genre: limitText(genre, BookRules.maxShortTextLength),
      coverPath: coverPath,
    );
  }
}

/// The combined answer from all book services.
class SearchOutcome {
  const SearchOutcome({
    required this.results,
    this.failedSources = const [],
    this.error,
  });

  static const SearchOutcome empty = SearchOutcome(results: []);

  final List<BookSearchResult> results;

  /// Services that did not answer (the others' results are still shown).
  final List<SearchSource> failedSources;

  /// Set when no service could answer at all.
  final Object? error;
}
