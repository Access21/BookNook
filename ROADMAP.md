# Roadmap

Status key: ✅ done · 🔜 next · ⏳ planned

## Phase 1 — Foundation ✅ (v1.0.0)
- ✅ Flutter project setup, clean feature-based architecture, Riverpod
- ✅ Light pink design system and app icon
- ✅ Responsive navigation (bottom bar / navigation rail)
- ✅ SQLite database foundation with migrations
- ✅ Dashboard from real data
- ✅ Book library: grid/list, search, filters, sorting, favorites, archive, delete, duplicate detection
- ✅ Manual book entry and editing
- ⏳ Custom categories and collections (moved to Phase 5)

## Online search, scanner and free ebooks ✅ (v1.1.0, brought forward from Phase 4)
- ✅ Google Books and Open Library search by title, author or ISBN, merged results
- ✅ Automatic details and cover download, with manual correction before saving
- ✅ Camera ISBN barcode scanner (camera requested only when used), manual ISBN fallback
- ✅ Free public-domain ebooks from Project Gutenberg: browse, search, download, read in-app
- ✅ Home: Your ebooks and Free classics
- ✅ v1.2.0: Home opens on a paged Free classics grid (10 pages, First/Back/Next/Last); classic pages with rating, comment and Start reading
- ✅ v1.2.1: saved catalog pages, longer waits and retries for the free catalog; permanent signing so updates keep data
- ✅ v1.3.0: Home search finds any book (Google Books + Open Library); book page with ratings (5★ to 1★ breakdown), your rating and review, description, synopsis and Add to my library
- ✅ v1.4.0: Home Discover with Open Library trending books (10 pages); free classics via Open Library instead of Gutendex; Read free on book pages
- ⏳ Migrate `package:flutter/material.dart` imports to `package:material_ui` (Flutter 3.47+)

## Phase 2 — Reading Management 🔜 (v1.5.0)
- Reading sessions (start/end time, duration, pages read) and a reading timer
- Reading history records, so rereading a book keeps every previous read
- Session-based progress, so statistics never double-count pages
- Estimated completion date from reading pace
- Database migration v2: `reading_records` and `reading_sessions`, backfilled from existing books

## Phase 3 — Statistics and Goals ⏳ (v1.6.0)
- Pages and time read today, this week, this month and this year
- Reading streaks (current and longest), calendar and heatmap
- Date filters: today, week, month, year, all time, custom range
- Goals: daily pages and minutes, weekly, monthly and yearly books, with history and milestones
- Optional reminders

## Phase 4 — Online Integration ✅ (done early in v1.1.0, see above)

## Phase 5 — Personalization and Backup ⏳ (v1.7.0)
- Notes and quotes with page references, search and export
- Custom categories and collections
- Theme (optional dark mode), font size and date format settings, profile picture
- JSON backup and restore, CSV and XLSX export, validated import with duplicate handling

## Phase 6 — Quality Assurance ⏳
- Performance tuning for large libraries, migration tests, more widget and integration tests

## Phase 7 — Release ⏳
- Signed release builds, installation testing on the Lenovo Idea Tab 11 and phones, release notes
