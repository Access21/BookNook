import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../database/database_providers.dart';
import 'cover_storage.dart';
import 'network.dart';

/// Downloads cover images from book services and stores them locally, so
/// covers keep working offline.
class CoverDownloader {
  CoverDownloader(this._client, this._storage);

  static const int maxBytes = 5 * 1024 * 1024;

  final http.Client _client;
  final CoverStorage _storage;

  /// Returns the stored cover's relative path, or null when there is no
  /// usable image. Never throws: a missing cover should not block adding a
  /// book.
  Future<String?> download(String? url) async {
    if (url == null || url.isEmpty) {
      return null;
    }
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    try {
      final bytes = await Network.download(
        _client,
        uri.replace(scheme: 'https'),
        maxBytes: maxBytes,
        timeout: const Duration(seconds: 20),
      );
      final extension = imageExtension(bytes);
      if (extension == null) {
        return null;
      }
      return await _storage.saveBytes(bytes, extension: extension);
    } on Object {
      return null;
    }
  }

  /// '.jpg', '.png', '.gif' or '.webp' from the file signature, or null when
  /// the bytes are not an image (or are a tiny placeholder).
  static String? imageExtension(Uint8List bytes) {
    if (bytes.length < 200) {
      return null;
    }
    if (bytes[0] == 0xFF && bytes[1] == 0xD8) {
      return '.jpg';
    }
    if (bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E) {
      return '.png';
    }
    if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) {
      return '.gif';
    }
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45) {
      return '.webp';
    }
    return null;
  }
}

final coverDownloaderProvider = Provider<CoverDownloader>(
  (ref) => CoverDownloader(
    ref.watch(httpClientProvider),
    ref.watch(coverStorageProvider),
  ),
);
