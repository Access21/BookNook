import 'package:booknook/core/database/app_database.dart';
import 'package:booknook/shared/models/book.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens a fresh in-memory database with the real schema and migrations.
Future<Database> openTestDatabase() async {
  sqfliteFfiInit();
  return AppDatabase.open(
    factory: databaseFactoryFfi,
    path: inMemoryDatabasePath,
    singleInstance: false,
  );
}

/// A fixed "now" so tests never depend on the real clock.
final DateTime testNow = DateTime(2026, 6, 15, 10, 30);

Book testBook(String title, {String author = 'Test Author'}) =>
    Book.create(title: title, author: author, now: testNow);
