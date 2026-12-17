import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/services/cover_downloader.dart';
import '../../core/services/network.dart';
import '../../shared/models/book.dart';
import '../library/data/book_repository.dart';
import '../library/library_providers.dart';
import 'data/catalog_cache.dart';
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

/// Catalog pages saved on the phone. Overridden in widget tests.
final catalogCacheProvider = Provider<CatalogCache>(
  (ref) => SqliteCatalogCache(ref.watch(appDatabaseProvider)),
);

/// A page (1-10) of the most popular free classics.
///
/// A copy saved on the phone shows at once (also offline). When that copy
/// is more than a day old, a fresh one is fetched quietly and replaces it;
/// if that fails, the saved copy simply stays. Without a saved copy the
/// page comes from the internet and is then saved. Pages also stay in
/// memory for the session, so going back is instant.
///
/// Never throws: when nothing can be shown, the result is an [EbookCatalog]
/// with an error.
final popularEbooksPageProvider = FutureProvider.family<EbookCatalog, int>((
  ref,
  page,
) async {
  final api = ref.watch(gutendexApiProvider);
  final cache = ref.watch(catalogCacheProvider);
  final key = CatalogCache.popularKey(page);

  final saved = await _readSaved(cache, key);
  final savedAt = saved?.savedAt;
  if (saved != null && savedAt != null) {
    if (!CatalogCache.isFresh(savedAt, DateTime.now())) {
      unawaited(_refreshSaved(ref, () => api.popularPage(page), cache, key));
    }
    return saved;
  }

  try {
    final fresh = await api.popularPage(page);
    await _save(cache, key, fresh);
    return fresh;
  } on Object catch (error) {
    return EbookCatalog(page: page, error: error);
  }
});

Future<EbookCatalog?> _readSaved(CatalogCache cache, String key) async {
  try {
    return await cache.read(key);
  } on Object {
    return null;
  }
}

Future<void> _save(CatalogCache cache, String key, EbookCatalog page) async {
  try {
    await cache.write(key, page, DateTime.now());
  } on Object {
    // Saving is a convenience; the page is shown either way.
  }
}

/// Fetches a fresh copy of a saved page in the background, then shows it.
Future<void> _refreshSaved(
  Ref ref,
  Future<EbookCatalog> Function() fetch,
  CatalogCache cache,
  String key,
) async {
  try {
    final fresh = await fetch();
    if (fresh.failed || fresh.books.isEmpty) {
      return;
    }
    await cache.write(key, fresh, DateTime.now());
  } on Object {
    return; // Keep showing the saved copy.
  }
  if (ref.mounted) {
    ref.invalidateSelf();
  }
}

/// A page of catalog search results.
final ebookSearchPageProvider =
    FutureProvider.family<EbookCatalog, ({String query, int page})>((
      ref,
      request,
    ) async {
      try {
        return await ref
            .watch(gutendexApiProvider)
            .searchPage(request.query, request.page);
      } on Object catch (error) {
        return EbookCatalog(page: request.page, error: error);
      }
    });

/// Downloaded ebooks of active books, most recently read first.
final downloadedEbooksProvider = FutureProvider<List<DownloadedEbook>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(ebookRepositoryProvider).downloaded();
});

/// Gutenberg ids already downloaded, to mark them in the catalog.
final downloadedEbookIdsProvider = FutureProvider<Set<String>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref
      .watch(ebookRepositoryProvider)
      .downloadedSourceIds(FreeEbook.source);
});

/// The ebook link (and file, if downloaded) of a library book.
final ebookForBookProvider = FutureProvider.family<EbookRecord?, int>((
  ref,
  bookId,
) {
  ref.watch(dataRevisionProvider);
  return ref.watch(ebookRepositoryProvider).forBook(bookId);
});

/// The library book linked to a catalog book (by Gutenberg id), if the
/// reader has rated, commented on or downloaded it.
final catalogBookProvider = FutureProvider.family<DownloadedEbook?, String>((
  ref,
  sourceId,
) async {
  ref.watch(dataRevisionProvider);
  final record = await ref
      .watch(ebookRepositoryProvider)
      .bySource(FreeEbook.source, sourceId);
  if (record == null) {
    return null;
  }
  final book = await ref.watch(bookRepositoryProvider).getById(record.bookId);
  return book == null ? null : DownloadedEbook(book: book, ebook: record);
});

class EbookException implements Exception {
  const EbookException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Downloads, links, rates and removes free ebooks.
class EbookActions extends Notifier<void> {
  /// Files bigger than this are refused (the longest classics are ~6 MB).
  static const int maxDownloadBytes = 20 * 1024 * 1024;

  @override
  void build() {}

  void _changed() => ref.read(dataRevisionProvider.notifier).bump();

  /// The library book for [ebook], adding it (as Want to Read, without
  /// downloading the text) if it isn't in the library yet.
  Future<DownloadedEbook> ensureInLibrary(FreeEbook ebook) async {
    final existing = await _linked(ebook.sourceId);
    if (existing != null) {
      return existing;
    }
    final coverPath = await ref
        .read(coverDownloaderProvider)
        .download(ebook.coverUrl);
    try {
      final now = DateTime.now();
      final result = await ref.read(appDatabaseProvider).transaction((
        txn,
      ) async {
        final book = await BookRepository(
          txn,
        ).insert(ebook.toBook(totalPages: 0, coverPath: coverPath, now: now));
        final record = await EbookRepository(txn).insert(
          EbookRecord(
            bookId: book.id!,
            source: FreeEbook.source,
            sourceId: ebook.sourceId,
            filePath: '',
            downloadedAt: now,
          ),
        );
        return DownloadedEbook(book: book, ebook: record);
      });
      _changed();
      return result;
    } on Object {
      await ref.read(coverStorageProvider).delete(coverPath);
      rethrow;
    }
  }

  /// Rates a catalog book (adding it to the library if needed).
  Future<void> rate(FreeEbook ebook, int? rating) async {
    final item = await ensureInLibrary(ebook);
    await ref.read(bookActionsProvider.notifier).setRating(item.book, rating);
  }

  /// Saves the reader's comment on a catalog book as the book's review
  /// (adding it to the library if needed).
  Future<void> saveComment(FreeEbook ebook, String comment) async {
    final item = await ensureInLibrary(ebook);
    final book = await ref.read(bookRepositoryProvider).getById(item.book.id!);
    if (book == null) {
      return;
    }
    final text = comment.trim();
    await ref
        .read(bookActionsProvider.notifier)
        .save(book.copyWith(review: text.isEmpty ? null : text));
  }

  /// Makes sure [ebook]'s text is on the device and returns it, ready to
  /// read. Reuses the library book when it is already linked.
  Future<DownloadedEbook> download(
    FreeEbook ebook, {
    void Function(double? progress)? onProgress,
  }) async {
    final files = ref.read(ebookFilesProvider);
    final linked = await _linked(ebook.sourceId);
    if (linked != null &&
        linked.ebook.isDownloaded &&
        await files.exists(linked.ebook.filePath)) {
      return linked;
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
    final now = DateTime.now();

    try {
      if (linked != null) {
        await _attachFile(linked, filePath, bytes.length, pages.length, now);
      } else {
        final coverPath = await ref
            .read(coverDownloaderProvider)
            .download(ebook.coverUrl);
        await ref.read(appDatabaseProvider).transaction((txn) async {
          final book = await BookRepository(txn).insert(
            ebook.toBook(
              totalPages: pages.length,
              coverPath: coverPath,
              now: now,
            ),
          );
          await EbookRepository(txn).insert(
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
        });
      }
    } on Object {
      await files.delete(filePath);
      rethrow;
    }
    _changed();
    final result = await _linked(ebook.sourceId);
    if (result == null) {
      throw const EbookException('The download could not be saved.');
    }
    return result;
  }

  /// Downloads the text for a linked library book (from its book page).
  Future<DownloadedEbook> downloadForRecord(
    EbookRecord record, {
    void Function(double? progress)? onProgress,
  }) async {
    final id = int.tryParse(record.sourceId);
    if (id == null) {
      throw const EbookException(
        'This ebook is no longer available from Project Gutenberg.',
      );
    }
    FreeEbook? ebook;
    try {
      ebook = await ref
          .read(gutendexApiProvider)
          .book(id, timeout: const Duration(seconds: 15));
    } on NetworkException catch (error) {
      if (error.kind == NetworkErrorKind.offline) {
        rethrow;
      }
      // The catalog is slow or down: download straight from Project
      // Gutenberg instead. The book is already linked, so only the text
      // address is needed.
      final book = await ref
          .read(bookRepositoryProvider)
          .getById(record.bookId);
      ebook = FreeEbook(
        id: id,
        title: book?.title ?? 'Project Gutenberg #$id',
        textUrl: FreeEbook.gutenbergTextUrl(id),
      );
    }
    if (ebook == null) {
      throw const EbookException(
        'This ebook is no longer available from Project Gutenberg.',
      );
    }
    return download(ebook, onProgress: onProgress);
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

  /// Deletes the downloaded file but keeps the book, its link and history.
  Future<void> removeDownload(EbookRecord record) async {
    final id = record.id;
    if (id != null) {
      await ref.read(ebookRepositoryProvider).clearFile(id);
    }
    await ref.read(ebookFilesProvider).delete(record.filePath);
    _changed();
  }

  Future<DownloadedEbook?> _linked(String sourceId) async {
    final record = await ref
        .read(ebookRepositoryProvider)
        .bySource(FreeEbook.source, sourceId);
    if (record == null) {
      return null;
    }
    final book = await ref.read(bookRepositoryProvider).getById(record.bookId);
    if (book == null) {
      await ref.read(ebookRepositoryProvider).delete(record.id!);
      return null;
    }
    return DownloadedEbook(book: book, ebook: record);
  }

  Future<void> _attachFile(
    DownloadedEbook linked,
    String filePath,
    int sizeBytes,
    int totalPages,
    DateTime now,
  ) async {
    await ref
        .read(ebookRepositoryProvider)
        .updateFile(
          linked.ebook.id!,
          filePath: filePath,
          sizeBytes: sizeBytes,
          totalPages: totalPages,
          downloadedAt: now,
        );
    final Book book = linked.book;
    if (book.totalPages != totalPages) {
      await ref
          .read(bookRepositoryProvider)
          .update(
            book.copyWith(
              totalPages: totalPages,
              currentPage: book.currentPage > totalPages
                  ? totalPages
                  : book.currentPage,
            ),
          );
    }
  }
}

final ebookActionsProvider = NotifierProvider<EbookActions, void>(
  EbookActions.new,
);
