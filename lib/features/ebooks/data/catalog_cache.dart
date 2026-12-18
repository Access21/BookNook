import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../../core/utils/app_dates.dart';
import '../domain/free_ebook.dart';

/// Catalog pages saved on the phone, so the free classics show at once,
/// even offline or while the catalog service is slow. These are copies of
/// public catalog data, not the reader's own data.
abstract interface class CatalogCache {
  /// Saved pages younger than this are used without asking the internet.
  static const Duration freshFor = Duration(hours: 24);

  /// Cache key of a page of the most popular free classics (from Open
  /// Library; pages saved from the old Gutendex source are not reused).
  static String popularKey(int page) => 'popular-ol:en:$page';

  /// Cache key of a page of books trending on Open Library.
  static String trendingKey(int page) => 'trending:monthly:$page';

  /// Any saved text for [key] (such as a trending page) and when it was
  /// saved, or null.
  Future<(String, DateTime)?> readText(String key);

  Future<void> writeText(String key, String body, DateTime savedAt);

  /// The saved page for [key], or null.
  Future<EbookCatalog?> read(String key);

  Future<void> write(String key, EbookCatalog catalog, DateTime savedAt);

  /// Whether a page saved at [savedAt] is still fresh at [now].
  static bool isFresh(DateTime savedAt, DateTime now) =>
      now.difference(savedAt) < freshFor && !savedAt.isAfter(now);
}

class SqliteCatalogCache implements CatalogCache {
  SqliteCatalogCache(this._db);

  static const String table = 'catalog_cache';

  final DatabaseExecutor _db;

  @override
  Future<(String, DateTime)?> readText(String key) async {
    final rows = await _db.query(
      table,
      columns: ['body', 'saved_at'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    final body = rows.first['body'];
    final rawSavedAt = rows.first['saved_at'];
    if (body is! String || rawSavedAt is! String) {
      return null;
    }
    return (
      body,
      AppDates.fromDbTimestamp(
        rawSavedAt,
        DateTime.fromMillisecondsSinceEpoch(0),
      ),
    );
  }

  @override
  Future<void> writeText(String key, String body, DateTime savedAt) async {
    await _db.insert(table, {
      'key': key,
      'body': body,
      'saved_at': AppDates.toDbTimestamp(savedAt),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<EbookCatalog?> read(String key) async {
    final rows = await _db.query(
      table,
      columns: ['body', 'saved_at'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    final rawSavedAt = rows.first['saved_at'];
    final body = rows.first['body'];
    if (rawSavedAt is! String || body is! String) {
      return null;
    }
    // An unreadable date counts as very old, so the page is refreshed.
    final savedAt = AppDates.fromDbTimestamp(
      rawSavedAt,
      DateTime.fromMillisecondsSinceEpoch(0),
    );
    try {
      return EbookCatalog.fromJson(jsonDecode(body), savedAt: savedAt);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(String key, EbookCatalog catalog, DateTime savedAt) async {
    if (catalog.failed || catalog.books.isEmpty) {
      return;
    }
    await _db.insert(table, {
      'key': key,
      'body': jsonEncode(catalog.toJson()),
      'saved_at': AppDates.toDbTimestamp(savedAt),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

/// Keeps pages in memory only. Used by widget tests.
class InMemoryCatalogCache implements CatalogCache {
  final Map<String, (String, DateTime)> _pages = {};
  final Map<String, (String, DateTime)> _texts = {};

  @override
  Future<(String, DateTime)?> readText(String key) async => _texts[key];

  @override
  Future<void> writeText(String key, String body, DateTime savedAt) async {
    _texts[key] = (body, savedAt);
  }

  @override
  Future<EbookCatalog?> read(String key) async {
    final saved = _pages[key];
    if (saved == null) {
      return null;
    }
    return EbookCatalog.fromJson(jsonDecode(saved.$1), savedAt: saved.$2);
  }

  @override
  Future<void> write(String key, EbookCatalog catalog, DateTime savedAt) async {
    if (catalog.failed || catalog.books.isEmpty) {
      return;
    }
    _pages[key] = (jsonEncode(catalog.toJson()), savedAt);
  }
}
