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
