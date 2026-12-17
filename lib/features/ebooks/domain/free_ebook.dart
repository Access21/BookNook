import '../../../core/utils/languages.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/book_format.dart';
import '../../library/domain/book_rules.dart';

/// A free, public-domain ebook from Project Gutenberg (via the Gutendex
/// catalog).
class FreeEbook {
  const FreeEbook({
    required this.id,
    required this.title,
    this.authors = const [],
    this.languages = const [],
    this.subjects = const [],
    this.bookshelves = const [],
    this.summary,
    this.coverUrl,
    this.textUrl,
    this.downloadCount = 0,
  });

  static const String source = 'gutenberg';

  final int id;
  final String title;

  /// Display names, e.g. "Jane Austen".
  final List<String> authors;
  final List<String> languages;
  final List<String> subjects;
  final List<String> bookshelves;
  final String? summary;
  final String? coverUrl;

  /// Plain-text download, read inside BookNook.
  final String? textUrl;
  final int downloadCount;

  String get sourceId => '$id';

  String get authorLine =>
      authors.isEmpty ? 'Unknown author' : authors.take(2).join(', ');

  String? get languageLabel =>
      languages.isEmpty ? null : languageName(languages.first);

  /// A short genre from Gutenberg's shelves or subjects.
  String? get genre {
    for (final shelf in bookshelves) {
      final name = shelf.replaceFirst(RegExp(r'^Category:\s*'), '').trim();
      if (name.isNotEmpty && name.length <= 40) {
        return name;
      }
    }
    for (final subject in subjects) {
      final name = subject.split(' -- ').first.trim();
      if (name.isNotEmpty && name.length <= 40) {
        return name;
      }
    }
    return null;
  }

  /// The library book created when this ebook is downloaded.
  Book toBook({required int totalPages, String? coverPath, DateTime? now}) {
    final description =
        summary ??
        (subjects.isEmpty ? null : 'Subjects: ${subjects.take(6).join('; ')}');
    return Book.create(
      title: limitText(title, BookRules.maxTitleLength) ?? 'Untitled',
      author:
          limitText(
            authors.isEmpty ? '' : authors.take(2).join(', '),
            BookRules.maxAuthorLength,
          ) ??
          '',
      now: now,
    ).copyWith(
      format: BookFormat.ebook,
      totalPages: totalPages.clamp(0, BookRules.maxPages),
      publisher: 'Project Gutenberg',
      language: limitText(languageLabel, BookRules.maxShortTextLength),
      genre: limitText(genre, BookRules.maxShortTextLength),
      description: limitText(description, 4000),
      coverPath: coverPath,
    );
  }

  /// "Austen, Jane" → "Jane Austen".
  static String displayName(String name) {
    final cleaned = name.replaceAll(RegExp(r'\s*\(.*?\)\s*'), ' ').trim();
    final comma = cleaned.indexOf(',');
    if (comma <= 0) {
      return cleaned;
    }
    final last = cleaned.substring(0, comma).trim();
    final first = cleaned.substring(comma + 1).trim();
    return first.isEmpty ? last : '$first $last';
  }

  /// Parses one Gutendex book, or returns null if it has no plain text.
  static FreeEbook? fromGutendex(Object? json) {
    if (json is! Map) {
      return null;
    }
    final id = json['id'];
    final title = json['title'];
    if (id is! int || title is! String || title.trim().isEmpty) {
      return null;
    }
    final formats = json['formats'];
    String? textUrl;
    String? coverUrl;
    if (formats is Map) {
      String? fallbackText;
      for (final entry in formats.entries) {
        final key = '${entry.key}';
        final value = entry.value;
        if (value is! String || value.endsWith('.zip')) {
          continue;
        }
        if (key.startsWith('text/plain')) {
          if (key.contains('utf-8')) {
            textUrl ??= value;
          } else {
            fallbackText ??= value;
          }
        } else if (key == 'image/jpeg') {
          coverUrl = value;
        }
      }
      textUrl ??= fallbackText;
    }
    if (textUrl == null) {
      return null;
    }

    List<String> strings(Object? value) => value is List
        ? value
              .whereType<String>()
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList()
        : const [];

    final authors = <String>[];
    final rawAuthors = json['authors'];
    if (rawAuthors is List) {
      for (final author in rawAuthors) {
        if (author is Map && author['name'] is String) {
          authors.add(displayName(author['name'] as String));
        }
      }
    }
    final summaries = strings(json['summaries']);
    final downloads = json['download_count'];
    return FreeEbook(
      id: id,
      title: title.trim(),
      authors: authors,
      languages: strings(json['languages']),
      subjects: strings(json['subjects']),
      bookshelves: strings(json['bookshelves']),
      summary: summaries.isEmpty ? null : summaries.first,
      coverUrl: coverUrl?.replaceFirst('http://', 'https://'),
      textUrl: textUrl.replaceFirst('http://', 'https://'),
      downloadCount: downloads is int ? downloads : 0,
    );
  }

  /// Parses a Gutendex `/books/` page.
  static List<FreeEbook> parseCatalog(Object? json) {
    if (json is! Map) {
      return const [];
    }
    final results = json['results'];
    if (results is! List) {
      return const [];
    }
    return results
        .map(fromGutendex)
        .whereType<FreeEbook>()
        .toList(growable: false);
  }
}

/// One page of the catalog, or the reason it couldn't be loaded. Providers
/// return this instead of throwing so an offline phone doesn't retry
/// endlessly.
class EbookCatalog {
  const EbookCatalog({
    this.books = const [],
    this.page = 1,
    this.totalCount = 0,
    this.error,
  });

  /// Gutendex returns 32 books per page.
  static const int pageSize = 32;

  /// Browsing stops after this many pages.
  static const int maxPages = 10;

  final List<FreeEbook> books;
  final int page;

  /// How many books match in the whole catalog.
  final int totalCount;
  final Object? error;

  bool get failed => error != null;

  /// Pages available to browse: at least 1, at most [maxPages].
  int get pageCount {
    final pages = (totalCount / pageSize).ceil();
    if (pages < 1) {
      return 1;
    }
    return pages > maxPages ? maxPages : pages;
  }

  /// Parses a Gutendex `/books/` page.
  static EbookCatalog fromGutendex(Object? json, {required int page}) {
    final count = json is Map ? json['count'] : null;
    final books = FreeEbook.parseCatalog(json);
    return EbookCatalog(
      books: books,
      page: page,
      totalCount: count is int ? count : books.length,
    );
  }
}
