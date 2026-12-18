import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/network.dart';
import '../../../core/utils/app_dates.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/page_controls.dart';
import '../data/catalog_cache.dart';
import '../domain/free_ebook.dart';
import '../ebook_providers.dart';
import 'free_ebook_details_screen.dart';

/// Search box, a grid of free classics, and First / Back / Next / Last
/// paging (up to 10 pages). Used on the Free ebooks screen.
class FreeEbooksBrowser extends ConsumerStatefulWidget {
  const FreeEbooksBrowser({super.key, this.header, this.initialQuery});

  /// Scrolls together with the grid, above the search box.
  final Widget? header;

  /// A search to start with, such as one carried over from Home.
  final String? initialQuery;

  @override
  ConsumerState<FreeEbooksBrowser> createState() => _FreeEbooksBrowserState();
}

class _FreeEbooksBrowserState extends ConsumerState<FreeEbooksBrowser> {
  late final _search = TextEditingController(
    text: widget.initialQuery?.trim() ?? '',
  );
  final _scroll = ScrollController();
  late String _query = widget.initialQuery?.trim() ?? '';
  int _page = 1;

  /// Popular pages already asked for ahead of time.
  final Set<int> _prefetched = {};

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    setState(() {
      _query = _search.text.trim();
      _page = 1;
    });
  }

  void _clear() {
    _search.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _query = '';
      _page = 1;
    });
  }

  void _goTo(int page) {
    setState(() => _page = page);
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  /// Quietly loads the next popular page while this one is read, so Next
  /// is instant. Only one page ahead.
  void _prefetchNext(EbookCatalog result) {
    final next = result.page + 1;
    if (_query.isNotEmpty ||
        result.failed ||
        next > result.pageCount ||
        !_prefetched.add(next)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(popularEbooksPageProvider(next));
      }
    });
  }

  void _retry() {
    if (_query.isEmpty) {
      ref.invalidate(popularEbooksPageProvider(_page));
    } else {
      ref.invalidate(ebookSearchPageProvider((query: _query, page: _page)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final catalog = _query.isEmpty
        ? ref.watch(popularEbooksPageProvider(_page))
        : ref.watch(ebookSearchPageProvider((query: _query, page: _page)));
    final savedNote = catalog.when<String?>(
      data: (result) => savedListNote(result.savedAt),
      loading: () => null,
      error: (_, _) => null,
    );

    final slivers = <Widget>[
      if (widget.header != null) SliverToBoxAdapter(child: widget.header),
      SliverToBoxAdapter(
        child: ContentFrame(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _submit(),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search free classics by title or author',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty && _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: _clear,
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: Text(
            _query.isEmpty ? 'Most popular' : 'Results for "$_query"',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
        ),
      ),
      ...catalog.when<List<Widget>>(
        loading: () => [const SliverToBoxAdapter(child: CatalogLoading())],
        error: (error, _) => [
          CatalogMessage(text: Network.describe(error), onRetry: _retry),
        ],
        data: (result) => _results(result),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Text(
            [
              'Free public-domain books from Project Gutenberg, found '
                  'through Open Library.',
              ?savedNote,
            ].join('\n'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ),
    ];

    return CustomScrollView(controller: _scroll, slivers: slivers);
  }

  List<Widget> _results(EbookCatalog result) {
    final error = result.error;
    if (error != null) {
      return [CatalogMessage(text: Network.describe(error), onRetry: _retry)];
    }
    _prefetchNext(result);
    if (result.books.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Text(
              'No free ebooks found. Project Gutenberg has older, '
              'public-domain books: try a classic title or author, like '
              '"Austen" or "Sherlock".',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ),
      ];
    }
    return [
      CoverGrid(
        itemCount: result.books.length,
        itemBuilder: (context, index) =>
            FreeEbookTile(ebook: result.books[index]),
      ),
      if (result.pageCount > 1)
        SliverToBoxAdapter(
          child: PageControls(
            page: result.page,
            pageCount: result.pageCount,
            onPageChanged: _goTo,
          ),
        ),
    ];
  }
}

/// Says when an older saved list is shown (offline, or the service has not
/// answered yet), or null when the list is fresh.
String? savedListNote(DateTime? savedAt) {
  if (savedAt == null || CatalogCache.isFresh(savedAt, DateTime.now())) {
    return null;
  }
  return 'Showing the list saved on ${AppDates.formatDate(savedAt)}. '
      'It updates when the service answers.';
}

/// A card with a message and a Try again button, as a sliver.
class CatalogMessage extends StatelessWidget {
  const CatalogMessage({super.key, required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: ContentFrame(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: SoftCard(
            child: Column(
              children: [
                const Icon(Icons.wifi_off_rounded, color: AppColors.primary),
                const SizedBox(height: AppSpacing.sm),
                Text(text, textAlign: TextAlign.center),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A responsive grid of book covers (3 to 8 across), as a sliver.
class CoverGrid extends StatelessWidget {
  const CoverGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
  });

  final int itemCount;
  final NullableIndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent.clamp(
          0.0,
          AppSpacing.maxContentWidth,
        );
        final columns = ((width - AppSpacing.lg * 2) / 120).floor().clamp(3, 8);
        final sidePadding =
            (constraints.crossAxisExtent - width) / 2 + AppSpacing.lg;
        return SliverPadding(
          padding: EdgeInsets.fromLTRB(sidePadding, 0, sidePadding, 0),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: AppSpacing.md,
              mainAxisSpacing: AppSpacing.lg,
              childAspectRatio: 0.45,
            ),
            itemCount: itemCount,
            itemBuilder: itemBuilder,
          ),
        );
      },
    );
  }
}

/// The spinner shown while a list of books loads. After a few seconds it
/// says the service is slow, so the wait doesn't look like a freeze.
class CatalogLoading extends StatefulWidget {
  const CatalogLoading({super.key, this.label = 'Loading free classics'});

  final String label;

  /// When the "still loading" note appears.
  static const Duration slowAfter = Duration(seconds: 6);

  @override
  State<CatalogLoading> createState() => _CatalogLoadingState();
}

class _CatalogLoadingState extends State<CatalogLoading> {
  Timer? _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(CatalogLoading.slowAfter, () {
      if (mounted) {
        setState(() => _slow = true);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 240,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          LoadingView(label: widget.label),
          const SizedBox(height: AppSpacing.md),
          AnimatedOpacity(
            opacity: _slow ? 1 : 0,
            duration: const Duration(milliseconds: 400),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Text(
                'The book service is slow to answer right now. Still '
                'loading…',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A cover with its title and author; tapping opens the book's page.
class FreeEbookTile extends ConsumerWidget {
  const FreeEbookTile({super.key, required this.ebook});

  final FreeEbook ebook;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final downloaded = ref
        .watch(downloadedEbookIdsProvider)
        .when(
          data: (ids) => ids.contains(ebook.sourceId),
          loading: () => false,
          error: (_, _) => false,
        );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          onTap: () => openFreeEbookDetails(context, ebook),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  NetworkCover(
                    url: ebook.coverUrl,
                    title: ebook.title,
                    author: ebook.authorLine,
                    width: width,
                  ),
                  if (downloaded)
                    const Positioned(
                      top: 6,
                      right: 6,
                      child: CircleAvatar(
                        radius: 12,
                        backgroundColor: AppColors.surface,
                        child: Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                ebook.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: AppColors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                ebook.authorLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
