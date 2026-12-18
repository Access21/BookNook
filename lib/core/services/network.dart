import 'dart:async';
import 'dart:convert';
import 'dart:io' show HandshakeException, SocketException;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../constants/app_info.dart';

enum NetworkErrorKind { offline, timeout, server, notFound, tooLarge, badData }

/// A network problem, with a message that can be shown to the reader.
class NetworkException implements Exception {
  const NetworkException(this.kind, [this.statusCode]);

  final NetworkErrorKind kind;
  final int? statusCode;

  String get message => switch (kind) {
    NetworkErrorKind.offline =>
      'You seem to be offline. Check your internet connection and try again.',
    NetworkErrorKind.timeout =>
      'The service took too long to answer. Please try again.',
    NetworkErrorKind.server =>
      'The book service is having trouble right now. Please try again later.',
    NetworkErrorKind.notFound => 'That could not be found online.',
    NetworkErrorKind.tooLarge => 'That file is too large to download.',
    NetworkErrorKind.badData =>
      'The service sent something unexpected. Please try again.',
  };

  @override
  String toString() => 'NetworkException($kind, $statusCode)';
}

/// The single HTTP client used by the app. Tests override it with a
/// `MockClient` from package:http/testing.dart.
final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// Small helpers for JSON requests and file downloads with friendly errors.
abstract final class Network {
  static const String userAgent =
      'BookNook/${AppInfo.version} (Android; personal book tracker)';

  static const Map<String, String> jsonHeaders = {
    'User-Agent': userAgent,
    'Accept': 'application/json',
  };

  /// [getJson], tried once more after a timeout, a dropped connection or a
  /// server error.
  static Future<Object?> getJsonWithRetry(
    http.Client client,
    Uri uri, {
    Duration timeout = const Duration(seconds: 20),
    int attempts = 2,
    Duration retryDelay = const Duration(seconds: 2),
  }) async {
    for (var attempt = 1; ; attempt++) {
      try {
        return await getJson(client, uri, timeout: timeout);
      } on NetworkException catch (error) {
        final retryable = switch (error.kind) {
          NetworkErrorKind.timeout ||
          NetworkErrorKind.server ||
          NetworkErrorKind.offline => true,
          _ => false,
        };
        if (!retryable || attempt >= attempts) {
          rethrow;
        }
        await Future<void>.delayed(retryDelay);
      }
    }
  }

  /// GETs JSON. Returns null for 404 (not found).
  static Future<Object?> getJson(
    http.Client client,
    Uri uri, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final http.Response response;
    try {
      response = await client.get(uri, headers: jsonHeaders).timeout(timeout);
    } on TimeoutException {
      throw const NetworkException(NetworkErrorKind.timeout);
    } on SocketException {
      throw const NetworkException(NetworkErrorKind.offline);
    } on HandshakeException {
      throw const NetworkException(NetworkErrorKind.offline);
    } on http.ClientException {
      throw const NetworkException(NetworkErrorKind.offline);
    }
    if (response.statusCode == 404) {
      return null;
    }
    if (response.statusCode != 200) {
      throw NetworkException(NetworkErrorKind.server, response.statusCode);
    }
    try {
      return jsonDecode(utf8.decode(response.bodyBytes, allowMalformed: true));
    } on FormatException {
      throw const NetworkException(NetworkErrorKind.badData);
    }
  }

  /// Downloads a file into memory, reporting progress from 0 to 1 (or null
  /// when the size is unknown) and refusing anything above [maxBytes].
  static Future<Uint8List> download(
    http.Client client,
    Uri uri, {
    int maxBytes = 25 * 1024 * 1024,
    Duration timeout = const Duration(seconds: 60),
    void Function(double? progress)? onProgress,
  }) async {
    final request = http.Request('GET', uri)..headers['User-Agent'] = userAgent;
    final http.StreamedResponse response;
    try {
      response = await client
          .send(request)
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const NetworkException(NetworkErrorKind.timeout);
    } on SocketException {
      throw const NetworkException(NetworkErrorKind.offline);
    } on HandshakeException {
      throw const NetworkException(NetworkErrorKind.offline);
    } on http.ClientException {
      throw const NetworkException(NetworkErrorKind.offline);
    }
    if (response.statusCode == 404) {
      throw const NetworkException(NetworkErrorKind.notFound, 404);
    }
    if (response.statusCode != 200) {
      throw NetworkException(NetworkErrorKind.server, response.statusCode);
    }
    final total = response.contentLength;
    if (total != null && total > maxBytes) {
      throw const NetworkException(NetworkErrorKind.tooLarge);
    }

    final builder = BytesBuilder(copy: false);
    var received = 0;
    try {
      await for (final chunk in response.stream.timeout(timeout)) {
        received += chunk.length;
        if (received > maxBytes) {
          throw const NetworkException(NetworkErrorKind.tooLarge);
        }
        builder.add(chunk);
        onProgress?.call(
          total == null || total <= 0
              ? null
              : (received / total).clamp(0.0, 1.0),
        );
      }
    } on TimeoutException {
      throw const NetworkException(NetworkErrorKind.timeout);
    } on SocketException {
      throw const NetworkException(NetworkErrorKind.offline);
    } on http.ClientException {
      throw const NetworkException(NetworkErrorKind.offline);
    }
    return builder.takeBytes();
  }

  /// A user-facing message for any error thrown by online features.
  static String describe(Object error) => error is NetworkException
      ? error.message
      : 'Something went wrong. Please try again.';
}
