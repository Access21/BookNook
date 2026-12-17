import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/services/cover_downloader.dart';
import '../../core/services/network.dart';
import '../library/data/book_repository.dart';
import '../library/library_providers.dart';
import 'data/ebook_files.dart';
import 'data/ebook_repository.dart';
import 'data/gutendex_api.dart';
import 'domain/ebook_record.dart';
import 'domain/ebook_text.dart';
import 'domain/free_ebook.dart';

final ebookRepositoryProvider = Provider<EbookRepository>(
  (ref) => EbookRepository(ref.watch(appDatabaseProvider)),
);

final ebookFilesProvider = Provider<EbookFiles>(
  (ref) => EbookFiles(ref.watch(coverStorageProvider).documentsPath),
);

final gutendexApiProvider = Provider<GutendexApi>(
  (ref) => GutendexApi(ref.watch(httpClientProvider)),
);

/// Popular free classics for Home and the catalog. Loaded once per app
/// session; never throws, so an offline phone just shows a message.
final popularEbooksProvider = FutureProvider<EbookCatalog>((ref) async {
  try {
    return EbookCatalog(books: await ref.watch(gutendexApiProvider).popular());
  } on Object catch (error) {
    return EbookCatalog(error: error);
  }
});

/// Downloaded ebooks of active books, most recently read first.
final downloadedEbooksProvider = FutureProvider<List<DownloadedEbook>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(ebookRepositoryProvider).downloaded();
});

/// Gutenberg ids already downloaded, to show "Read" instead of "Download".
final downloadedEbookIdsProvider = FutureProvider<Set<String>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref
      .watch(ebookRepositoryProvider)
      .downloadedSourceIds(FreeEbook.source);
});

/// The downloaded ebook of a library book, if any.
final ebookForBookProvider = FutureProvider.family<EbookRecord?, int>((
  ref,
  bookId,
) {
  ref.watch(dataRevisionProvider);
  return ref.watch(ebookRepositoryProvider).forBook(bookId);
});

class EbookException implements Exception {
  const EbookException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Downloads, reads and removes free ebooks.
class EbookActions extends Notifier<void> {
  /// Files bigger than this are refused (the longest classics are ~6 MB).
  static const int maxDownloadBytes = 20 * 1024 * 1024;

  @override
  void build() {}

  void _changed() => ref.read(dataRevisionProvider.notifier).bump();

  /// Downloads [ebook] and adds it to the library as an eBook, or returns
  /// the existing copy if it was downloaded before.
  Future<DownloadedEbook> download(
    FreeEbook ebook, {
    void Function(double? progress)? onProgress,
  }) async {
    final ebooks = ref.read(ebookRepositoryProvider);
    final files = ref.read(ebookFilesProvider);
    final books = ref.read(bookRepositoryProvider);

    final existing = await ebooks.bySource(FreeEbook.source, ebook.sourceId);
    if (existing != null) {
      final book = await books.getById(existing.bookId);
      if (book != null && await files.exists(existing.filePath)) {
        return DownloadedEbook(book: book, ebook: existing);
      }
      // A broken earlier download: clean it up and fetch again.
      await ebooks.delete(existing.id!);
    }

    final url = ebook.textUrl;
    if (url == null) {
      throw const EbookException(
        'This book has no plain-text edition to download.',
      );
    }
    final bytes = await Network.download(
      ref.read(httpClientProvider),
      Uri.parse(url),
      maxBytes: maxDownloadBytes,
      timeout: const Duration(seconds: 60),
      onProgress: onProgress,
    );
    final raw = utf8.decode(bytes, allowMalformed: true);
    final pages = await compute(EbookText.pagesFromRaw, raw);
    if (pages.isEmpty) {
      throw const EbookException('This download had no readable text.');
    }

    final filePath = await files.save('pg${ebook.id}.txt', bytes);
    final coverPath = await ref
        .read(coverDownloaderProvider)
        .download(ebook.coverUrl);
    try {
      final now = DateTime.now();
      final result = await ref.read(appDatabaseProvider).transaction((
        txn,
      ) async {
        final book = await BookRepository(txn).insert(
          ebook.toBook(
            totalPages: pages.length,
            coverPath: coverPath,
            now: now,
          ),
        );
        final record = await EbookRepository(txn).insert(
          EbookRecord(
            bookId: book.id!,
            source: FreeEbook.source,
            sourceId: ebook.sourceId,
            filePath: filePath,
            sizeBytes: bytes.length,
            totalPages: pages.length,
            downloadedAt: now,
          ),
        );
        return DownloadedEbook(book: book, ebook: record);
      });
      _changed();
      return result;
    } on Object {
      await files.delete(filePath);
      await ref.read(coverStorageProvider).delete(coverPath);
      rethrow;
    }
  }

  /// Loads the reader pages of a downloaded ebook.
  Future<List<String>> loadPages(EbookRecord record) async {
    final raw = await ref.read(ebookFilesProvider).readText(record.filePath);
    return compute(EbookText.pagesFromRaw, raw);
  }

  /// Remembers the reader's page and updates the book's reading progress
  /// (which also marks an unread book as "Currently Reading").
  Future<void> savePosition(DownloadedEbook item, int pageIndex) async {
    final id = item.ebook.id;
    if (id == null) {
      return;
    }
    await ref
        .read(ebookRepositoryProvider)
        .updatePosition(id, pageIndex, DateTime.now());
    final book = await ref.read(bookRepositoryProvider).getById(item.book.id!);
    if (book == null) {
      return;
    }
    await ref
        .read(bookActionsProvider.notifier)
        .updateProgress(book, currentPage: pageIndex + 1);
  }

  /// Deletes the downloaded file but keeps the book and its history.
  Future<void> removeDownload(EbookRecord record) async {
    final id = record.id;
    if (id != null) {
      await ref.read(ebookRepositoryProvider).delete(id);
    }
    await ref.read(ebookFilesProvider).delete(record.filePath);
    _changed();
  }
}

final ebookActionsProvider = NotifierProvider<EbookActions, void>(
  EbookActions.new,
);
