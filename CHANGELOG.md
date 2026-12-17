# Changelog

All notable changes to BookNook are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and the project uses [Semantic Versioning](https://semver.org/).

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
