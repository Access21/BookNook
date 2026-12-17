import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/network.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/common.dart';
import '../domain/free_ebook.dart';
import '../ebook_providers.dart';
import 'free_ebook_sheet.dart';

/// Browse and search Project Gutenberg's free, public-domain classics.
class FreeEbooksScreen extends ConsumerStatefulWidget {
  const FreeEbooksScreen({super.key});

  @override
  ConsumerState<FreeEbooksScreen> createState() => _FreeEbooksScreenState();
}

class _FreeEbooksScreenState extends ConsumerState<FreeEbooksScreen> {
  final _query = TextEditingController();
  String _activeQuery = '';
  EbookCatalog? _results;
  bool _loading = false;
  int _requestId = 0;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _query.text.trim();
    FocusScope.of(context).unfocus();
    if (query.isEmpty) {
      setState(() {
        _activeQuery = '';
        _results = null;
      });
      return;
    }
    final requestId = ++_requestId;
    setState(() {
      _activeQuery = query;
      _loading = true;
    });
    EbookCatalog results;
    try {
      results = EbookCatalog(
        books: await ref.read(gutendexApiProvider).search(query),
      );
    } on Object catch (error) {
      results = EbookCatalog(error: error);
    }
    if (!mounted || requestId != _requestId) {
      return;
    }
    setState(() {
      _loading = false;
      _results = results;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Free ebooks')),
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
                controller: _query,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  hintText: 'Search free classics by title or author',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    tooltip: 'Search',
                    onPressed: _search,
                    icon: const Icon(Icons.arrow_forward_rounded),
                  ),
                ),
              ),
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const LoadingView(label: 'Searching free ebooks');
    }
    if (_activeQuery.isEmpty) {
      final popular = ref.watch(popularEbooksProvider);
      return popular.when(
        skipLoadingOnReload: true,
        loading: () => const LoadingView(label: 'Loading free classics'),
        error: (error, _) => ErrorView(
          message: Network.describe(error),
          onRetry: () => ref.invalidate(popularEbooksProvider),
        ),
        data: (catalog) => _grid(
          catalog,
          heading: 'Most popular',
          onRetry: () => ref.invalidate(popularEbooksProvider),
        ),
      );
    }
    final results = _results;
    if (results == null) {
      return const SizedBox.shrink();
    }
    return _grid(
      results,
      heading: 'Results for "$_activeQuery"',
      onRetry: _search,
    );
  }

  Widget _grid(
    EbookCatalog catalog, {
    required String heading,
    required VoidCallback onRetry,
  }) {
    final error = catalog.error;
    if (error != null) {
      return ErrorView(message: Network.describe(error), onRetry: onRetry);
    }
    if (catalog.books.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No free ebooks found',
        message:
            'Project Gutenberg has older, public-domain books. Try a '
            'classic title or author, like "Austen" or "Sherlock".',
      );
    }
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(
          0.0,
          AppSpacing.maxContentWidth,
        );
        final columns = ((width - AppSpacing.lg * 2) / 120).floor().clamp(3, 8);
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: ContentFrame(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: Text(heading, style: theme.textTheme.titleMedium),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: AppSpacing.md,
                  mainAxisSpacing: AppSpacing.lg,
                  childAspectRatio: 0.48,
                ),
                itemCount: catalog.books.length,
                itemBuilder: (context, index) =>
                    _EbookTile(ebook: catalog.books[index]),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                child: Text(
                  'Free public-domain books from Project Gutenberg.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _EbookTile extends StatelessWidget {
  const _EbookTile({required this.ebook});

  final FreeEbook ebook;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          onTap: () => showFreeEbookSheet(context, ebook),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NetworkCover(
                url: ebook.coverUrl,
                title: ebook.title,
                author: ebook.authorLine,
                width: width,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                ebook.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                ebook.authorLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall,
              ),
            ],
          ),
        );
      },
    );
  }
}
