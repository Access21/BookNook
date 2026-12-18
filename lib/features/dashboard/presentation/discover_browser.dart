import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/network.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/isbn.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/page_controls.dart';
import '../../ebooks/domain/free_ebook.dart';
import '../../ebooks/ebook_providers.dart';
import '../../ebooks/presentation/free_ebooks_browser.dart';
import '../../ebooks/presentation/free_ebooks_screen.dart';
import '../../search/domain/book_search_result.dart';
import '../../search/presentation/book_grid_tile.dart';
import '../../search/presentation/book_info_screen.dart';
import '../../search/presentation/book_result_tile.dart';
import '../../search/search_providers.dart';

/// Home's Discover view: a search box for any book and, without a search,
/// the books trending on Open Library this month with First / Back / Next
/// / Last paging (10 pages). Any book opens a page with its ratings,
/// description and synopsis.
class DiscoverBrowser extends ConsumerStatefulWidget {
  const DiscoverBrowser({super.key});

  @override
  ConsumerState<DiscoverBrowser> createState() => _DiscoverBrowserState();
}

class _DiscoverBrowserState extends ConsumerState<DiscoverBrowser> {
  /// Found books shown before "Show all".
  static const int booksPreview = 6;

  /// Free classics shown under a search before "See all".
  static const int freePreview = 6;

  final _search = TextEditingController();
  final _scroll = ScrollController();
  String _query = '';
  int _page = 1;
  bool _showAllBooks = false;

  /// Trending pages already asked for ahead of time.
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
      _showAllBooks = false;
    });
    _toTop();
  }

  void _clear() {
    _search.clear();
    FocusScope.of(context).unfocus();
    setState(() => _query = '');
  }

  void _goTo(int page) {
    setState(() => _page = page);
    _toTop();
  }

  void _toTop() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  /// Quietly loads the next trending page while this one is read, so Next
  /// is instant.
  void _prefetchNext(TrendingPage result) {
    final next = result.page + 1;
    if (result.failed || next > result.pageCount || !_prefetched.add(next)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(trendingBooksPageProvider(next));
      }
    });
  }

  bool get _isIsbnSearch {
    final isbn = Isbn.normalize(_query);
    return Isbn.isValidIsbn13(isbn) || Isbn.isValidIsbn10(isbn);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final slivers = <Widget>[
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
                hintText: 'Search any book by title, author or ISBN',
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
          child: Column(
            children: [
              Text(
                _query.isEmpty ? 'Most popular' : 'Results for "$_query"',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              if (_query.isEmpty)
                Text(
                  'Trending with Open Library readers this month',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ),
      if (_query.isEmpty) ..._trendingSlivers() else ..._searchSlivers(),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Text(
            'Book information from Open Library and Google Books. Free '
            'books from Project Gutenberg.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ),
    ];
    return CustomScrollView(controller: _scroll, slivers: slivers);
  }

  // Most popular ------------------------------------------------------------

  List<Widget> _trendingSlivers() {
    final page = _page;
    void retry() => ref.invalidate(trendingBooksPageProvider(page));
    return ref
        .watch(trendingBooksPageProvider(page))
        .when<List<Widget>>(
          loading: () => [
            const SliverToBoxAdapter(
              child: CatalogLoading(label: 'Loading popular books'),
            ),
          ],
          error: (error, _) => [
            CatalogMessage(text: Network.describe(error), onRetry: retry),
          ],
          data: (result) {
            final error = result.error;
            if (error != null) {
              return [
                CatalogMessage(text: Network.describe(error), onRetry: retry),
              ];
            }
            _prefetchNext(result);
            final note = savedListNote(result.savedAt);
            return [
              if (result.books.isEmpty)
                _note('No more popular books on this page. Try page 1.')
              else
                CoverGrid(
                  itemCount: result.books.length,
                  itemBuilder: (context, index) =>
                      BookGridTile(result: result.books[index]),
                ),
              SliverToBoxAdapter(
                child: PageControls(
                  page: result.page,
                  pageCount: result.pageCount,
                  onPageChanged: _goTo,
                ),
              ),
              if (note != null) _note(note),
            ];
          },
        );
  }

  // Search -----------------------------------------------------------------

  List<Widget> _searchSlivers() {
    final query = _query;
    void retry() => ref.invalidate(anyBookSearchProvider(query));
    return [
      _sectionTitle('All books', 'Tap a book for its ratings and synopsis.'),
      ...ref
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
              CatalogMessage(text: Network.describe(error), onRetry: retry),
            ],
            data: (outcome) => _bookResults(outcome, retry),
          ),
      if (!_isIsbnSearch) ..._freeSlivers(query),
    ];
  }

  List<Widget> _bookResults(SearchOutcome outcome, VoidCallback retry) {
    final error = outcome.error;
    if (outcome.results.isEmpty) {
      if (error != null) {
        return [CatalogMessage(text: Network.describe(error), onRetry: retry)];
      }
      return [
        _note(
          'No books found. Try other words, the author\'s name or the '
          'ISBN.',
        ),
      ];
    }
    final visible = _showAllBooks
        ? outcome.results
        : outcome.results.take(booksPreview).toList(growable: false);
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
        _note(
          '${outcome.failedSources.map((s) => s.label).join(' and ')} '
          'didn\'t answer, so some books may be missing.',
        ),
    ];
  }

  /// Free classics matching the search: a few covers and a link to all.
  List<Widget> _freeSlivers(String query) {
    final catalog = ref.watch(ebookSearchPageProvider((query: query, page: 1)));
    final books = catalog.when<List<FreeEbook>>(
      data: (result) => result.books,
      loading: () => const [],
      error: (_, _) => const [],
    );
    if (books.isEmpty) {
      // Nothing free (or still looking): no section, nothing to wait for.
      return const [];
    }
    return [
      _sectionTitle(
        'Free to read',
        'Public-domain classics you can read in BookNook.',
      ),
      CoverGrid(
        itemCount: books.length.clamp(0, freePreview),
        itemBuilder: (context, index) => FreeEbookTile(ebook: books[index]),
      ),
      SliverToBoxAdapter(
        child: Center(
          child: TextButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FreeEbooksScreen(initialQuery: query),
              ),
            ),
            icon: const Icon(Icons.chevron_right_rounded),
            label: const Text('See all free results'),
          ),
        ),
      ),
    ];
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

  Widget _note(String text) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    );
  }
}
