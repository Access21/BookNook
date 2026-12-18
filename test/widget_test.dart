import 'dart:convert';
import 'dart:io';

import 'package:booknook/app/app.dart';
import 'package:booknook/core/database/database_providers.dart';
import 'package:booknook/core/services/cover_storage.dart';
import 'package:booknook/core/services/network.dart';
import 'package:booknook/features/ebooks/data/catalog_cache.dart';
import 'package:booknook/features/ebooks/domain/ebook_record.dart';
import 'package:booknook/features/ebooks/ebook_providers.dart';
import 'package:booknook/features/library/library_providers.dart';
import 'package:booknook/features/search/search_providers.dart';
import 'package:booknook/features/settings/data/settings_store.dart';
import 'package:booknook/features/settings/settings_providers.dart';
import 'package:booknook/features/statistics/domain/reading_stats.dart';
import 'package:booknook/features/statistics/statistics_providers.dart';
import 'package:booknook/shared/models/book.dart';
import 'package:booknook/shared/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/test_database.dart';

/// Open Library's trending list: one new book and one free classic.
const _trendingJson = {
  'query': '/trending/monthly',
  'works': [
    {
      'key': '/works/OL17930368W',
      'title': 'Atomic Habits',
      'author_name': ['James Clear'],
      'first_publish_year': 2016,
      'number_of_pages_median': 320,
      'ratings_average': 4.3,
      'ratings_count': 120,
    },
    {
      'key': '/works/OL66554W',
      'title': 'Pride and Prejudice',
      'author_name': ['Jane Austen'],
      'id_project_gutenberg': ['1342'],
    },
  ],
};

/// Open Library search for works with a Project Gutenberg edition.
const _freeJson = {
  'numFound': 100,
  'docs': [
    {
      'key': '/works/OL66554W',
      'title': 'Pride and Prejudice',
      'author_name': ['Jane Austen'],
      'language': ['eng'],
      'subject': ['Courtship -- Fiction'],
      'id_project_gutenberg': ['1342'],
    },
  ],
};

const _googleJson = {
  'items': [
    {
      'volumeInfo': {
        'title': 'The 48 Laws of Power',
        'authors': ['Robert Greene'],
        'publishedDate': '2000',
        'pageCount': 452,
        'description': '<p>Amoral, cunning and ruthless.</p>',
        'averageRating': 4,
        'ratingsCount': 12,
        'industryIdentifiers': [
          {'type': 'ISBN_13', 'identifier': '9780140280197'},
        ],
      },
    },
  ],
};

/// Open Library: trending and free-classic lists as above; general
/// searches find nothing (so results come from Google Books); looking a
/// book up finds its work, with ratings (10 in all: five 5★, three 4★, one
/// 3★, one 2★) and a synopsis.
Object _openLibraryAnswer(Uri url) {
  if (url.path == '/trending/monthly.json') {
    return _trendingJson;
  }
  if (url.path.endsWith('/ratings.json')) {
    return {
      'summary': {'average': 4.2, 'count': 10},
      'counts': {'1': 0, '2': 1, '3': 1, '4': 3, '5': 5},
    };
  }
  if (url.path.startsWith('/works/')) {
    return {'description': 'A synopsis from Open Library.'};
  }
  final query = url.queryParameters['q'];
  if (query != null && query.contains('ebook_provider:project_gutenberg')) {
    return _freeJson;
  }
  if (query != null) {
    return {'docs': <Object>[]};
  }
  return {
    'docs': [
      {'key': '/works/OL1W'},
    ],
  };
}

/// Answers like the book services: Google Books with one result, and Open
/// Library as above.
http.Client _catalogClient() => MockClient((request) async {
  final Object body = switch (request.url.host) {
    'www.googleapis.com' => _googleJson,
    'openlibrary.org' => _openLibraryAnswer(request.url),
    _ => <String, Object>{},
  };
  return http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json'},
  );
});

/// Runs the real app UI with an empty library and no database.
Widget buildApp({Map<String, String>? settings}) {
  return ProviderScope(
    overrides: [
      settingsStoreProvider.overrideWithValue(InMemorySettingsStore(settings)),
      coverStorageProvider.overrideWithValue(
        CoverStorage(Directory.systemTemp.path),
      ),
      dashboardStatsProvider.overrideWith(
        (ref) async => DashboardStats.empty(testNow),
      ),
      statisticsProvider.overrideWith(
        (ref) async => LibraryStatistics.empty(testNow),
      ),
      libraryBooksProvider.overrideWith((ref) async => <Book>[]),
      genresProvider.overrideWith((ref) async => <String>[]),
      httpClientProvider.overrideWithValue(_catalogClient()),
      catalogCacheProvider.overrideWithValue(InMemoryCatalogCache()),
      catalogBookProvider.overrideWith((ref, sourceId) async => null),
      libraryMatchProvider.overrideWith((ref, key) async => null),
      downloadedEbooksProvider.overrideWith((ref) async => <DownloadedEbook>[]),
      downloadedEbookIdsProvider.overrideWith((ref) async => <String>{}),
    ],
    child: const BookNookApp(),
  );
}

void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Finder navLabel(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

void main() {
  testWidgets('home shows popular books with paging, and my reading', (
    tester,
  ) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(
      buildApp(settings: {SettingKeys.profileName: 'Jii'}),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Jii'), findsOneWidget);
    expect(find.text('Discover'), findsOneWidget);
    expect(find.text('Most popular'), findsOneWidget);
    // Titles show under the cover and on the generated cover itself.
    expect(find.text('Atomic Habits'), findsWidgets);
    expect(find.text('Pride and Prejudice'), findsWidgets);
    expect(find.text('Page 1 of 10'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(find.text('Page 2 of 10'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Last page'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Last page'));
    await tester.pumpAndSettle();
    expect(find.text('Page 10 of 10'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('First page'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('First page'));
    await tester.pumpAndSettle();
    expect(find.text('Page 1 of 10'), findsOneWidget);

    await tester.tap(find.text('My reading'));
    await tester.pumpAndSettle();
    expect(find.text('Your nook is waiting'), findsOneWidget);
  });

  testWidgets('a popular book opens its page with ratings and synopsis', (
    tester,
  ) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Atomic Habits').last);
    await tester.pumpAndSettle();

    expect(find.text('Atomic Habits'), findsWidgets);
    expect(find.text('320 pages · 2016'), findsOneWidget);
    expect(find.text('Add to my library'), findsOneWidget);
    expect(find.text('based on 10 ratings'), findsOneWidget);
    expect(find.text('50% (5)'), findsOneWidget);
    expect(find.text('Your review'), findsOneWidget);
    expect(find.text('Synopsis'), findsOneWidget);
    expect(find.text('A synopsis from Open Library.'), findsOneWidget);
    // Not a free classic.
    expect(find.text('Read free'), findsNothing);
  });

  testWidgets('a popular free classic can be read free', (tester) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pride and Prejudice').last);
    await tester.pumpAndSettle();
    expect(find.text('Read free'), findsOneWidget);

    await tester.tap(find.text('Read free'));
    await tester.pumpAndSettle();
    expect(find.text('Start reading'), findsOneWidget);
  });

  testWidgets('home search finds any book and shows its synopsis', (
    tester,
  ) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(
      find.widgetWithText(
        TextField,
        'Search any book by title, author or ISBN',
      ),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).first, '48 laws of power');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    // The title shows on the result and on its generated cover.
    expect(find.text('All books'), findsOneWidget);
    expect(find.text('The 48 Laws of Power'), findsWidgets);
    expect(find.text('Robert Greene'), findsOneWidget);
    expect(find.text('4.0 · 12 ratings'), findsOneWidget);

    await tester.tap(find.text('Robert Greene'));
    await tester.pumpAndSettle();

    // Title, author and pages (the cover repeats title and author).
    expect(find.text('The 48 Laws of Power'), findsWidgets);
    expect(find.text('Robert Greene'), findsWidgets);
    expect(find.text('452 pages · 2000'), findsOneWidget);
    expect(find.text('Add to my library'), findsOneWidget);

    // Readers' ratings with the 5 to 1 star breakdown.
    expect(find.text('Ratings'), findsOneWidget);
    expect(find.text('4.20'), findsOneWidget);
    expect(find.text('based on 10 ratings'), findsOneWidget);
    expect(find.text('50% (5)'), findsOneWidget);
    expect(find.text('30% (3)'), findsOneWidget);
    expect(find.text('0% (0)'), findsOneWidget);

    // Your own rating and review.
    expect(find.text('Your review'), findsOneWidget);
    expect(find.text('Save review'), findsOneWidget);

    // Description from Google Books, synopsis from Open Library.
    expect(find.text('Description'), findsOneWidget);
    expect(find.text('Amoral, cunning and ruthless.'), findsOneWidget);
    expect(find.text('Synopsis'), findsOneWidget);
    expect(find.text('A synopsis from Open Library.'), findsOneWidget);
    expect(find.text('9780140280197'), findsOneWidget);
  });

  testWidgets('a free classic opens with rating, comment and start reading', (
    tester,
  ) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(navLabel('Add Book'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Free ebooks'));
    await tester.pumpAndSettle();
    expect(find.text('Page 1 of 4'), findsOneWidget);

    await tester.tap(find.text('Pride and Prejudice').last);
    await tester.pumpAndSettle();

    expect(find.text('Start reading'), findsOneWidget);
    expect(find.text('Your rating'), findsOneWidget);
    expect(find.text('Your comment'), findsOneWidget);
    expect(find.text('Save comment'), findsOneWidget);
  });

  testWidgets('all five sections open from the navigation bar', (tester) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(navLabel('Library'));
    await tester.pumpAndSettle();
    expect(find.text('No books yet'), findsOneWidget);

    await tester.tap(navLabel('Add Book'));
    await tester.pumpAndSettle();
    expect(find.text('Add a book'), findsWidgets);
    expect(find.text('Title *'), findsOneWidget);
    expect(find.text('Search online'), findsOneWidget);
    expect(find.text('Scan barcode'), findsOneWidget);
    expect(find.text('Free ebooks'), findsOneWidget);

    await tester.tap(navLabel('Statistics'));
    await tester.pumpAndSettle();
    expect(find.text('Stats will bloom here'), findsOneWidget);

    await tester.tap(navLabel('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Add your name'), findsOneWidget);

    await tester.tap(navLabel('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Most popular'), findsOneWidget);
  });

  testWidgets('the add form requires a title', (tester) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(navLabel('Add Book'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save book'));
    await tester.pumpAndSettle();

    expect(find.text('Please enter a title'), findsOneWidget);
  });

  testWidgets('tablets get a navigation rail', (tester) async {
    tester.view.physicalSize = const Size(2560, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('progress bar and star rating render', (tester) async {
    int? rating;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                const PinkProgressBar(value: 0.4),
                StarRating(
                  rating: rating,
                  onChanged: (value) => setState(() => rating = value),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.star_outline_rounded).at(2));
    await tester.pump();
    expect(rating, 3);
  });
}
