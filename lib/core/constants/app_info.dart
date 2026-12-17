// Application identity and version.
//
// Keep [AppInfo.version] and [AppInfo.buildNumber] identical to the
// `version:` line in pubspec.yaml, VERSION.md and the newest CHANGELOG.md
// entry. test/version_sync_test.dart enforces this.

abstract final class AppInfo {
  static const String name = 'BookNook';
  static const String tagline = 'Every page is a little adventure.';
  static const String version = '1.2.0';
  static const int buildNumber = 3;
  static const String applicationId = 'com.access21.booknook';

  static String get fullVersion => '$version ($buildNumber)';
}
