import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'core/database/app_database.dart';
import 'core/database/database_providers.dart';
import 'core/services/cover_storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _start();
}

Future<void> _start() async {
  try {
    final database = await AppDatabase.open();
    final documents = await getApplicationDocumentsDirectory();
    runApp(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          coverStorageProvider.overrideWithValue(CoverStorage(documents.path)),
        ],
        child: const BookNookApp(),
      ),
    );
  } catch (error) {
    runApp(StartupErrorApp(error: error, onRetry: _start));
  }
}
