import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/navigation.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/models/reading_status.dart';
import '../../../shared/widgets/common.dart';
import '../domain/library_query.dart';
import '../library_providers.dart';
import 'library_sheets.dart';
import 'library_views.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      ref.read(libraryQueryProvider.notifier).setSearch(value);
    });
    setState(() {});
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    ref.read(libraryQueryProvider.notifier).setSearch('');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(libraryQueryProvider);
    final viewMode = ref.watch(libraryViewModeProvider);
    final books = ref.watch(libraryBooksProvider);
    final queryController = ref.read(libraryQueryProvider.notifier);

    // Keep the search box in step when another screen resets the query.
    ref.listen(libraryQueryProvider.select((q) => q.search), (previous, next) {
      final typing = _debounce?.isActive ?? false;
      if (!typing && next != _search.text) {
        _search.text = next;
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(query.archived ? 'Archived books' : 'Library'),
        leading: query.archived
            ? IconButton(
                tooltip: 'Back to library',
                onPressed: () => queryController.setArchived(false),
                icon: const Icon(Icons.arrow_back_rounded),
              )
            : null,
        actions: [
          IconButton(
            tooltip: viewMode == LibraryViewMode.grid
                ? 'Show as list'
                : 'Show as bookshelf',
            onPressed: () =>
                ref.read(libraryViewModeProvider.notifier).toggle(),
            icon: Icon(
              viewMode == LibraryViewMode.grid
                  ? Icons.view_list_rounded
                  : Icons.grid_view_rounded,
            ),
          ),
          IconButton(
            tooltip: 'Sort: ${query.sort.label}',
            onPressed: () => showSortSheet(context),
            icon: const Icon(Icons.sort_rounded),
          ),
          IconButton(
            tooltip: 'Filters',
            onPressed: () => showFilterSheet(context),
            icon: Badge(
              isLabelVisible: query.hasActiveFilters,
              label: Text('${query.activeFilterCount}'),
              backgroundColor: AppColors.primaryDark,
              child: const Icon(Icons.tune_rounded),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (value) {
              if (value == 'archived') {
                queryController.setArchived(!query.archived);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'archived',
                child: ListTile(
                  leading: Icon(
                    query.archived
                        ? Icons.local_library_outlined
                        : Icons.inventory_2_outlined,
                  ),
                  title: Text(
                    query.archived ? 'Back to library' : 'Archived books',
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          ContentFrame(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: TextField(
                controller: _search,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search title, author or ISBN',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: _clearSearch,
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
            ),
          ),
          ContentFrame(child: _StatusFilterRow(query: query)),
          Expanded(
            child: books.when(
              skipLoadingOnReload: true,
              loading: () => const LoadingView(label: 'Loading your books'),
              error: (error, _) => ErrorView(
                message: 'Your library could not be loaded.',
                onRetry: () => ref.invalidate(libraryBooksProvider),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return _EmptyLibrary(query: query);
                }
                return Column(
                  children: [
                    ContentFrame(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg + AppSpacing.xs,
                        ),
                        child: Row(
                          children: [
                            Text(
                              list.length == 1
                                  ? '1 book'
                                  : '${list.length} books',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const Spacer(),
                            Text(
                              '${query.sort.label} '
                              '${query.descending ? '↓' : '↑'}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: viewMode == LibraryViewMode.grid
                          ? BookShelfGrid(books: list)
                          : BookListView(books: list),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusFilterRow extends ConsumerWidget {
  const _StatusFilterRow({required this.query});

  final LibraryQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(libraryQueryProvider.notifier);
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: FilterChip(
              label: const Text('All'),
              selected: query.statuses.isEmpty,
              showCheckmark: false,
              onSelected: (_) => controller.showOnlyStatus(null),
            ),
          ),
          for (final status in ReadingStatus.values)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: FilterChip(
                avatar: Icon(
                  status.icon,
                  size: 16,
                  color: AppColors.primaryDark,
                ),
                label: Text(status.shortLabel),
                selected: query.statuses.contains(status),
                showCheckmark: false,
                onSelected: (_) => controller.toggleStatus(status),
              ),
            ),
          if (query.favoritesOnly)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: InputChip(
                avatar: const Icon(
                  Icons.favorite_rounded,
                  size: 16,
                  color: AppColors.primary,
                ),
                label: const Text('Favorites'),
                onDeleted: () => controller.applyFilters(
                  query.copyWith(favoritesOnly: false),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyLibrary extends ConsumerWidget {
  const _EmptyLibrary({required this.query});

  final LibraryQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (query.isSearching || query.hasActiveFilters) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No matching books',
        message: 'Try a different search or clear your filters.',
        action: OutlinedButton(
          onPressed: () =>
              ref.read(libraryQueryProvider.notifier).resetSearchAndFilters(),
          child: const Text('Clear search & filters'),
        ),
      );
    }
    if (query.archived) {
      return const EmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'No archived books',
        message:
            'Archive a book from its page to tidy it away without losing '
            'its history.',
      );
    }
    return EmptyState(
      icon: Icons.auto_stories_rounded,
      title: 'No books yet',
      message: 'Your shelves are ready. Add the first book to your nook.',
      action: FilledButton.icon(
        onPressed: () =>
            ref.read(currentTabProvider.notifier).select(AppTab.add),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add a book'),
      ),
    );
  }
}
