<p align="center">
  <img src="assets/icons/app_icon.png" width="112" alt="BookNook icon: an open book with a heart" />
</p>

<h1 align="center">BookNook ♡</h1>
<p align="center"><em>Every page is a little adventure.</em></p>

BookNook is a cozy, offline-first personal book tracker for Android phones and
tablets, built with Flutter. It keeps your library, reading progress, dates
and statistics on your device, with no account and no subscription.

**Current version:** 1.2.0 (build 3). See
[CHANGELOG.md](CHANGELOG.md) and [ROADMAP.md](ROADMAP.md).

## Features

- **Find books online:** search Google Books and Open Library by title,
  author or ISBN, or scan the barcode with the camera. Details and cover are
  filled in, and you can correct anything before saving.
- **Discover on Home:** Home opens on the books trending with Open Library
  readers this month, new and old, with First / Back / Next / Last paging
  (10 pages), and a search box for any book by title, author or ISBN. Each
  book has a page with its pages, description and synopsis, readers'
  ratings with a 5★ to 1★ breakdown, and your own rating and review; add it
  to your library in one tap.
- **Free classics:** public-domain books from Project Gutenberg, found
  through Open Library (Add Book → Free ebooks, the "Free to read" results
  of a search, or **Read free** on a book's page). Each classic has its own
  page where you can rate it, write a comment and start reading. Books
  download once and open in BookNook's paged reader, and progress updates
  itself.
- **My reading:** the switch at the top of Home shows your reading
  dashboard: continue reading, your ebooks, library counts, highlights and
  a monthly chart, all from your real data, plus a daily reading quote.
- **Library** as a pink bookshelf or a detailed list, with search (title,
  author, ISBN), filters (status, format, genre, rating, favorites), seven sort
  orders, favorites, archive/restore and delete.
- **Add and edit books** with every field: cover photo, ISBN-10/13, publisher,
  publication date, genre, language, description, pages or audiobook length,
  status, dates, rating, review and notes. Duplicate warnings are included.
- **Reading rules:** start and finish dates fill in automatically, finishing sets
  100%, progress stays between 0 and 100%, and finish dates can't come before
  start dates.
- **Statistics:** totals, pages read, average rating, average time to finish,
  status and format charts, books per month and per year, and most-read author
  and genre.
- **Profile:** your name, archived books, version, in-app changelog, privacy
  information and licenses.
- **Adaptive layout:** bottom navigation on phones and a navigation rail on
  tablets (Lenovo Idea Tab 11) and in landscape.

## Tech stack

| Area | Choice |
|---|---|
| Framework | Flutter (stable channel), Dart 3.8+ |
| State management | Riverpod 3 |
| Database | SQLite via `sqflite`, versioned migrations |
| Images | `image_picker` (Android photo picker, no permissions needed) |
| Online | `http` (Google Books, Open Library, Project Gutenberg), `mobile_scanner` (ISBN barcodes) |
| CI/CD | GitHub Actions (Java 21, Gradle files generated from Flutter's template) |

## Project structure

```
lib/
  main.dart                 App start-up (opens the database)
  app/                      App widget, adaptive shell, navigation
  core/
    constants/              App info and version, motivational messages
    theme/                  Colors, spacing, the pink theme
    database/               SQLite open, migrations, shared providers
    services/               Cover image storage
    utils/                  Dates, ISBN, ids, text helpers
  features/
    dashboard/              Home screen
    ebooks/                 Free ebooks: catalog, downloads, reader
    library/                Books: data, business rules, providers, screens
    search/                 Online search and ISBN scanner
    statistics/             Stats queries, models and screen
    settings/               Settings store, profile, changelog, privacy
  shared/
    models/                 Book, ReadingStatus, BookFormat
    widgets/                Logo, cover, charts, cards, ratings
test/                       Unit and widget tests
tool/generate_icons.py      Regenerates the launcher icon PNGs
```

## Building

GitHub Actions builds everything on each push to `main`. The workflow
(`.github/workflows/android-build.yml`) is deliberately small; the steps live
in `tool/ci/` so they update together with the code:

1. `tool/ci/checks.sh`: `flutter pub get`, `dart format` check,
   `flutter analyze` (errors and warnings fail; infos are listed),
   `flutter test`. Problems are written to the run's Summary page.
2. `tool/ci/build_apks.sh`: `BookNook-vX.Y.Z-arm64.apk`,
   `BookNook-vX.Y.Z-armv7.apk` and `BookNook-vX.Y.Z-universal.apk`, uploaded
   as one workflow artifact
3. On a `vX.Y.Z` tag, if the checks passed: a GitHub Release with the APKs

Locally, with Flutter installed:

```bash
flutter pub get
dart format .
flutter analyze --no-fatal-infos
flutter test
bash tool/ci/prepare_android.sh   # generates the Android Gradle files
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
```

The Android Gradle files (`android/*.gradle.kts`, the Gradle wrapper and
`android/app/build.gradle.kts`) are not stored in the repo. They are generated
from the installed Flutter's own template by `tool/ci/prepare_android.sh`, so
the Gradle, Android Gradle Plugin and Kotlin versions always match what that
Flutter release requires. The repo keeps only BookNook's own Android files:
the manifest, icons, launch theme, `MainActivity.kt` and `android/app/booknook.gradle`.

### Updating the code from a phone

Upload a BookNook project ZIP to the top of the repository (Add file → Upload
files). The **Apply uploaded ZIP** step of the Android build workflow replaces
the code with the ZIP's contents (everything except `.github/`), formats it,
commits it, and then checks and builds it in the same run.

### Release signing

Android only installs an update over an existing app if both are signed with
the same key; otherwise the old version must be uninstalled, which deletes
its books, downloads and reading places. Set this up once, before installing
a build you intend to keep.

**Easiest (works from a phone):** add one repository secret (Settings →
Secrets and variables → Actions → New repository secret):

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_PASSWORD` | A long random password, at least 20 characters |

CI makes BookNook's permanent signing key from it (`tool/ci/signing_key.py`):
the same secret always gives the same key, so every build updates the last
one. Keep a copy of the password in your password manager, and never change
or delete the secret: a different secret means a different key, and phones
would refuse the next update. The run's Summary page says which key signed
the APKs and shows the end of the certificate fingerprint, which stays the
same from build to build.

**Your own keystore (optional):** add all four secrets instead:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | The release keystore (.jks), base64-encoded |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password |
| `ANDROID_KEY_ALIAS` | Key alias |
| `ANDROID_KEY_PASSWORD` | Key password |

Without any of them, CI signs with a temporary debug key and shows a
warning. Never commit keystores or passwords. `.gitignore` blocks them.

## Privacy

All library data stays on the device; there is no account and no tracking.
The internet is used only to search Google Books and Open Library, download
covers, see trending books, and find and download Project Gutenberg ebooks (through Open Library).
Only search words or a scanned ISBN are sent. The camera is requested only
when the barcode scanner is opened.

## License

MIT. See [LICENSE](LICENSE).
