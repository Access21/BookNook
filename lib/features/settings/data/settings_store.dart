import 'package:sqflite/sqflite.dart';

/// Keys for values kept in the settings table.
abstract final class SettingKeys {
  static const String profileName = 'profile_name';
  static const String libraryViewMode = 'library_view_mode';
  static const String readerFontSize = 'reader_font_size';
}

/// Simple key-value settings storage.
abstract interface class SettingsStore {
  Future<String?> read(String key);

  /// Writes a value. Writing null removes the key.
  Future<void> write(String key, String? value);
}

class SqliteSettingsStore implements SettingsStore {
  SqliteSettingsStore(this._db);

  final DatabaseExecutor _db;

  @override
  Future<String?> read(String key) async {
    final rows = await _db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.first['value'] as String?;
  }

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      await _db.delete('settings', where: 'key = ?', whereArgs: [key]);
      return;
    }
    await _db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

/// In-memory settings, used by widget tests.
class InMemorySettingsStore implements SettingsStore {
  InMemorySettingsStore([Map<String, String>? initial])
    : _values = {...?initial};

  final Map<String, String> _values;

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
  }
}
