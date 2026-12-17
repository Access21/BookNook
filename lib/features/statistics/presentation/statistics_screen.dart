import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/navigation.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/app_dates.dart';
import '../../../shared/models/book_format.dart';
import '../../../shared/models/reading_status.dart';
import '../../../shared/widgets/charts.dart';
import '../../../shared/widgets/common.dart';
import '../domain/reading_stats.dart';
import '../statistics_providers.dart';

/// Library statistics, computed from stored books. Session-based figures
/// (streaks, time read, heatmaps, date filters) arrive in Phase 3.
class StatisticsScreen extends ConsumerWidget {
  const StatisticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(statisticsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Statistics')),
      body: stats.when(
        skipLoadingOnReload: true,
        loading: () => const LoadingView(label: 'Crunching your numbers'),
        error: (error, _) => ErrorView(
          message: 'Your statistics could not be loaded.',
          onRetry: () => ref.invalidate(statisticsProvider),
        ),
        data: (data) {
          if (data.isEmpty) {
            return EmptyState(
              icon: Icons.insights_rounded,
              title: 'Stats will bloom here',
              message:
                  'Add books and track your reading to see your '
                  'statistics grow.',
              action: FilledButton.icon(
                onPressed: () =>
                    ref.read(currentTabProvider.notifier).select(AppTab.add),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add a book'),
              ),
            );
          }
          return _StatisticsBody(stats: data);
        },
      ),
    );
  }
}

class _StatisticsBody extends StatelessWidget {
  const _StatisticsBody({required this.stats});

  final LibraryStatistics stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rating = stats.averageRating;
    final duration = stats.averageDurationDays;

    return ListView(
      padding: AppSpacing.screen,
      children: [
        ContentFrame(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ResponsiveGrid(
                minTileWidth: 150,
                children: [
                  StatTile(
                    icon: Icons.local_library_outlined,
                    label: 'Books in library',
                    value: '${stats.totalBooks}',
                  ),
                  StatTile(
                    icon: Icons.check_circle_outline_rounded,
                    label: 'Completed',
                    value: '${stats.completed}',
                  ),
                  StatTile(
                    icon: Icons.auto_stories_rounded,
                    label: 'Currently reading',
                    value: '${stats.count(ReadingStatus.reading)}',
                  ),
                  StatTile(
                    icon: Icons.description_outlined,
                    label: 'Pages read',
                    value: '${stats.pagesRead}',
                  ),
                  StatTile(
                    icon: Icons.star_rounded,
                    label: rating == null
                        ? 'Average rating'
                        : 'Average of ${stats.ratedBooks} rated',
                    value: rating == null
                        ? '—'
                        : '${rating.toStringAsFixed(1)} ★',
                  ),
                  StatTile(
                    icon: Icons.timelapse_rounded,
                    label: 'Average time to finish',
                    value: duration == null
                        ? '—'
                        : AppDates.describeDays(duration.round()),
                  ),
                ],
              ),
              const SectionHeader(title: 'Books completed'),
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Last 12 months', style: theme.textTheme.bodySmall),
                    const SizedBox(height: AppSpacing.md),
                    MiniBarChart(
                      height: 170,
                      data: [
                        for (final month in stats.monthlyCompleted)
                          BarDatum(
                            label: AppDates.formatMonthShort(
                              month.month,
                            ).substring(0, 1),
                            value: month.count,
                            tooltip: AppDates.formatMonthYear(month.date),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              LayoutBuilder(
                builder: (context, constraints) {
                  final status = _StatusCard(stats: stats);
                  final formats = _FormatCard(stats: stats);
                  if (constraints.maxWidth >= 760) {
                    return Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xl),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: status),
                          const SizedBox(width: AppSpacing.lg),
                          Expanded(child: formats),
                        ],
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: AppSpacing.xl),
                      status,
                      const SizedBox(height: AppSpacing.lg),
                      formats,
                    ],
                  );
                },
              ),
              const SectionHeader(title: 'Top picks'),
              SoftCard(
                child: Column(
                  children: [
                    _RankRow(
                      icon: Icons.person_outline_rounded,
                      label: 'Most-read author',
                      ranked: stats.topAuthor,
                    ),
                    const Divider(height: AppSpacing.xl),
                    _RankRow(
                      icon: Icons.sell_outlined,
                      label: 'Most-read genre',
                      ranked: stats.topGenre,
                    ),
                    const Divider(height: AppSpacing.xl),
                    _SimpleRow(
                      icon: Icons.favorite_rounded,
                      label: 'Favorite books',
                      value: '${stats.favoriteCount}',
                    ),
                  ],
                ),
              ),
              if (stats.yearlyCompleted.isNotEmpty) ...[
                const SectionHeader(title: 'By year'),
                SoftCard(
                  child: Column(
                    children: [
                      for (final year in stats.yearlyCompleted)
                        _SimpleRow(
                          icon: Icons.calendar_month_outlined,
                          label: '${year.year}',
                          value:
                              '${year.count} book${year.count == 1 ? '' : 's'}',
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.stats});

  final LibraryStatistics stats;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Reading status',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.lg),
          DonutChart(
            centerValue: '${stats.totalBooks}',
            centerLabel: stats.totalBooks == 1 ? 'book' : 'books',
            segments: [
              for (var i = 0; i < ReadingStatus.values.length; i++)
                DonutSegment(
                  label: ReadingStatus.values[i].shortLabel,
                  value: stats.count(ReadingStatus.values[i]),
                  color:
                      AppColors.chartSeries[i % AppColors.chartSeries.length],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FormatCard extends StatelessWidget {
  const _FormatCard({required this.stats});

  final LibraryStatistics stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = stats.totalBooks;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Formats', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.md),
          for (final format in BookFormat.values) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Icon(format.icon, size: 20, color: AppColors.primary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(format.label)),
                Text(
                  '${stats.formatCounts[format] ?? 0}'
                  '${total == 0 ? '' : ' · ${((stats.formatCounts[format] ?? 0) * 100 / total).round()}%'}',
                  style: theme.textTheme.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            PinkProgressBar(
              value: total == 0 ? 0 : (stats.formatCounts[format] ?? 0) / total,
            ),
          ],
        ],
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({
    required this.icon,
    required this.label,
    required this.ranked,
  });

  final IconData icon;
  final String label;
  final RankedName? ranked;

  @override
  Widget build(BuildContext context) {
    final value = ranked;
    return _SimpleRow(
      icon: icon,
      label: label,
      value: value == null
          ? 'Finish a book to see this'
          : '${value.name} (${value.count})',
    );
  }
}

class _SimpleRow extends StatelessWidget {
  const _SimpleRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          const SizedBox(width: AppSpacing.md),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
          ),
        ],
      ),
    );
  }
}
