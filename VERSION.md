# Version

| | |
|---|---|
| Version | **1.4.0** |
| Android build number | **7** |
| Release date | 2026-12-18 |
| Application ID | `com.access21.booknook` |
| Phase | Phase 1 + online search, scanner, free ebooks and Home discovers popular books of every kind (Open Library) with search for any book; permanent signing |

## Where the version lives

Every update, including small fixes, bumps the version and the build number
in all of these places at once:

1. `pubspec.yaml`: `version: 1.4.0+7`
2. `lib/core/constants/app_info.dart`: `AppInfo.version` and `AppInfo.buildNumber`
3. This file
4. `CHANGELOG.md`: a new `## [x.y.z]` entry
5. APK file names, which CI builds from `pubspec.yaml` (for example `BookNook-v1.4.0-arm64.apk`)

`test/version_sync_test.dart` fails CI if these disagree.

## Rules

- Patch (1.0.x): bug fixes and small improvements.
- Minor (1.x.0): new features, such as each roadmap phase.
- Major (x.0.0): breaking changes.
- The build number always goes up by one and is never reused.
- Never change the application ID or the signing key after the first release,
  or Android will refuse to update the installed app. From 1.2.1 the key is
  made from the `ANDROID_KEYSTORE_PASSWORD` secret: never change that secret.
