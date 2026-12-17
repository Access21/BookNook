import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/network.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/common.dart';
import '../data/book_search_service.dart';
import '../domain/book_search_result.dart';
import 'online_add_flow.dart';

/// Search Google Books and Open Library, then add a result to the library.
class BookSearchScreen extends ConsumerStatefulWidget {
  const BookSearchScreen({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  ConsumerState<BookSearchScreen> createState() => _BookSearchScreenState();
}

class _BookSearchScreenState extends ConsumerState<BookSearchScreen> {
  late final TextEditingController _query = TextEditingController(
    text: widget.initialQuery ?? '',
  );
  SearchOutcome? _outcome;
  bool _loading = false;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    if ((widget.initialQuery ?? '').trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _search());
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _query.text.trim();
    if (query.isEmpty) {
      return;
    }
    FocusScope.of(context).unfocus();
    final requestId = ++_requestId;
    setState(() => _loading = true);
    SearchOutcome outcome;
    try {
      outcome = await ref.read(bookSearchServiceProvider).search(query);
    } on Object catch (error) {
      outcome = SearchOutcome(results: const [], error: error);
    }
    // Ignore answers to searches that were replaced by a newer one.
    if (!mounted || requestId != _requestId) {
      return;
    }
    setState(() {
      _loading = false;
      _outcome = outcome;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search online')),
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
                autofocus: widget.initialQuery == null,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  hintText: 'Title, author or ISBN',
                  prefixIcon: const Icon(Icons.travel_explore_rounded),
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
      return const LoadingView(label: 'Searching');
    }
    final outcome = _outcome;
    if (outcome == null) {
      return const EmptyState(
        icon: Icons.travel_explore_rounded,
        title: 'Find any book',
        message:
            'Search Google Books and Open Library. The details and cover '
            'are filled in for you, and you can change anything before '
            'saving.',
      );
    }
    final error = outcome.error;
    if (outcome.results.isEmpty && error != null) {
      return ErrorView(message: Network.describe(error), onRetry: _search);
    }
    if (outcome.results.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No books found',
        message: 'Try different words, the author\'s name, or the ISBN.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      itemCount: outcome.results.length + 1,
      itemBuilder: (context, index) {
        if (index == outcome.results.length) {
          return Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: Text(
              outcome.failedSources.isEmpty
                  ? 'Results from Google Books and Open Library.'
                  : '${outcome.failedSources.map((s) => s.label).join(' and ')} '
                        'didn\'t answer, so some books may be missing.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          );
        }
        final result = outcome.results[index];
        return ContentFrame(
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: _ResultTile(
              result: result,
              onTap: () => addFromSearchResult(context, ref, result),
            ),
          ),
        );
      },
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.result, required this.onTap});

  final BookSearchResult result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = [
      if (result.publishedDate != null) result.publishedDate!,
      if (result.pageCount != null) '${result.pageCount} pages',
      if (result.language != null) result.language!,
    ].join(' · ');
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NetworkCover(
            url: result.coverUrl,
            title: result.title,
            author: result.authorLine,
            width: 56,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
                if (result.authors.isNotEmpty)
                  Text(
                    result.authorLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(details, style: theme.textTheme.bodySmall),
                ],
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    PillLabel(
                      label: result.source.label,
                      icon: Icons.public_rounded,
                      background: AppColors.background,
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.add_circle_outline_rounded,
                      color: AppColors.primaryDark,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
