import 'package:sqflite/sqflite.dart';

import '../../../core/utils/app_dates.dart';
import '../../../shared/models/book.dart';
import '../domain/ebook_record.dart';

/// Links library books to their free-ebook source (Project Gutenberg), with
/// the downloaded file, if any, and where the reader left off.
class EbookRepository {
  EbookRepository(this._db);

  static const String table = 'ebooks';

  final DatabaseExecutor _db;

  Future<EbookRecord> insert(EbookRecord record) async {
    final values = record.toMap()..remove('id');
    final id = await _db.insert(table, values);
    return record.copyWith(id: id);
  }

  Future<EbookRecord?> forBook(int bookId) async {
    final rows = await _db.query(
      table,
      where: 'book_id = ?',
      whereArgs: [bookId],
      limit: 1,
    );
    return rows.isEmpty ? null : EbookRecord.fromMap(rows.first);
  }

  Future<EbookRecord?> bySource(String source, String sourceId) async {
    final rows = await _db.query(
      table,
      where: 'source = ? AND source_id = ?',
      whereArgs: [source, sourceId],
      limit: 1,
    );
    return rows.isEmpty ? null : EbookRecord.fromMap(rows.first);
  }

  /// Source ids of every downloaded ebook, to mark them in the catalog.
  /// Linked-but-not-downloaded books are not included.
  Future<Set<String>> downloadedSourceIds(String source) async {
    final rows = await _db.query(
      table,
      columns: ['source_id'],
      where: "source = ? AND file_path != ''",
      whereArgs: [source],
    );
    return {
      for (final row in rows)
        if (row['source_id'] case final String id) id,
    };
  }

  /// Downloaded ebooks of active (not archived) books, most recently read
  /// first.
  Future<List<DownloadedEbook>> downloaded() async {
    final rows = await _db.rawQuery('''
      SELECT e.id AS e_id, e.book_id AS e_book_id, e.source AS e_source,
        e.source_id AS e_source_id, e.file_path AS e_file_path,
        e.size_bytes AS e_size_bytes, e.position AS e_position,
        e.total_pages AS e_total_pages, e.downloaded_at AS e_downloaded_at,
        e.last_opened_at AS e_last_opened_at, b.*
      FROM ebooks e
      JOIN books b ON b.id = e.book_id
      WHERE b.is_archived = 0 AND e.file_path != ''
      ORDER BY COALESCE(e.last_opened_at, e.downloaded_at) DESC, e.id DESC
    ''');
    return [
      for (final row in rows)
        DownloadedEbook(
          book: Book.fromMap(row),
          ebook: EbookRecord.fromMap({
            for (final entry in row.entries)
              if (entry.key.startsWith('e_'))
                entry.key.substring(2): entry.value,
          }),
        ),
    ];
  }

  Future<void> updatePosition(int id, int position, DateTime openedAt) async {
    await _db.update(
      table,
      {
        'position': position < 0 ? 0 : position,
        'last_opened_at': AppDates.toDbTimestamp(openedAt),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Records a finished download for an existing link.
  Future<void> updateFile(
    int id, {
    required String filePath,
    required int sizeBytes,
    required int totalPages,
    required DateTime downloadedAt,
  }) async {
    await _db.update(
      table,
      {
        'file_path': filePath,
        'size_bytes': sizeBytes,
        'total_pages': totalPages,
        'position': 0,
        'downloaded_at': AppDates.toDbTimestamp(downloadedAt),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Forgets the downloaded file but keeps the book linked to its source.
  Future<void> clearFile(int id) async {
    await _db.update(
      table,
      {'file_path': '', 'size_bytes': 0, 'position': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> delete(int id) async {
    await _db.delete(table, where: 'id = ?', whereArgs: [id]);
  }
}
