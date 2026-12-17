import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/services/network.dart';
import '../../../core/utils/isbn.dart';
import '../../../core/utils/languages.dart';
import '../domain/book_search_result.dart';

/// Searches Google Books and Open Library together and merges the answers.
///
/// Only the words typed (or the scanned ISBN) are sent. No API keys are used,
/// so nothing secret lives in the app.
class BookSearchService {
  BookSearchService(this._client);

  final http.Client _client;

  /// Searches by title, author or ISBN. A valid ISBN switches to an exact
  /// ISBN lookup.
  Future<SearchOutcome> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return SearchOutcome.empty;
    }
    final isbn = Isbn.normalize(trimmed);
    if (Isbn.isValidIsbn13(isbn) || Isbn.isValidIsbn10(isbn)) {
      return lookupIsbn(isbn);
    }
    final answers = await Future.wait([
      _ask(SearchSource.googleBooks, () => _google(trimmed)),
      _ask(SearchSource.openLibrary, () => _openLibrary(trimmed)),
    ]);
    return combine(answers);
  }

  /// Finds a book by ISBN-10 or ISBN-13.
  Future<SearchOutcome> lookupIsbn(String isbn) async {
    final normalized = Isbn.normalize(isbn);
    final answers = await Future.wait([
      _ask(SearchSource.googleBooks, () => _google('isbn:$normalized')),
      _ask(
        SearchSource.openLibrary,
        () => _openLibrary(null, isbn: normalized),
      ),
    ]);
    final outcome = combine(answers);
    // Make sure the scanned ISBN is kept even if a service omitted it.
    final isbn13 = Isbn.isValidIsbn13(normalized)
        ? normalized
        : Isbn.isbn10To13(normalized);
    final isbn10 = Isbn.isValidIsbn10(normalized)
        ? normalized
        : Isbn.isbn13To10(normalized);
    return SearchOutcome(
      results: [
        for (final result in outcome.results)
          result.mergeWith(
            BookSearchResult(
              source: result.source,
              title: '',
              isbn13: isbn13,
              isbn10: isbn10,
              coverUrl: isbn13 == null
                  ? null
                  : 'https://covers.openlibrary.org/b/isbn/$isbn13-L.jpg?default=false',
            ),
          ),
      ],
      failedSources: outcome.failedSources,
      error: outcome.error,
    );
  }

  Future<SourceAnswer> _ask(
    SearchSource source,
    Future<List<BookSearchResult>> Function() request,
  ) async {
    try {
      return SourceAnswer(source, await request(), null);
    } on Object catch (error) {
      return SourceAnswer(source, const [], error);
    }
  }

  Future<List<BookSearchResult>> _google(String query) async {
    final uri = Uri.https('www.googleapis.com', '/books/v1/volumes', {
      'q': query,
      'maxResults': '20',
      'printType': 'books',
    });
    return parseGoogleBooks(await Network.getJson(_client, uri));
  }

  Future<List<BookSearchResult>> _openLibrary(
    String? query, {
    String? isbn,
  }) async {
    final uri = Uri.https('openlibrary.org', '/search.json', {
      if (query != null) 'q': query,
      if (isbn != null) 'isbn': isbn,
      'limit': '20',
      'fields':
          'key,title,author_name,first_publish_year,isbn,'
          'number_of_pages_median,cover_i,language,publisher,subject',
    });
    return parseOpenLibrary(await Network.getJson(_client, uri));
  }

  /// Merges answers: Google Books first, duplicates combined, and an error
  /// only when every service failed.
  static SearchOutcome combine(List<SourceAnswer> answers) {
    final merged = <String, BookSearchResult>{};
    for (final answer in answers) {
      for (final result in answer.results) {
        final key = result.dedupeKey;
        final existing = merged[key];
        merged[key] = existing == null ? result : existing.mergeWith(result);
      }
    }
    final failed = [
      for (final answer in answers)
        if (answer.error != null) answer.source,
    ];
    Object? error;
    if (failed.length == answers.length && answers.isNotEmpty) {
      error = answers
          .map((a) => a.error)
          .firstWhere(
            (e) => e is NetworkException && e.kind == NetworkErrorKind.offline,
            orElse: () => answers.first.error,
          );
    }
    return SearchOutcome(
      results: merged.values.toList(growable: false),
      failedSources: failed,
      error: error,
    );
  }

  /// Parses a Google Books `volumes` response.
  static List<BookSearchResult> parseGoogleBooks(Object? json) {
    if (json is! Map) {
      return const [];
    }
    final items = json['items'];
    if (items is! List) {
      return const [];
    }
    final results = <BookSearchResult>[];
    for (final item in items) {
      if (item is! Map) {
        continue;
      }
      final info = item['volumeInfo'];
      if (info is! Map) {
        continue;
      }
      final title = _string(info['title']);
      if (title == null) {
        continue;
      }
      String? isbn10;
      String? isbn13;
      final identifiers = info['industryIdentifiers'];
      if (identifiers is List) {
        for (final identifier in identifiers) {
          if (identifier is! Map) {
            continue;
          }
          final value = _string(identifier['identifier']);
          if (value == null) {
            continue;
          }
          final normalized = Isbn.normalize(value);
          if (identifier['type'] == 'ISBN_13' &&
              Isbn.isValidIsbn13(normalized)) {
            isbn13 ??= normalized;
          } else if (identifier['type'] == 'ISBN_10' &&
              Isbn.isValidIsbn10(normalized)) {
            isbn10 ??= normalized;
          }
        }
      }
      String? cover;
      final images = info['imageLinks'];
      if (images is Map) {
        cover =
            _string(images['thumbnail']) ?? _string(images['smallThumbnail']);
        if (cover != null) {
          cover = cover
              .replaceFirst('http://', 'https://')
              .replaceAll('&edge=curl', '');
        }
      }
      final categories = info['categories'];
      final pageCount = info['pageCount'];
      results.add(
        BookSearchResult(
          source: SearchSource.googleBooks,
          title: title,
          authors: _strings(info['authors']),
          isbn10: isbn10,
          isbn13: isbn13,
          publisher: _string(info['publisher']),
          publishedDate: _string(info['publishedDate']),
          description: _plainText(_string(info['description'])),
          pageCount: pageCount is int && pageCount > 0 ? pageCount : null,
          language: languageName(_string(info['language'])),
          genre: categories is List && categories.isNotEmpty
              ? _string(categories.first)
              : null,
          coverUrl: cover,
        ),
      );
    }
    return results;
  }

  /// Parses an Open Library `search.json` response.
  static List<BookSearchResult> parseOpenLibrary(Object? json) {
    if (json is! Map) {
      return const [];
    }
    final docs = json['docs'];
    if (docs is! List) {
      return const [];
    }
    final results = <BookSearchResult>[];
    for (final doc in docs) {
      if (doc is! Map) {
        continue;
      }
      final title = _string(doc['title']);
      if (title == null) {
        continue;
      }
      String? isbn10;
      String? isbn13;
      for (final value in _strings(doc['isbn'])) {
        final normalized = Isbn.normalize(value);
        if (isbn13 == null && Isbn.isValidIsbn13(normalized)) {
          isbn13 = normalized;
        } else if (isbn10 == null && Isbn.isValidIsbn10(normalized)) {
          isbn10 = normalized;
        }
        if (isbn10 != null && isbn13 != null) {
          break;
        }
      }
      final coverId = doc['cover_i'];
      final year = doc['first_publish_year'];
      final pages = doc['number_of_pages_median'];
      final languages = _strings(doc['language']);
      final publishers = _strings(doc['publisher']);
      final subjects = _strings(doc['subject']);
      results.add(
        BookSearchResult(
          source: SearchSource.openLibrary,
          title: title,
          authors: _strings(doc['author_name']),
          isbn10: isbn10,
          isbn13: isbn13,
          publisher: publishers.isEmpty ? null : publishers.first,
          publishedDate: year is int ? '$year' : null,
          pageCount: pages is int && pages > 0 ? pages : null,
          language: languages.isEmpty ? null : languageName(languages.first),
          genre: subjects.isEmpty || subjects.first.length > 40
              ? null
              : subjects.first,
          coverUrl: coverId is int && coverId > 0
              ? 'https://covers.openlibrary.org/b/id/$coverId-L.jpg?default=false'
              : null,
        ),
      );
    }
    return results;
  }

  static String? _string(Object? value) {
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static List<String> _strings(Object? value) {
    if (value is! List) {
      return const [];
    }
    return value.map(_string).whereType<String>().toList(growable: false);
  }

  /// Google Books descriptions may contain simple HTML.
  static String? _plainText(String? html) {
    if (html == null) {
      return null;
    }
    final text = html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    return text.isEmpty ? null : text;
  }
}

/// One service's answer: its results, or the error it failed with.
class SourceAnswer {
  const SourceAnswer(this.source, this.results, this.error);

  final SearchSource source;
  final List<BookSearchResult> results;
  final Object? error;
}

final bookSearchServiceProvider = Provider<BookSearchService>(
  (ref) => BookSearchService(ref.watch(httpClientProvider)),
);
