import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// Stores downloaded ebook files in the app's private documents folder.
class EbookFiles {
  EbookFiles(this.documentsPath);

  static const String folderName = 'ebooks';

  final String documentsPath;

  String get _folder => p.join(documentsPath, folderName);

  /// Saves [bytes] as [fileName] and returns the path relative to the
  /// documents folder.
  Future<String> save(String fileName, Uint8List bytes) async {
    await Directory(_folder).create(recursive: true);
    final relative = p.join(folderName, p.basename(fileName));
    await File(
      p.join(documentsPath, relative),
    ).writeAsBytes(bytes, flush: true);
    return relative;
  }

  Future<String> readText(String relativePath) async {
    final file = File(p.join(documentsPath, relativePath));
    final bytes = await file.readAsBytes();
    return utf8.decode(bytes, allowMalformed: true);
  }

  Future<bool> exists(String relativePath) =>
      File(p.join(documentsPath, relativePath)).exists();

  /// Deletes a stored ebook file. Only files in the ebooks folder are ever
  /// touched; a missing file is not an error.
  Future<void> delete(String? relativePath) async {
    if (relativePath == null || relativePath.isEmpty) {
      return;
    }
    final path = p.normalize(p.join(documentsPath, relativePath));
    if (!p.isWithin(_folder, path)) {
      return;
    }
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } on FileSystemException {
      // A leftover file only wastes space; the library is unaffected.
    }
  }
}
