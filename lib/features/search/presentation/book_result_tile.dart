import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/common.dart';
import '../domain/book_search_result.dart';

/// A found book: cover, title, author, a few details and the start of its
/// synopsis. Tapping opens the book's page.
class BookResultTile extends StatelessWidget {
  const BookResultTile({super.key, required this.result, required this.onTap});

  final BookSearchResult result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = [
      if (result.publishedDate != null) result.publishedDate!,
      if (result.pageCount != null) '${result.pageCount} pages',
    ].join(' · ');
    final synopsis = result.description;
    final average = result.averageRating;
    final count = result.ratingsCount;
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
                if (average != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          [
                            average.toStringAsFixed(1),
                            if (count != null)
                              '${NumberFormat.decimalPattern().format(count)} '
                                  '${count == 1 ? 'rating' : 'ratings'}',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ],
                if (synopsis != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    synopsis.replaceAll('\n', ' '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(left: AppSpacing.xs, top: AppSpacing.xs),
            child: Icon(
              Icons.chevron_right_rounded,
              color: AppColors.primaryDark,
            ),
          ),
        ],
      ),
    );
  }
}
