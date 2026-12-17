import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../services/cover_storage.dart';

/// The open database. Overridden in main() once the database is ready, and
/// in tests with an in-memory database.
final appDatabaseProvider = Provider<Database>(
  (ref) => throw UnimplementedError('appDatabaseProvider must be overridden'),
);

/// Cover image storage. Overridden in main() with the documents folder.
final coverStorageProvider = Provider<CoverStorage>(
  (ref) => throw UnimplementedError('coverStorageProvider must be overridden'),
);

/// Increases after every change to the reader's data. Screens that show
/// stored data watch it, so they refresh automatically after edits.
class DataRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final dataRevisionProvider = NotifierProvider<DataRevision, int>(
  DataRevision.new,
);
