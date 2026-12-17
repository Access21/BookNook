import 'dart:io';

import 'package:booknook/core/constants/app_info.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every update must bump the version everywhere at once. These checks fail
/// the build if pubspec.yaml, the About screen, VERSION.md or CHANGELOG.md
/// disagree.
void main() {
  test('pubspec.yaml matches AppInfo', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match, isNotNull, reason: 'pubspec.yaml needs version: x.y.z+n');
    expect(match!.group(1), AppInfo.version);
    expect(int.parse(match.group(2)!), AppInfo.buildNumber);
  });

  test('CHANGELOG.md has an entry for this version', () {
    final changelog = File('CHANGELOG.md').readAsStringSync();
    expect(changelog, contains('## [${AppInfo.version}]'));
  });

  test('VERSION.md states this version and build', () {
    final version = File('VERSION.md').readAsStringSync();
    expect(version, contains('**${AppInfo.version}**'));
    expect(version, contains('**${AppInfo.buildNumber}**'));
  });
}
