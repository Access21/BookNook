import 'dart:io';

import 'package:booknook/app/app.dart';
import 'package:booknook/core/database/database_providers.dart';
import 'package:booknook/core/services/cover_storage.dart';
import 'package:booknook/features/library/library_providers.dart';
import 'package:booknook/features/settings/data/settings_store.dart';
import 'package:booknook/features/settings/settings_providers.dart';
import 'package:booknook/features/statistics/domain/reading_stats.dart';
import 'package:booknook/features/statistics/statistics_providers.dart';
import 'package:booknook/shared/models/book.dart';
import 'package:booknook/shared/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/test_database.dart';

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
  testWidgets('home shows a friendly empty state and the user name', (
    tester,
  ) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(
      buildApp(settings: {SettingKeys.profileName: 'Jii'}),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your nook is waiting'), findsOneWidget);
    expect(find.textContaining('Jii'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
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

    await tester.tap(navLabel('Statistics'));
    await tester.pumpAndSettle();
    expect(find.text('Stats will bloom here'), findsOneWidget);

    await tester.tap(navLabel('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Add your name'), findsOneWidget);

    await tester.tap(navLabel('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Your nook is waiting'), findsOneWidget);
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
