import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/navigation.dart';
import '../../../core/constants/app_info.dart';
import '../../../core/constants/motivational_messages.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/app_dates.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/reading_status.dart';
import '../../../shared/widgets/app_logo.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/charts.dart';
import '../../../shared/widgets/common.dart';
import '../../ebooks/presentation/ebook_widgets.dart';
import '../../ebooks/presentation/free_ebooks_browser.dart';
import '../../library/domain/book_rules.dart';
import '../../library/library_providers.dart';
import '../../library/presentation/book_dialogs.dart';
import '../../library/presentation/progress_sheet.dart';
import '../../settings/settings_providers.dart';
import '../../statistics/domain/reading_stats.dart';
import '../../statistics/statistics_providers.dart';

/// Which part of Home is showing.
enum HomeView { freeClassics, myReading }

class HomeViewController extends Notifier<HomeView> {
  @override
  HomeView build() => HomeView.freeClassics;

  void select(HomeView view) => state = view;
}

final homeViewProvider = NotifierProvider<HomeViewController, HomeView>(
  HomeViewController.new,
);

/// Home: browse free classics (the default) or see your own reading
/// dashboard, built from real data only.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(homeViewProvider);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ContentFrame(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Greeting(),
                    const SizedBox(height: AppSpacing.md),
                    SegmentedButton<HomeView>(
                      segments: const [
                        ButtonSegment(
                          value: HomeView.freeClassics,
                          icon: Icon(Icons.local_library_outlined),
                          label: Text('Free classics'),
                        ),
                        ButtonSegment(
                          value: HomeView.myReading,
                          icon: Icon(Icons.favorite_border_rounded),
                          label: Text('My reading'),
                        ),
                      ],
                      selected: {view},
                      showSelectedIcon: false,
                      onSelectionChanged: (selection) => ref
                          .read(homeViewProvider.notifier)
                          .select(selection.first),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: view.index,
                children: const [
                  FreeEbooksBrowser(searchAllBooks: true),
                  _MyReading(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MyReading extends ConsumerWidget {
  const _MyReading();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(dashboardStatsProvider);
    return stats.when(
      skipLoadingOnReload: true,
      loading: () => const LoadingView(label: 'Loading your dashboard'),
      error: (error, _) => ErrorView(
        message: 'Your dashboard could not be loaded.',
        onRetry: () => ref.invalidate(dashboardStatsProvider),
      ),
      data: (data) => _Dashboard(stats: data),
    );
  }
}

class _Dashboard extends ConsumerWidget {
  const _Dashboard({required this.stats});

  final DashboardStats stats;

  void _openLibrary(WidgetRef ref, ReadingStatus? status) {
    ref.read(libraryQueryProvider.notifier).showOnlyStatus(status);
    ref.read(currentTabProvider.notifier).select(AppTab.library);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    return ListView(
      padding: AppSpacing.screen.copyWith(top: AppSpacing.sm),
      children: [
        ContentFrame(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MotivationCard(message: MotivationalMessages.forDay(now)),
              if (stats.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xl),
                  child: SoftCard(
                    child: EmptyState(
                      fillSpace: false,
                      icon: Icons.auto_stories_rounded,
                      title: 'Your nook is waiting',
                      message:
                          'Add your first book, or pick a free classic to '
                          'start your reading adventures.',
                      action: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          FilledButton.icon(
                            onPressed: () => ref
                                .read(currentTabProvider.notifier)
                                .select(AppTab.add),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Add a book'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => ref
                                .read(homeViewProvider.notifier)
                                .select(HomeView.freeClassics),
                            icon: const Icon(Icons.local_library_outlined),
                            label: const Text('Free classics'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (!stats.isEmpty) ...[
                SectionHeader(
                  title: 'Continue reading',
                  actionLabel: stats.currentlyReading.isEmpty
                      ? null
                      : 'See all',
                  onAction: () => _openLibrary(ref, ReadingStatus.reading),
                ),
                if (stats.currentlyReading.isEmpty)
                  SoftCard(
                    child: Row(
                      children: [
                        const Icon(
                          Icons.bookmark_border_rounded,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            stats.count(ReadingStatus.wantToRead) > 0
                                ? 'Nothing on the go. Pick your next read '
                                      'from your want-to-read list.'
                                : 'Nothing on the go right now.',
                          ),
                        ),
                        if (stats.count(ReadingStatus.wantToRead) > 0)
                          TextButton(
                            onPressed: () =>
                                _openLibrary(ref, ReadingStatus.wantToRead),
                            child: const Text('Browse'),
                          ),
                      ],
                    ),
                  )
                else
                  _ContinueReading(books: stats.currentlyReading),
                const YourEbooksSection(),
                const SectionHeader(title: 'Your library'),
                _StatusGrid(stats: stats, onTap: (s) => _openLibrary(ref, s)),
                const SectionHeader(title: 'Highlights'),
                ResponsiveGrid(
                  minTileWidth: 150,
                  children: [
                    StatTile(
                      icon: Icons.description_outlined,
                      label: 'Pages read',
                      value: _formatNumber(stats.pagesRead),
                    ),
                    StatTile(
                      icon: Icons.event_available_outlined,
                      label: 'Finished in ${AppDates.formatMonthYear(now)}',
                      value: '${stats.finishedThisMonth}',
                    ),
                    StatTile(
                      icon: Icons.emoji_events_outlined,
                      label: 'Finished in ${now.year}',
                      value: '${stats.finishedThisYear}',
                    ),
                  ],
                ),
                const SectionHeader(title: 'Books finished'),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Last 6 months',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      MiniBarChart(
                        data: [
                          for (final month in stats.monthlyFinished)
                            BarDatum(
                              label: AppDates.formatMonthShort(month.month),
                              value: month.count,
                              tooltip: AppDates.formatMonthYear(month.date),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (stats.recentlyAdded.isNotEmpty) ...[
                  SectionHeader(
                    title: 'Recently added',
                    actionLabel: 'Library',
                    onAction: () => _openLibrary(ref, null),
                  ),
                  _CoverStrip(books: stats.recentlyAdded),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  static String _formatNumber(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}

class _Greeting extends ConsumerWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 18
        ? 'Good afternoon'
        : 'Good evening';
    final name = ref
        .watch(profileNameProvider)
        .when(data: (value) => value, loading: () => '', error: (_, _) => '');
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name.isEmpty ? '$greeting!' : '$greeting, $name!',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 2),
              Text(
                '${AppInfo.name} ♡  ${AppInfo.tagline}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        const AppLogo(size: 48),
      ],
    );
  }
}

class _MotivationCard extends StatelessWidget {
  const _MotivationCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      color: AppColors.softPink,
      child: Row(
        children: [
          const Icon(Icons.format_quote_rounded, color: AppColors.primaryDark),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(fontStyle: FontStyle.italic),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContinueReading extends StatelessWidget {
  const _ContinueReading({required this.books});

  final List<Book> books;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 284,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: books.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
        itemBuilder: (context, index) {
          final book = books[index];
          return SizedBox(
            width: 128,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: () => openBookDetails(context, book),
                  child: BookCover(book: book, width: 128, height: 168),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                PinkProgressBar(value: BookRules.progress(book), height: 6),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      '${BookRules.progressPercent(book)}%',
                      style: theme.textTheme.labelMedium,
                    ),
                    const Spacer(),
                    SizedBox(
                      height: 32,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => showProgressSheet(context, book),
                        child: const Text('Update'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StatusGrid extends StatelessWidget {
  const _StatusGrid({required this.stats, required this.onTap});

  final DashboardStats stats;
  final void Function(ReadingStatus? status) onTap;

  @override
  Widget build(BuildContext context) {
    return ResponsiveGrid(
      minTileWidth: 105,
      spacing: AppSpacing.sm,
      children: [
        StatTile(
          icon: Icons.local_library_outlined,
          label: 'All books',
          value: '${stats.totalBooks}',
          onTap: () => onTap(null),
        ),
        for (final status in const [
          ReadingStatus.reading,
          ReadingStatus.completed,
          ReadingStatus.wantToRead,
          ReadingStatus.paused,
          ReadingStatus.abandoned,
        ])
          StatTile(
            icon: status.icon,
            label: status.shortLabel,
            value: '${stats.count(status)}',
            onTap: () => onTap(status),
          ),
      ],
    );
  }
}

class _CoverStrip extends StatelessWidget {
  const _CoverStrip({required this.books});

  final List<Book> books;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 150,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: books.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
        itemBuilder: (context, index) {
          final book = books[index];
          return Tooltip(
            message: book.title,
            child: GestureDetector(
              onTap: () => openBookDetails(context, book),
              child: BookCover(book: book, width: 96, height: 144),
            ),
          );
        },
      ),
    );
  }
}
