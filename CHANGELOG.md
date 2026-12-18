# Changelog

All notable changes to BookNook are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and the project uses [Semantic Versioning](https://semver.org/).

## [1.4.0] - 2026-12-18

Build 7. Home shows popular books of every kind, and free classics load in seconds.

### Added
- **Discover on Home** (replaces the Free classics switch): **Most popular** shows the books trending with Open Library readers this month, new and old, with covers, ratings and **First · Back · Page X of 10 · Next · Last** paging. Pages are saved on the phone, so Home opens at once next time and works offline.
- Tapping any book opens its full page: title, author, pages and year, readers' ratings with the 5★ to 1★ breakdown, your own rating and review, **Description** and **Synopsis**, and details.
- **Read free** on a book's page when a free Project Gutenberg edition exists (popular classics carry a "Free" label on their cover).
- Book pages fetch a missing **description** from Google Books (matched by title and author).
- Searching on Home shows **All books** first and, when there are any, a few **Free to read** classics with **See all free results**.

### Changed
- Free classics (Home search and Add Book → Free ebooks) now come from **Open Library**, which lists every work that has a Project Gutenberg edition. The slow Gutendex service is no longer used at all. Book texts and covers still download straight from Project Gutenberg.
- Downloading a classic again from its book page goes straight to Project Gutenberg.

### Removed
- Gutendex (the service behind "The service took too long to answer").

## [1.3.1] - 2026-12-18

Build 6. Fixes from the 1.3.0 build checks.

### Fixed
- The Home search test expected the book title once, but it also appears on the book's generated cover. The test now allows for that (the app itself was fine).
- Analyzer warning in the book page: the synopsis is now chosen once, with no redundant null check.
- Analyzer note: the saved-list note on Home uses a null-aware list element.

## [1.3.0] - 2026-12-18

Build 5. Search any book from Home, with a full book page: ratings, reviews, description and synopsis.

### Added
- **Search any book on Home**: the search box now finds any book by title, author or ISBN (from Google Books and Open Library), not only free classics. Results appear in seconds under **All books**, with the cover, author, year, readers' average rating and the start of the description. Free classics that match are still listed below under **Free to read**.
- **Book page** (tap a found book):
  - Title, author, pages and year, with the cover, genre and language.
  - **Ratings**: the readers' average (for example 3.78), how many ratings it is based on, and a bar for each star value from 5★ down to 1★ with its percentage and count. Ratings come from Open Library readers; when Open Library has none, the Google Books average is shown instead.
  - **Your review**: tap the stars to rate it and write your own review. Rating or reviewing adds the book to your library (as Want to Read) if it isn't there yet.
  - **Description** (from Google Books) and **Synopsis** (from Open Library), folded with **Show more** when long. When both say the same thing, only one is shown.
  - Details: pages, published, publisher, language, genre and ISBN.
  - **Add to my library** opens the add form already filled in, synopsis included. If the book is already in your library, the page says so and opens it instead.
- Tests for the ratings breakdown, the Open Library lookups and the new Home search and book page.

### Changed
- Add Book → Search online works as before (tap a result to add it).

### Notes
- Written reviews by other readers aren't included: Google Books and Open Library don't share them, and Goodreads and StoryGraph have no public API. "Your review" is your own, saved with the book.

## [1.2.1] - 2026-12-18

Build 4. Free classics load reliably, and updates keep your data.

### Fixed
- **"The service took too long to answer"** on Home. The free catalog (Gutendex, a volunteer-run service for Project Gutenberg) is often slow even on fast connections. BookNook now waits longer (up to 40 seconds), tries a second time automatically, and after a few seconds says it is still loading.
- **Updates no longer wipe your books, downloads and reading places** once the new signing secret is set: every build is signed with the same permanent key, so Android installs updates over the old version (see README → Release signing). Moving from 1.2.0 needs one last uninstall, because 1.2.0 used a temporary key.
- The reader saves your page as soon as the app goes to the background, so the place is kept even if Android closes the app.

### Added
- **Saved catalog pages**: each popular page is saved on the phone after it loads, so Home shows the classics instantly next time, and offline. Saved pages older than a day refresh quietly in the background; if the catalog doesn't answer, the saved list stays and a note says when it was saved.
- The next popular page loads in the background while you browse, so **Next** is usually instant.
- **Download & read** on a book page works even when the catalog is down, by downloading straight from Project Gutenberg.
- CI: a permanent signing key made from one GitHub Secret (`ANDROID_KEYSTORE_PASSWORD`, at least 20 characters). The run's Summary page shows which key signed the APKs.
- Tests for saved pages, the retry and the v2→v3 migration.

### Database
- Version 3 adds the `catalog_cache` table (public catalog data only). Existing books, ebooks and settings are untouched.

## [1.2.0] - 2026-12-18

Build 3. Discover-first Home and a page for every free classic.

### Added
- **Home opens on Free classics**: a search box and a grid of popular free ebooks, with **First · Back · Page X of 10 · Next · Last** paging (search results page the same way). A switch at the top shows **My reading**, the reading dashboard from earlier versions.
- **Free ebook page** (tap any classic):
  - **Your rating**: tap the stars to rate it, and tap the same star again to clear the rating.
  - **Your comment**: type your thoughts and save them.
  - **Start reading** (or **Continue reading**): downloads the book once, then opens the reader.
  - Details: language, genre, summary, subjects and how popular it is, with a link to the book in your library.
- Rating or commenting on a classic adds it to your library as Want to Read without downloading it. Starting to read later reuses the same book, so the rating, comment and progress stay together.
- Book pages of linked classics that aren't downloaded show **Download & read**.
- Tests for catalog paging and the new Home and book page.

### Changed
- Removing a download keeps the book linked to Project Gutenberg, so it can be downloaded again from its page.
- The Free ebooks screen uses the same grid and paging as Home.

## [1.1.0] - 2026-12-17

Build 2. Online search, barcode scanning and free ebooks.

### Added
- **Search online**: find books on Google Books and Open Library by title, author or ISBN. Results from both are merged and duplicates combined. Choosing one opens the add form already filled in (details plus a downloaded cover), and every field can still be corrected before saving.
- **Scan ISBN barcode** with the camera. The permission is asked only when the scanner opens, and the ISBN can also be typed in. Scanned books are looked up online; if nothing is found, the form opens with the ISBN filled in.
- **Free ebooks**: browse and search Project Gutenberg's public-domain classics (via Gutendex), download one with a progress bar, and it is added to the library as an eBook.
- **In-app reader** for downloaded ebooks: swipe or use the arrow keys to turn pages, adjustable text size, and the place is remembered. Reading updates the book's progress automatically and offers to mark it completed at the end.
- **Home**: "Your ebooks" (downloaded, with progress) and "Free classics" (popular downloads, with a Browse all link).
- **Book details**: a card to open a downloaded ebook or remove the download (the book and its history are kept).
- The Add Book tab starts with Search online, Scan barcode and Free ebooks shortcuts.
- Tests for the search parsers and merging, downloads, cover detection, ebook catalog parsing, text paging, the ebooks table and the v1→v2 migration.

### Changed
- Database version 2 adds an `ebooks` table. Existing books are untouched.
- Deleting a book also deletes its downloaded ebook file.
- The app now uses the internet (only for search, covers and free ebooks) and the camera (only in the scanner). The privacy page explains both.

## [1.0.0] - 2026-12-17

Build 1. Phase 1 (Foundation).

### Added
- BookNook app with the approved light pink design system, rounded cards and serif headings.
- Open-book-with-heart app icon (adaptive icon plus legacy PNGs).
- Five main sections: Home, Library, Add Book, Statistics and Profile.
- Bottom navigation on phones and a navigation rail on tablets and in landscape.
- Offline SQLite database with versioned migrations.
- Home dashboard built from real data: book counts by status, continue reading with progress, pages read, books finished this month and year, a 6-month chart, recently added books and a daily reading quote.
- Library with a bookshelf grid and a detailed list view.
- Search by title, author or ISBN.
- Filters by status, format, genre, minimum rating and favorites.
- Sorting by title, author, date added, date started, date finished, progress and rating.
- Favorites, archive and restore, and permanent delete with confirmation.
- Manual book entry and editing with every book field, cover photos from the gallery, physical, eBook and audiobook formats, and audiobook length and listening progress.
- Reading status rules: start and finish dates are recorded automatically, completing sets 100% progress, and reopening clears the finish date.
- Progress updates with quick +1/+5/+10/+25 buttons and an offer to mark the book completed at the last page.
- Validation for titles, pages, dates (no finish before start, no future dates), ratings and ISBN check digits.
- Duplicate detection by ISBN or by title and author before adding a book.
- Statistics: totals, pages read, average rating, average time to finish, status and format charts, books completed per month and per year, most-read author and genre.
- Profile: name for the greeting, archived books, version, in-app changelog, privacy information and open-source licenses.
- Unit tests for business rules, ISBNs, the repository and statistics; widget tests for navigation and the add form.
- GitHub Actions workflow for formatting, analysis, tests and ARM64, ARMv7 and universal APKs, with errors listed on the run's Summary page.
- Android Gradle files generated from the installed Flutter's template at build time, so build tool versions always match Flutter's requirements.
