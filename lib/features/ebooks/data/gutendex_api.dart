import 'package:http/http.dart' as http;

import '../../../core/services/network.dart';
import '../domain/free_ebook.dart';

/// Reads Project Gutenberg's catalog through Gutendex (gutendex.com), a free
/// JSON API. Only public-domain books with a plain-text edition are listed.
class GutendexApi {
  GutendexApi(this._client);

  final http.Client _client;

  /// The most downloaded English books.
  Future<List<FreeEbook>> popular() => _books({'languages': 'en'});

  /// Books whose title or author matches [query].
  Future<List<FreeEbook>> search(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return popular();
    }
    return _books({'search': trimmed});
  }

  Future<List<FreeEbook>> _books(Map<String, String> query) async {
    final uri = Uri.https('gutendex.com', '/books/', {
      ...query,
      'copyright': 'false',
      'mime_type': 'text/plain',
    });
    final json = await Network.getJson(
      _client,
      uri,
      timeout: const Duration(seconds: 25),
    );
    return FreeEbook.parseCatalog(json);
  }
}
