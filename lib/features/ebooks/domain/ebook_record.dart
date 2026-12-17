import '../../../core/utils/app_dates.dart';
import '../../../shared/models/book.dart';

/// A downloaded ebook file that belongs to a library book.
class EbookRecord {
  const EbookRecord({
    this.id,
    required this.bookId,
    required this.source,
    required this.sourceId,
    required this.filePath,
    this.sizeBytes = 0,
    this.position = 0,
    this.totalPages = 0,
    required this.downloadedAt,
    this.lastOpenedAt,
  });

  factory EbookRecord.fromMap(Map<String, Object?> map) {
    final now = DateTime.now();
    final opened = map['last_opened_at'];
    return EbookRecord(
      id: map['id'] as int?,
      bookId: map['book_id'] as int,
      source: map['source'] as String,
      sourceId: map['source_id'] as String,
      filePath: map['file_path'] as String,
      sizeBytes: (map['size_bytes'] as int?) ?? 0,
      position: (map['position'] as int?) ?? 0,
      totalPages: (map['total_pages'] as int?) ?? 0,
      downloadedAt: AppDates.fromDbTimestamp(map['downloaded_at'], now),
      lastOpenedAt: opened == null
          ? null
          : AppDates.fromDbTimestamp(opened, now),
    );
  }

  final int? id;
  final int bookId;
  final String source;
  final String sourceId;

  /// Relative to the app documents folder, e.g. `ebooks/pg1342.txt`.
  /// Empty until the text is downloaded.
  final String filePath;
  final int sizeBytes;

  /// The page the reader last had open (0-based).
  final int position;
  final int totalPages;
  final DateTime downloadedAt;
  final DateTime? lastOpenedAt;

  /// False for a Gutenberg book that is linked to the library (rated or
  /// commented on) but whose text hasn't been downloaded yet.
  bool get isDownloaded => filePath.isNotEmpty;

  double get progress =>
      totalPages <= 1 ? 0 : (position / (totalPages - 1)).clamp(0.0, 1.0);

  Map<String, Object?> toMap() => {
    'id': id,
    'book_id': bookId,
    'source': source,
    'source_id': sourceId,
    'file_path': filePath,
    'size_bytes': sizeBytes,
    'position': position,
    'total_pages': totalPages,
    'downloaded_at': AppDates.toDbTimestamp(downloadedAt),
    'last_opened_at': lastOpenedAt == null
        ? null
        : AppDates.toDbTimestamp(lastOpenedAt!),
  };

  EbookRecord copyWith({int? id, int? position, DateTime? lastOpenedAt}) =>
      EbookRecord(
        id: id ?? this.id,
        bookId: bookId,
        source: source,
        sourceId: sourceId,
        filePath: filePath,
        sizeBytes: sizeBytes,
        position: position ?? this.position,
        totalPages: totalPages,
        downloadedAt: downloadedAt,
        lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      );
}

/// A library book together with its downloaded ebook.
class DownloadedEbook {
  const DownloadedEbook({required this.book, required this.ebook});

  final Book book;
  final EbookRecord ebook;
}
