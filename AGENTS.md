# AGENTS.md: working on BookNook

Guidance for AI agents and contributors. Read this, README.md, ROADMAP.md and
CHANGELOG.md before changing anything.

## Identity (do not change without the owner's approval)

- App name: **BookNook** (shown as "BookNook ♡"). Tagline: *Every page is a little adventure.*
- Android application ID / namespace: `com.access21.booknook`. **Never change it.**
- Signing key: provided to CI via GitHub Secrets. **Never commit keys or passwords.**
  With only `ANDROID_KEYSTORE_PASSWORD` set, `tool/ci/signing_key.py` derives
  the permanent key from it. Never change that script's constants (salt,
  scrypt settings, certificate fields): doing so changes the key and breaks
  updates for every installed copy.
- Palette (lib/core/theme/app_colors.dart): background #FFF5F8, surface #FFFFFF,
  soft pink #F9DDE8, pastel pink #EAB5CD, primary #CF789E, primary dark #AD5279,
  text #713B53, secondary text #92576F. Filled buttons use primary dark for
  contrast; never put small white text on #CF789E.

## Architecture

- Feature-first folders under `lib/features/<feature>/` with `data/`
  (SQLite access), `domain/` (pure models and rules) and `presentation/`
  (widgets), plus a `<feature>_providers.dart` file.
- Riverpod 3. Repositories are plain classes exposed through `Provider`s.
  Every write goes through `BookActions` (library_providers.dart), which bumps
  `dataRevisionProvider` so all screens refresh.
- Business rules live in `BookRules` (pure, unit-tested). The repository calls
  `prepareForSave` and `validateOrThrow` before every insert and update.
- Statistics are computed only from stored records (`StatsRepository`).
  Never show hard-coded or sample numbers.
- No `StateProvider`/`StateNotifier` (legacy in Riverpod 3); use `Notifier`.

## Online features

- All HTTP goes through `httpClientProvider` and `Network` (lib/core/services/
  network.dart), which turn failures into friendly `NetworkException`s.
  Tests use `MockClient` from package:http/testing.dart.
- No API keys or secrets in the app. Send only what the reader typed or
  scanned, never library data.
- Online features must fail gracefully offline; core features never need the
  internet. Providers that hit the network should return an error value
  instead of throwing (see `popularEbooksPageProvider`), so Riverpod doesn't
  retry endlessly.
- Free ebooks must be public domain: Project Gutenberg works, found
  through Open Library (`OpenLibraryFreeBooks`: `search.json` with
  `ebook_provider:project_gutenberg`, keeping docs with
  `id_project_gutenberg`). Texts download from
  `https://www.gutenberg.org/ebooks/{id}.txt.utf-8`. Never add sources of
  copyrighted ebooks (pirate sites such as OceanofPDF were requested and
  declined).
- Home Discover (`DiscoverBrowser`): without a search, Open Library's
  `/trending/monthly.json` (32 per page, 10 pages); with a search, Google
  Books + Open Library (`anyBookSearchProvider`) and a few free classics.
  Book pages (`BookInfoScreen`) look the book up on Open Library
  (`communityInfo`: work key by ISBN, then title/author) for readers'
  ratings (`/works/OL…W/ratings.json`, counts per star) and the synopsis,
  and on Google Books for a missing description. Found books are for
  tracking (synopsis, details, add to library), and for reading only when
  a Project Gutenberg edition exists (`gutenbergId`).
- Gutendex was removed in 1.4.0: it was too slow to use (80 s without an
  answer). Requests use `Network.getJsonWithRetry` (20 s, tried twice).
  Trending and free-classic pages are saved in the `catalog_cache` table
  (`CatalogCache`) and shown from there first, refreshed after a day; keep
  Home working from saved pages when a service is slow or offline. Only
  public catalog data goes in that table.

## Database rules

- Schema changes go in `lib/core/database/migrations.dart` as a **new**
  version step. Never edit a shipped step, and never drop user data.
- Bump `DatabaseMigrations.latestVersion` and add a migration test.
- Dates: calendar dates as `yyyy-MM-dd`, timestamps as UTC ISO-8601.
- `ReadingStatus.dbValue` and `BookFormat.dbValue` strings are stored data.
  Never rename them.

## Every change must

1. Bump the version in `pubspec.yaml`, `AppInfo` (app_info.dart),
   `VERSION.md`, and add a `CHANGELOG.md` entry. `test/version_sync_test.dart`
   enforces this. Patch for fixes, minor for features, major for breaking changes.
   The build number always increases. (Exception: fixes made before a
   version's first successful build, which was never installed, may keep
   that unreleased version.)
2. Keep existing features working; do not remove features to fix errors.
3. Add or update tests.
4. Pass `dart format`, `flutter analyze` (no errors or warnings) and `flutter test`.
5. Update README.md and ROADMAP.md when behavior or plans change.
6. Report honestly what was and wasn't verified. Never claim a build or test
   passed unless it actually ran.

## Style

- Follow `analysis_options.yaml` (flutter_lints). Avoid deprecated APIs
  (e.g. use `withValues(alpha:)`, `WidgetStateProperty`).
- Check `mounted`/`context.mounted` after every `await` before using context.
- Keep screens uncluttered and responsive: phones use the bottom bar, widths
  of 600dp and up use the navigation rail, and content is capped at 1100dp.
- User-facing text is friendly, short and plain.

## Build and CI

- Android Gradle files are generated per build from the installed Flutter's
  template (`tool/ci/prepare_android.sh`). Do not hand-pin Gradle/AGP/Kotlin
  versions; customise Android only through the manifest, resources,
  `MainActivity.kt` and `android/app/booknook.gradle`.
- `flutter analyze` must have no errors or warnings. Infos are reported but
  do not fail CI; fix them when practical.

- `.github/workflows/android-build.yml` applies an uploaded project ZIP (if
  one was uploaded to the repo root, which is how the owner updates from a
  phone), then runs `tool/ci/checks.sh` and `tool/ci/build_apks.sh`.
  Put CI changes in those scripts: workflows cannot change workflow files,
  so the YAML can only be edited by hand on GitHub.
- APK names: `BookNook-v<version>-arm64.apk`, `-armv7.apk`, `-universal.apk`.
