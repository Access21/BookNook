import 'package:http/http.dart' as http;

import '../../../core/services/network.dart';
import '../domain/free_ebook.dart';

/// Reads Project Gutenberg's catalog through Gutendex (gutendex.com), a free
/// JSON API. Only public-domain books with a plain-text edition are listed.
///
/// Gutendex is a free, volunteer-run service and is often slow (answers can
/// take 30 seconds or more) even on a fast connection, so requests wait
/// longer than usual and are tried twice.
class GutendexApi {
  GutendexApi(
    this._client, {
    this.timeout = const Duration(seconds: 40),
    this.retryDelay = const Duration(seconds: 2),
  });

  final http.Client _client;

  /// How long one attempt may take.
  final Duration timeout;

  /// The pause before the second attempt.
  final Duration retryDelay;

  /// Attempts per request.
  static const int attempts = 2;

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
  /// Tried once; [timeout] can shorten the wait.
  Future<FreeEbook?> book(int id, {Duration? timeout}) async {
    final json = await _getJson(
      Uri.https('gutendex.com', '/books/$id/'),
      tries: 1,
      timeout: timeout,
    );
    return FreeEbook.fromGutendex(json);
  }

  Future<EbookCatalog> _page(Map<String, String> query, int page) async {
    final safePage = page.clamp(1, EbookCatalog.maxPages);
    // Books without a plain-text edition are skipped while parsing, so the
    // service is asked for as little filtering as possible.
    final uri = Uri.https('gutendex.com', '/books/', {
      ...query,
      'copyright': 'false',
      if (safePage > 1) 'page': '$safePage',
    });
    final json = await _getJson(uri);
    return EbookCatalog.fromGutendex(json, page: safePage);
  }

  /// GETs JSON, trying again once after a timeout, a dropped connection or
  /// a server error.
  Future<Object?> _getJson(
    Uri uri, {
    int tries = attempts,
    Duration? timeout,
  }) async {
    for (var attempt = 1; ; attempt++) {
      try {
        return await Network.getJson(
          _client,
          uri,
          timeout: timeout ?? this.timeout,
        );
      } on NetworkException catch (error) {
        final retryable = switch (error.kind) {
          NetworkErrorKind.timeout ||
          NetworkErrorKind.server ||
          NetworkErrorKind.offline => true,
          _ => false,
        };
        if (!retryable || attempt >= tries) {
          rethrow;
        }
        await Future<void>.delayed(retryDelay);
      }
    }
  }
}
