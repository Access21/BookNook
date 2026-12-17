import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import 'data/settings_store.dart';

final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => SqliteSettingsStore(ref.watch(appDatabaseProvider)),
);

/// The reader's display name, or an empty string when not set.
final profileNameProvider = FutureProvider<String>((ref) async {
  final store = ref.watch(settingsStoreProvider);
  return (await store.read(SettingKeys.profileName)) ?? '';
});

/// Profile changes.
class ProfileController extends Notifier<void> {
  static const int maxNameLength = 40;

  @override
  void build() {}

  Future<void> setName(String name) async {
    final trimmed = name.trim();
    final value = trimmed.isEmpty
        ? null
        : trimmed.substring(0, trimmed.length.clamp(0, maxNameLength));
    await ref.read(settingsStoreProvider).write(SettingKeys.profileName, value);
    ref.invalidate(profileNameProvider);
  }
}

final profileControllerProvider = NotifierProvider<ProfileController, void>(
  ProfileController.new,
);
