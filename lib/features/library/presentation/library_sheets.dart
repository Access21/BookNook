import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/models/book_format.dart';
import '../../../shared/models/reading_status.dart';
import '../domain/library_query.dart';
import '../library_providers.dart';

/// Sort options. Tapping the active option flips the direction.
Future<void> showSortSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (context) => const _SortSheet(),
  );
}

/// Filters by status, format, genre, rating and favorites.
Future<void> showFilterSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => const _FilterSheet(),
  );
}

class _SortSheet extends ConsumerWidget {
  const _SortSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(libraryQueryProvider);
    final controller = ref.read(libraryQueryProvider.notifier);
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Sort by', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            for (final sort in LibrarySort.values)
              ListTile(
                title: Text(sort.label),
                selected: query.sort == sort,
                trailing: query.sort == sort
                    ? Icon(
                        query.descending
                            ? Icons.arrow_downward_rounded
                            : Icons.arrow_upward_rounded,
                        color: AppColors.primaryDark,
                        semanticLabel: query.descending
                            ? 'Descending'
                            : 'Ascending',
                      )
                    : null,
                onTap: () => controller.setSort(sort),
              ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                'Tap the selected option again to reverse the order.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet();

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late LibraryQuery _draft;

  @override
  void initState() {
    super.initState();
    _draft = ref.read(libraryQueryProvider);
  }

  void _toggleStatus(ReadingStatus status) {
    final statuses = {..._draft.statuses};
    if (!statuses.remove(status)) {
      statuses.add(status);
    }
    setState(() => _draft = _draft.copyWith(statuses: statuses));
  }

  void _toggleFormat(BookFormat format) {
    final formats = {..._draft.formats};
    if (!formats.remove(format)) {
      formats.add(format);
    }
    setState(() => _draft = _draft.copyWith(formats: formats));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final genres = ref.watch(genresProvider);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
      child: Text(text, style: theme.textTheme.titleMedium),
    );

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Filters', style: theme.textTheme.titleLarge),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading('Reading status'),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        for (final status in ReadingStatus.values)
                          FilterChip(
                            label: Text(status.shortLabel),
                            selected: _draft.statuses.contains(status),
                            onSelected: (_) => _toggleStatus(status),
                          ),
                      ],
                    ),
                    heading('Format'),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        for (final format in BookFormat.values)
                          FilterChip(
                            avatar: Icon(format.icon, size: 16),
                            label: Text(format.label),
                            selected: _draft.formats.contains(format),
                            onSelected: (_) => _toggleFormat(format),
                          ),
                      ],
                    ),
                    heading('Genre'),
                    genres.when(
                      skipLoadingOnReload: true,
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) =>
                          const Text('Genres could not be loaded.'),
                      data: (list) => list.isEmpty
                          ? Text(
                              'Add a genre to your books to filter by it.',
                              style: theme.textTheme.bodySmall,
                            )
                          : Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: [
                                ChoiceChip(
                                  label: const Text('Any'),
                                  selected: _draft.genre == null,
                                  onSelected: (_) => setState(
                                    () => _draft = _draft.copyWith(genre: null),
                                  ),
                                ),
                                for (final genre in list)
                                  ChoiceChip(
                                    label: Text(genre),
                                    selected:
                                        _draft.genre?.toLowerCase() ==
                                        genre.toLowerCase(),
                                    onSelected: (_) => setState(
                                      () => _draft = _draft.copyWith(
                                        genre: genre,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                    heading('Minimum rating'),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        ChoiceChip(
                          label: const Text('Any'),
                          selected: _draft.minRating == null,
                          onSelected: (_) => setState(
                            () => _draft = _draft.copyWith(minRating: null),
                          ),
                        ),
                        for (var stars = 1; stars <= 5; stars++)
                          ChoiceChip(
                            label: Text('$stars★${stars < 5 ? '+' : ''}'),
                            selected: _draft.minRating == stars,
                            onSelected: (_) => setState(
                              () => _draft = _draft.copyWith(minRating: stars),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Favorites only'),
                      secondary: const Icon(
                        Icons.favorite_rounded,
                        color: AppColors.primary,
                      ),
                      value: _draft.favoritesOnly,
                      onChanged: (value) => setState(
                        () => _draft = _draft.copyWith(favoritesOnly: value),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.md,
                AppSpacing.xl,
                AppSpacing.lg,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        ref.read(libraryQueryProvider.notifier).clearFilters();
                        Navigator.of(context).pop();
                      },
                      child: const Text('Reset'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        ref
                            .read(libraryQueryProvider.notifier)
                            .applyFilters(_draft);
                        Navigator.of(context).pop();
                      },
                      child: const Text('Show books'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
