import 'package:sqflite/sqflite.dart';

/// Versioned schema migrations.
///
/// Rules (see AGENTS.md):
/// - Never edit a migration that has shipped. Add a new version instead.
/// - Migrations must keep every existing row. No DROP TABLE on user data.
/// - Bump [DatabaseMigrations.latestVersion] when adding a step.
abstract final class DatabaseMigrations {
  static const int latestVersion = 3;

  static final Map<int, Future<void> Function(DatabaseExecutor db)> _steps = {
    1: _v1InitialSchema,
    2: _v2Ebooks,
    3: _v3CatalogCache,
  };

  /// Builds a fresh database by running every migration in order.
  static Future<void> create(DatabaseExecutor db) =>
      upgrade(db, from: 0, to: latestVersion);

  static Future<void> upgrade(
    DatabaseExecutor db, {
    required int from,
    required int to,
  }) async {
    for (var version = from + 1; version <= to; version++) {
      final step = _steps[version];
      if (step == null) {
        throw StateError('Missing database migration for version $version');
      }
      await step(db);
    }
  }

  static Future<void> _v1InitialSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE books (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT NOT NULL UNIQUE,
        title TEXT NOT NULL CHECK (length(trim(title)) > 0),
        author TEXT NOT NULL DEFAULT '',
        isbn10 TEXT,
        isbn13 TEXT,
        publisher TEXT,
        published_date TEXT,
        genre TEXT,
        description TEXT,
        language TEXT,
        cover_path TEXT,
        format TEXT NOT NULL DEFAULT 'physical',
        total_pages INTEGER NOT NULL DEFAULT 0 CHECK (total_pages >= 0),
        current_page INTEGER NOT NULL DEFAULT 0 CHECK (current_page >= 0),
        total_minutes INTEGER NOT NULL DEFAULT 0 CHECK (total_minutes >= 0),
        listened_minutes INTEGER NOT NULL DEFAULT 0 CHECK (listened_minutes >= 0),
        status TEXT NOT NULL DEFAULT 'want_to_read',
        date_added TEXT NOT NULL,
        date_started TEXT,
        date_finished TEXT,
        rating INTEGER CHECK (rating IS NULL OR (rating BETWEEN 1 AND 5)),
        review TEXT,
        notes TEXT,
        is_favorite INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_books_archived_status ON books (is_archived, status)',
    );
    await db.execute(
      'CREATE INDEX idx_books_title ON books (title COLLATE NOCASE)',
    );
    await db.execute(
      'CREATE INDEX idx_books_author ON books (author COLLATE NOCASE)',
    );
    await db.execute('CREATE INDEX idx_books_isbn13 ON books (isbn13)');
    await db.execute('CREATE INDEX idx_books_isbn10 ON books (isbn10)');
    await db.execute(
      'CREATE INDEX idx_books_date_finished ON books (date_finished)',
    );

    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY NOT NULL,
        value TEXT
      )
    ''');
  }

  /// v1.1.0: downloaded free ebooks. Each belongs to a book in the library;
  /// deleting the book removes its ebook row (the file is removed by the
  /// app). Existing books are untouched.
  static Future<void> _v2Ebooks(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE ebooks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        book_id INTEGER NOT NULL UNIQUE
          REFERENCES books (id) ON DELETE CASCADE,
        source TEXT NOT NULL,
        source_id TEXT NOT NULL,
        file_path TEXT NOT NULL,
        size_bytes INTEGER NOT NULL DEFAULT 0,
        position INTEGER NOT NULL DEFAULT 0 CHECK (position >= 0),
        total_pages INTEGER NOT NULL DEFAULT 0 CHECK (total_pages >= 0),
        downloaded_at TEXT NOT NULL,
        last_opened_at TEXT,
        UNIQUE (source, source_id)
      )
    ''');
  }

  /// v1.2.1: saved copies of free-catalog pages, so Home shows the classics
  /// at once and offline. Only public catalog data lives here; existing
  /// tables are untouched.
  static Future<void> _v3CatalogCache(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE catalog_cache (
        key TEXT PRIMARY KEY NOT NULL,
        body TEXT NOT NULL,
        saved_at TEXT NOT NULL
      )
    ''');
  }
}
