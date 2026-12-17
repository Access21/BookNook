import 'package:http/http.dart' as http;

import '../../../core/services/network.dart';
import '../domain/free_ebook.dart';

/// Reads Project Gutenberg's catalog through Gutendex (gutendex.com), a free
/// JSON API. Only public-domain books with a plain-text edition are listed.
class GutendexApi {
  GutendexApi(this._client);

  final http.Client _client;

  /// A page of the most downloaded English books (1-based).
  Future<EbookCatalog> popularPage(int page) =>
      _page({'languages': 'en'}, page);

  /// A page of books whose title or author matches [query].
  Future<EbookCatalog> searchPage(String query, int page) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return popularPage(page);
    }
    return _page({'search': trimmed}, page);
  }

  /// One book by its Project Gutenberg number, or null if it is gone.
  Future<FreeEbook?> book(int id) async {
    final json = await Network.getJson(
      _client,
      Uri.https('gutendex.com', '/books/$id/'),
      timeout: const Duration(seconds: 25),
    );
    return FreeEbook.fromGutendex(json);
  }

  Future<EbookCatalog> _page(Map<String, String> query, int page) async {
    final safePage = page.clamp(1, EbookCatalog.maxPages);
    final uri = Uri.https('gutendex.com', '/books/', {
      ...query,
      'copyright': 'false',
      'mime_type': 'text/plain',
      if (safePage > 1) 'page': '$safePage',
    });
    final json = await Network.getJson(
      _client,
      uri,
      timeout: const Duration(seconds: 25),
    );
    return EbookCatalog.fromGutendex(json, page: safePage);
  }
}
