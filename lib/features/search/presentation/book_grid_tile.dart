import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/book_cover.dart';
import '../domain/book_search_result.dart';
import 'book_info_screen.dart';

/// A found book in a grid: cover, title, author and readers' rating.
/// Tapping opens the book's page. Free classics carry a "Free" label.
class BookGridTile extends StatelessWidget {
  const BookGridTile({super.key, required this.result});

  final BookSearchResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final average = result.averageRating;
    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          onTap: () => openBookInfo(context, result),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  NetworkCover(
                    url: result.coverUrl,
                    title: result.title,
                    author: result.authorLine,
                    width: constraints.maxWidth,
                  ),
                  if (result.gutenbergId != null)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: _Badge(
                        child: Text(
                          'Free',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                    ),
                  if (average != null)
                    Positioned(
                      bottom: 6,
                      left: 6,
                      child: _Badge(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 13,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              average.toStringAsFixed(1),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                result.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: AppColors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (result.authors.isNotEmpty)
                Text(
                  result.authorLine,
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

/// A small white label on top of a cover.
class _Badge extends StatelessWidget {
  const _Badge({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: child,
    );
  }
}
