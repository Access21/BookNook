import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'migrations.dart';

/// Opens the local SQLite database that holds all of the reader's data.
abstract final class AppDatabase {
  static const String fileName = 'booknook.db';

  /// Opens (creating or migrating as needed) the database.
  ///
  /// Tests pass an FFI [factory] and an in-memory [path].
  static Future<Database> open({
    DatabaseFactory? factory,
    String? path,
    bool singleInstance = true,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await dbFactory.getDatabasesPath(), fileName);
    return dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: DatabaseMigrations.latestVersion,
        singleInstance: singleInstance,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) => DatabaseMigrations.create(db),
        onUpgrade: (db, from, to) =>
            DatabaseMigrations.upgrade(db, from: from, to: to),
      ),
    );
  }
}
