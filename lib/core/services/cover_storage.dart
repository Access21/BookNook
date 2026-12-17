import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../utils/id_generator.dart';

/// Stores cover images inside the app's private documents folder.
///
/// Books keep a path relative to the documents folder (for example
/// `covers/3f2a....jpg`) so covers still resolve after app updates and after
/// a future backup is restored on another device.
class CoverStorage {
  CoverStorage(this.documentsPath);

  static const String folderName = 'covers';

  final String documentsPath;

  String get _coversPath => p.join(documentsPath, folderName);

  /// The file for a stored relative path, or null when there is none.
  File? resolve(String? relativePath) {
    if (relativePath == null || relativePath.isEmpty) {
      return null;
    }
    return File(p.join(documentsPath, relativePath));
  }

  /// Copies an image (for example one picked from the gallery) into the
  /// covers folder and returns its relative path.
  Future<String> importImage(String sourcePath) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException(
        'The selected image could not be found',
        sourcePath,
      );
    }
    await Directory(_coversPath).create(recursive: true);
    var extension = p.extension(sourcePath).toLowerCase();
    if (extension.isEmpty || extension.length > 5) {
      extension = '.jpg';
    }
    final relativePath = p.join(folderName, '${generateUuid()}$extension');
    await source.copy(p.join(documentsPath, relativePath));
    return relativePath;
  }

  /// Saves downloaded image bytes into the covers folder and returns the
  /// relative path.
  Future<String> saveBytes(Uint8List bytes, {String extension = '.jpg'}) async {
    await Directory(_coversPath).create(recursive: true);
    final relativePath = p.join(folderName, '${generateUuid()}$extension');
    await File(
      p.join(documentsPath, relativePath),
    ).writeAsBytes(bytes, flush: true);
    return relativePath;
  }

  /// Deletes a stored cover. Only files inside the covers folder are ever
  /// touched, and a missing file is not an error.
  Future<void> delete(String? relativePath) async {
    final file = resolve(relativePath);
    if (file == null) {
      return;
    }
    final normalized = p.normalize(file.path);
    if (!p.isWithin(_coversPath, normalized)) {
      return;
    }
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on FileSystemException {
      // A cover that cannot be removed only wastes a little space; the book
      // data itself is unaffected.
    }
  }
}
