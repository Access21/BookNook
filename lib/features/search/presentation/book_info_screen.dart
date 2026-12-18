import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/services/network.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/text_keys.dart';
import '../../../shared/models/book.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/common.dart';
import '../../ebooks/domain/free_ebook.dart';
import '../../ebooks/presentation/free_ebook_details_screen.dart';
import '../../library/presentation/book_dialogs.dart';
import '../domain/book_search_result.dart';
import '../domain/community_info.dart';
import '../search_providers.dart';
import 'online_add_flow.dart';

/// Opens the page of a book found online.
Future<void> openBookInfo(BuildContext context, BookSearchResult result) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => BookInfoScreen(result: result)),
  );
}

/// A found book's page: title, author and pages; readers' ratings with a
/// 5 to 1 star breakdown; your own rating and review; the description and
/// synopsis; and the book's details.
class BookInfoScreen extends ConsumerStatefulWidget {
  const BookInfoScreen({super.key, required this.result});

  final BookSearchResult result;

  @override
  ConsumerState<BookInfoScreen> createState() => _BookInfoScreenState();
}

class _BookInfoScreenState extends ConsumerState<BookInfoScreen> {
  static const int maxReviewLength = 2000;

  final _review = TextEditingController();
  bool _reviewLoaded = false;
  bool _reviewDirty = false;
  bool _saving = false;

  /// A rating tapped but not saved yet, so the stars change at once.
  int? _pendingRating;
  bool _hasPendingRating = false;

  BookSearchResult get result => widget.result;

  @override
  void initState() {
    super.initState();
    // Put the saved review in the box once the library copy is found.
    ref.listenManual<AsyncValue<Book?>>(
      libraryMatchProvider(bookMatchKey(result)),
      (previous, next) {
        final book = next.when<Book?>(
          data: (book) => book,
          loading: () => null,
          error: (_, _) => null,
        );
        if (book != null && !_reviewLoaded && !_reviewDirty) {
          _review.text = book.review ?? '';
          _reviewLoaded = true;
        }
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _review.dispose();
    super.dispose();
  }

  Future<void> _rate(int? rating) async {
    setState(() {
      _pendingRating = rating;
      _hasPendingRating = true;
      _saving = true;
    });
    try {
      await ref.read(foundBookActionsProvider.notifier).rate(result, rating);
    } on Object catch (error) {
      if (mounted) {
        showMessage(context, Network.describe(error));
      }
    } finally {
      if (mounted) {
        setState(() {
          _hasPendingRating = false;
          _saving = false;
        });
      }
    }
  }

  Future<void> _saveReview() async {
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await ref
          .read(foundBookActionsProvider.notifier)
          .saveReview(result, _review.text);
      if (mounted) {
        setState(() {
          _reviewDirty = false;
          _reviewLoaded = true;
        });
        showMessage(context, 'Review saved');
      }
    } on Object catch (error) {
      if (mounted) {
        showMessage(context, Network.describe(error));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final community = ref.watch(communityInfoProvider(bookLookupKey(result)));
    final info = community.when<CommunityInfo?>(
      data: (info) => info,
      loading: () => null,
      error: (error, _) => CommunityInfo(error: error),
    );
    final match = ref.watch(libraryMatchProvider(bookMatchKey(result)));
    final inLibrary = match.when<Book?>(
      data: (book) => book,
      loading: () => null,
      error: (_, _) => null,
    );
    final myRating = _hasPendingRating ? _pendingRating : inLibrary?.rating;

    final description = result.description ?? info?.description;
    final synopsis = info?.synopsis;
    final freeId = result.gutenbergId;
    // Shown only when it adds something to the description.
    final String? shownSynopsis =
        synopsis != null &&
            (description == null || !_sameText(description, synopsis))
        ? synopsis
        : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Book')),
      body: ListView(
        padding: AppSpacing.screen,
        children: [
          ContentFrame(
            maxWidth: 820,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(result: result),
                const SizedBox(height: AppSpacing.xl),
                if (inLibrary != null)
                  SoftCard(
                    color: AppColors.softPink,
                    onTap: () => openBookDetails(context, inLibrary),
                    child: Row(
                      children: [
                        Icon(
                          inLibrary.status.icon,
                          color: AppColors.primaryDark,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            'In your library · ${inLibrary.status.label}',
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  )
                else
                  FilledButton.icon(
                    onPressed: match.isLoading || _saving
                        ? null
                        : () => addFromSearchResult(
                            context,
                            ref,
                            result.withSynopsis(synopsis),
                          ),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add to my library'),
                  ),

                if (freeId != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton.icon(
                    onPressed: () => openFreeEbookDetails(
                      context,
                      FreeEbook(
                        id: freeId,
                        title: result.title,
                        authors: result.authors,
                        coverUrl:
                            result.coverUrl ??
                            FreeEbook.gutenbergCoverUrl(freeId),
                        textUrl: FreeEbook.gutenbergTextUrl(freeId),
                      ),
                    ),
                    icon: const Icon(Icons.auto_stories_rounded),
                    label: const Text('Read free'),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'A free, public-domain edition from Project Gutenberg.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ],

                const SectionHeader(title: 'Ratings'),
                SoftCard(
                  child: _CommunityRatings(
                    loading: community.isLoading,
                    info: info,
                    result: result,
                    onRetry: () => ref.invalidate(
                      communityInfoProvider(bookLookupKey(result)),
                    ),
                  ),
                ),

                const SectionHeader(title: 'Your review'),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          StarRating(
                            rating: myRating,
                            size: 34,
                            onChanged: _saving ? null : _rate,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          if (myRating != null)
                            Text(
                              '$myRating.0',
                              style: theme.textTheme.titleMedium,
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextField(
                        controller: _review,
                        minLines: 3,
                        maxLines: 8,
                        maxLength: maxReviewLength,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) {
                          if (!_reviewDirty) {
                            setState(() => _reviewDirty = true);
                          }
                        },
                        decoration: const InputDecoration(
                          hintText:
                              'What did you think? Favourite moments, '
                              'quotes, feelings…',
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              inLibrary == null
                                  ? 'Rating or reviewing adds this book to '
                                        'your library.'
                                  : 'Saved with the book in your library.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          FilledButton.icon(
                            onPressed: _saving || !_reviewDirty
                                ? null
                                : _saveReview,
                            icon: const Icon(Icons.check_rounded),
                            label: const Text('Save review'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                if (description != null) ...[
                  const SectionHeader(title: 'Description'),
                  SoftCard(child: _LongText(description)),
                ],
                if (shownSynopsis != null) ...[
                  const SectionHeader(title: 'Synopsis'),
                  SoftCard(child: _LongText(shownSynopsis)),
                ],
                if (description == null && shownSynopsis == null) ...[
                  const SectionHeader(title: 'Synopsis'),
                  SoftCard(
                    child: Text(
                      community.isLoading
                          ? 'Looking for a synopsis…'
                          : 'No description or synopsis is available for '
                                'this book.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],

                if (_details(result).isNotEmpty) ...[
                  const SectionHeader(title: 'Details'),
                  SoftCard(
                    child: Column(
                      children: [
                        for (final (label, value) in _details(result))
                          _DetailRow(label: label, value: value),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                Text(
                  'Book information from ${result.source.label}. Ratings '
                  'and synopsis from Open Library, description from '
                  'Google Books.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Whether two texts are the same apart from spacing and punctuation.
  static bool _sameText(String a, String b) {
    String start(String text) {
      final key = comparisonKey(text);
      return key.length > 120 ? key.substring(0, 120) : key;
    }

    return start(a) == start(b);
  }

  static List<(String, String)> _details(BookSearchResult result) => [
    if (result.pageCount != null) ('Pages', '${result.pageCount}'),
    if (result.publishedDate != null) ('Published', result.publishedDate!),
    if (result.publisher != null) ('Publisher', result.publisher!),
    if (result.language != null) ('Language', result.language!),
    if (result.genre != null) ('Genre', result.genre!),
    if (result.isbn13 != null) ('ISBN-13', result.isbn13!),
    if (result.isbn10 != null) ('ISBN-10', result.isbn10!),
  ];
}

/// Readers' average rating, how many rated it, and a bar for each star
/// value from 5 down to 1.
class _CommunityRatings extends StatelessWidget {
  const _CommunityRatings({
    required this.loading,
    required this.info,
    required this.result,
    required this.onRetry,
  });

  final bool loading;
  final CommunityInfo? info;
  final BookSearchResult result;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final number = NumberFormat.decimalPattern();
    final ratings = info?.ratings;
    if (ratings != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                ratings.average.toStringAsFixed(2),
                style: theme.textTheme.displaySmall?.copyWith(
                  color: AppColors.text,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StarRating(rating: ratings.average.round(), size: 24),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'based on ${number.format(ratings.total)} '
                      '${ratings.total == 1 ? 'rating' : 'ratings'}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          for (var stars = 5; stars >= 1; stars--)
            _StarBar(
              stars: stars,
              share: ratings.shareOf(stars),
              count: ratings.countFor(stars),
            ),
          const SizedBox(height: AppSpacing.xs),
          Text('From Open Library readers.', style: theme.textTheme.bodySmall),
        ],
      );
    }
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Center(
          child: SizedBox.square(
            dimension: 28,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
        ),
      );
    }
    // No Open Library ratings: fall back to the search service's average.
    final average = result.averageRating;
    if (average != null) {
      final count = result.ratingsCount;
      return Row(
        children: [
          Text(
            average.toStringAsFixed(2),
            style: theme.textTheme.displaySmall?.copyWith(
              color: AppColors.text,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StarRating(rating: average.round(), size: 24),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  count == null
                      ? 'Average from ${result.source.label}'
                      : 'based on ${number.format(count)} '
                            '${result.source.label} '
                            '${count == 1 ? 'rating' : 'ratings'}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.primaryDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }
    final error = info?.error;
    if (error != null) {
      return Column(
        children: [
          Text(
            'Ratings couldn\'t be loaded. ${Network.describe(error)}',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      );
    }
    return Text(
      'No ratings yet. Be the first: rate it below.',
      style: theme.textTheme.bodyMedium?.copyWith(
        color: AppColors.textSecondary,
      ),
    );
  }
}

/// One row of the breakdown: "5 ★", a bar, and how many gave that rating.
class _StarBar extends StatelessWidget {
  const _StarBar({
    required this.stars,
    required this.share,
    required this.count,
  });

  final int stars;
  final double share;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = (share * 100).round();
    return Semantics(
      label: '$stars stars: $count ratings, $percent percent',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          children: [
            SizedBox(
              width: 36,
              child: Text('$stars ★', style: theme.textTheme.bodyMedium),
            ),
            Expanded(child: PinkProgressBar(value: share, height: 10)),
            SizedBox(
              width: 92,
              child: Text(
                '$percent% (${NumberFormat.compact().format(count)})',
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Long text that starts folded and opens with "Show more".
class _LongText extends StatefulWidget {
  const _LongText(this.text);

  final String text;

  @override
  State<_LongText> createState() => _LongTextState();
}

class _LongTextState extends State<_LongText> {
  static const int foldedLines = 6;
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: foldedLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final long = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: style,
              maxLines: _open || !long ? null : foldedLines,
              overflow: _open || !long ? null : TextOverflow.ellipsis,
            ),
            if (long)
              TextButton(
                onPressed: () => setState(() => _open = !_open),
                child: Text(_open ? 'Show less' : 'Show more'),
              ),
          ],
        );
      },
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(child: SelectableText(value)),
        ],
      ),
    );
  }
}

/// Cover, title, author, pages · year, and genre and language labels.
class _Header extends StatelessWidget {
  const _Header({required this.result});

  final BookSearchResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final facts = [
      if (result.pageCount != null) '${result.pageCount} pages',
      if (result.publishedDate != null) result.publishedDate!,
    ].join(' · ');
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(result.title, style: theme.textTheme.headlineSmall),
        if (result.authors.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            result.authorLine,
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppColors.primaryDark,
            ),
          ),
        ],
        if (facts.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            facts,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
        if (result.genre != null || result.language != null) ...[
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (result.genre != null)
                PillLabel(label: result.genre!, icon: Icons.sell_outlined),
              if (result.language != null)
                PillLabel(
                  label: result.language!,
                  icon: Icons.translate_rounded,
                  background: AppColors.background,
                ),
            ],
          ),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 520;
        final cover = NetworkCover(
          url: result.coverUrl,
          title: result.title,
          author: result.authorLine,
          width: wide ? 170 : 130,
        );
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cover,
              const SizedBox(width: AppSpacing.xl),
              Expanded(child: info),
            ],
          );
        }
        return Column(
          children: [
            cover,
            const SizedBox(height: AppSpacing.lg),
            SizedBox(width: double.infinity, child: info),
          ],
        );
      },
    );
  }
}
