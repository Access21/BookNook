import 'package:http/http.dart' as http;

import '../../../core/services/network.dart';
import '../domain/free_ebook.dart';

/// Finds free classics through Open Library: works that have a Project
/// Gutenberg edition. Open Library answers in seconds; the book's text is
/// then downloaded from Project Gutenberg itself.
class OpenLibraryFreeBooks {
  OpenLibraryFreeBooks(
    this._client, {
    this.timeout = const Duration(seconds: 20),
    this.retryDelay = const Duration(seconds: 2),
  });

  final http.Client _client;
  final Duration timeout;
  final Duration retryDelay;

  /// Works with a Project Gutenberg edition, in Open Library's index.
  static const String gutenbergClause = 'ebook_provider:project_gutenberg';

  static const String fields =
      'key,title,author_name,cover_i,language,subject,id_project_gutenberg';

  /// A page (1-10) of the most-read free classics in English.
  Future<EbookCatalog> popularPage(int page) =>
      _page(gutenbergClause, page, extra: {'language': 'eng'});

  /// A page of free classics matching [query] (title, author or subject).
  Future<EbookCatalog> searchPage(String query, int page) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return popularPage(page);
    }
    return _page('$trimmed $gutenbergClause', page);
  }

  Future<EbookCatalog> _page(
    String q,
    int page, {
    Map<String, String> extra = const {},
  }) async {
    final safePage = page.clamp(1, EbookCatalog.maxPages);
    final json = await Network.getJsonWithRetry(
      _client,
      Uri.https('openlibrary.org', '/search.json', {
        'q': q,
        ...extra,
        'sort': 'readinglog',
        'fields': fields,
        'limit': '${EbookCatalog.pageSize}',
        'page': '$safePage',
      }),
      timeout: timeout,
      retryDelay: retryDelay,
    );
    if (json is! Map || json['docs'] is! List) {
      throw const NetworkException(NetworkErrorKind.badData);
    }
    return EbookCatalog.fromOpenLibrary(json, page: safePage);
  }
}
