import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/network.dart';
import '../../../core/utils/app_dates.dart';
import '../../../core/utils/isbn.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/page_controls.dart';
import '../../search/domain/book_search_result.dart';
import '../../search/presentation/book_info_screen.dart';
import '../../search/presentation/book_result_tile.dart';
import '../../search/search_providers.dart';
import '../data/catalog_cache.dart';
import '../domain/free_ebook.dart';
import '../ebook_providers.dart';
import 'free_ebook_details_screen.dart';

/// Search box, a grid of free classics, and First / Back / Next / Last
/// paging (up to 10 pages). Used on Home and on the Free ebooks screen.
///
/// With [searchAllBooks] (Home), a search also finds any book on Google
/// Books and Open Library, each opening a page with its synopsis, and the
/// free classics matching the search are listed under them.
class FreeEbooksBrowser extends ConsumerStatefulWidget {
  const FreeEbooksBrowser({
    super.key,
    this.header,
    this.searchAllBooks = false,
  });

  /// Scrolls together with the grid, above the search box.
  final Widget? header;

  /// Whether searches also cover every book, not just free classics.
  final bool searchAllBooks;

  @override
  ConsumerState<FreeEbooksBrowser> createState() => _FreeEbooksBrowserState();
}

class _FreeEbooksBrowserState extends ConsumerState<FreeEbooksBrowser> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  String _query = '';
  int _page = 1;

  /// Popular pages already asked for ahead of time.
  final Set<int> _prefetched = {};

  /// Found books shown before "Show all".
  static const int _booksPreview = 6;
  bool _showAllBooks = false;

  bool get _searchingAll => widget.searchAllBooks && _query.isNotEmpty;

  /// ISBN searches only make sense for the book services: Project
  /// Gutenberg books have no ISBNs.
  bool get _skipFree {
    if (!_searchingAll) {
      return false;
    }
    final isbn = Isbn.normalize(_query);
    return Isbn.isValidIsbn13(isbn) || Isbn.isValidIsbn10(isbn);
  }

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
      _showAllBooks = false;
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
  /// is instant. Only one page ahead, to go easy on the free service.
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
    final AsyncValue<EbookCatalog>? catalog = _skipFree
        ? null
        : _query.isEmpty
        ? ref.watch(popularEbooksPageProvider(_page))
        : ref.watch(ebookSearchPageProvider((query: _query, page: _page)));
    final savedNote = catalog?.when<String?>(
      data: _savedNote,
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
                hintText: widget.searchAllBooks
                    ? 'Search any book by title, author or ISBN'
                    : 'Search free classics by title or author',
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
      if (_searchingAll) ...[
        _sectionTitle('All books', 'Tap a book to read its synopsis.'),
        ..._bookSlivers(),
        if (catalog != null)
          _sectionTitle(
            'Free to read',
            'Classics from Project Gutenberg you can read in the app.',
          ),
      ],
      if (catalog != null)
        ...catalog.when<List<Widget>>(
          loading: () => [const SliverToBoxAdapter(child: CatalogLoading())],
          error: (error, _) => [_message(Network.describe(error))],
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
              if (_searchingAll)
                'Book information from Google Books and Open Library.',
              if (catalog != null)
                'Free public-domain books from Project Gutenberg.',
              if (savedNote != null) savedNote,
            ].join('\n'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ),
    ];

    return CustomScrollView(controller: _scroll, slivers: slivers);
  }

  /// Says when an older saved list is shown (offline, or the catalog has
  /// not answered yet).
  String? _savedNote(EbookCatalog result) {
    final savedAt = result.savedAt;
    if (savedAt == null || CatalogCache.isFresh(savedAt, DateTime.now())) {
      return null;
    }
    return 'Showing the list saved on ${AppDates.formatDate(savedAt)}. '
        'It updates when the catalog answers.';
  }

  Widget _sectionTitle(String title, String subtitle) {
    final theme = Theme.of(context);
    return SliverToBoxAdapter(
      child: ContentFrame(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              Text(subtitle, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }

  /// Books from Google Books and Open Library matching the search.
  List<Widget> _bookSlivers() {
    final query = _query;
    void retry() => ref.invalidate(anyBookSearchProvider(query));
    return ref
        .watch(anyBookSearchProvider(query))
        .when<List<Widget>>(
          loading: () => [
            const SliverToBoxAdapter(
              child: SizedBox(
                height: 160,
                child: LoadingView(label: 'Searching books'),
              ),
            ),
          ],
          error: (error, _) => [
            _message(Network.describe(error), onRetry: retry),
          ],
          data: (outcome) => _bookResults(outcome, retry),
        );
  }

  List<Widget> _bookResults(SearchOutcome outcome, VoidCallback retry) {
    final theme = Theme.of(context);
    final error = outcome.error;
    if (outcome.results.isEmpty) {
      if (error != null) {
        return [_message(Network.describe(error), onRetry: retry)];
      }
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(
              'No books found. Try other words, the author\'s name or the '
              'ISBN.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ),
      ];
    }
    final visible = _showAllBooks
        ? outcome.results
        : outcome.results.take(_booksPreview).toList(growable: false);
    return [
      SliverList.builder(
        itemCount: visible.length,
        itemBuilder: (context, index) => ContentFrame(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: BookResultTile(
              result: visible[index],
              onTap: () => openBookInfo(context, visible[index]),
            ),
          ),
        ),
      ),
      if (outcome.results.length > visible.length)
        SliverToBoxAdapter(
          child: Center(
            child: TextButton.icon(
              onPressed: () => setState(() => _showAllBooks = true),
              icon: const Icon(Icons.expand_more_rounded),
              label: Text('Show all ${outcome.results.length} books'),
            ),
          ),
        ),
      if (outcome.failedSources.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Text(
              '${outcome.failedSources.map((s) => s.label).join(' and ')} '
              'didn\'t answer, so some books may be missing.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
    ];
  }

  Widget _message(String text, {VoidCallback? onRetry}) {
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
                  onPressed: onRetry ?? _retry,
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

  List<Widget> _results(EbookCatalog result) {
    final error = result.error;
    if (error != null) {
      return [_message(Network.describe(error))];
    }
    _prefetchNext(result);
    if (result.books.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Text(
              _searchingAll
                  ? 'No free edition. Free books here are older, '
                        'public-domain classics.'
                  : 'No free ebooks found. Project Gutenberg has older, '
                        'public-domain books: try a classic title or author, '
                        'like "Austen" or "Sherlock".',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ),
      ];
    }
    return [
      SliverLayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.crossAxisExtent.clamp(
            0.0,
            AppSpacing.maxContentWidth,
          );
          final columns = ((width - AppSpacing.lg * 2) / 120).floor().clamp(
            3,
            8,
          );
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
              itemCount: result.books.length,
              itemBuilder: (context, index) =>
                  FreeEbookTile(ebook: result.books[index]),
            ),
          );
        },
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

/// The spinner shown while the catalog loads. The free catalog service can
/// take half a minute to answer, so after a few seconds it says so.
class CatalogLoading extends StatefulWidget {
  const CatalogLoading({super.key});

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
          const LoadingView(label: 'Loading free classics'),
          const SizedBox(height: AppSpacing.md),
          AnimatedOpacity(
            opacity: _slow ? 1 : 0,
            duration: const Duration(milliseconds: 400),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Text(
                'The free Project Gutenberg catalog is slow to answer '
                'right now. Still loading…',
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
