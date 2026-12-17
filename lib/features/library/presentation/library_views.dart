import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/reading_status.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/common.dart';
import '../domain/book_rules.dart';
import 'book_dialogs.dart';

/// Grid view styled as a cozy bookshelf: covers stand on pink shelves.
/// Rows are built lazily, so large libraries scroll smoothly.
class BookShelfGrid extends StatelessWidget {
  const BookShelfGrid({super.key, required this.books});

  final List<Book> books;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const horizontalPadding = AppSpacing.lg;
        const gap = AppSpacing.md;
        final width = math.min(
          constraints.maxWidth,
          AppSpacing.maxContentWidth,
        );
        // One spare pixel avoids sub-pixel overflow from rounding.
        final usable = width - horizontalPadding * 2 - AppSpacing.md * 2 - 1;
        final columns = math.max(3, (usable / 118).floor());
        final coverWidth = (usable - gap * (columns - 1)) / columns;
        final rows = (books.length / columns).ceil();

        return ListView.builder(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          itemCount: rows,
          itemBuilder: (context, row) {
            final start = row * columns;
            final end = math.min(start + columns, books.length);
            return ContentFrame(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                ),
                child: _Shelf(
                  books: books.sublist(start, end),
                  coverWidth: coverWidth,
                  gap: gap,
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Shelf extends StatelessWidget {
  const _Shelf({
    required this.books,
    required this.coverWidth,
    required this.gap,
  });

  final List<Book> books;
  final double coverWidth;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < books.length; i++) ...[
                  if (i > 0) SizedBox(width: gap),
                  _ShelfBook(book: books[i], width: coverWidth),
                ],
              ],
            ),
          ),
          Container(
            height: 12,
            decoration: BoxDecoration(
              color: AppColors.pastelPink,
              borderRadius: BorderRadius.circular(6),
              boxShadow: [
                BoxShadow(
                  color: AppColors.text.withValues(alpha: 0.12),
                  blurRadius: 6,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ShelfBook extends StatelessWidget {
  const _ShelfBook({required this.book, required this.width});

  final Book book;
  final double width;

  @override
  Widget build(BuildContext context) {
    final reading = book.status == ReadingStatus.reading;
    return Tooltip(
      message: book.author.isEmpty
          ? book.title
          : '${book.title} · ${book.author}',
      child: GestureDetector(
        onTap: () => openBookDetails(context, book),
        child: Stack(
          children: [
            BookCover(
              book: book,
              width: width,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(6),
                bottom: Radius.circular(2),
              ),
            ),
            if (book.isFavorite)
              Positioned(
                top: 4,
                right: 4,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.favorite_rounded,
                    size: 12,
                    color: AppColors.primary,
                  ),
                ),
              ),
            if (reading)
              Positioned(
                left: 4,
                right: 4,
                bottom: 4,
                child: PinkProgressBar(
                  value: BookRules.progress(book),
                  height: 5,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// List view with details for each book.
class BookListView extends StatelessWidget {
  const BookListView({super.key, required this.books});

  final List<Book> books;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      itemCount: books.length,
      itemBuilder: (context, index) => ContentFrame(
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: BookListTile(book: books[index]),
        ),
      ),
    );
  }
}

class BookListTile extends StatelessWidget {
  const BookListTile({super.key, required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = BookRules.progressPercent(book);
    return SoftCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: () => openBookDetails(context, book),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BookCover(book: book, width: 56),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    if (book.isFavorite)
                      const Padding(
                        padding: EdgeInsets.only(left: AppSpacing.xs),
                        child: Icon(
                          Icons.favorite_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                      ),
                  ],
                ),
                if (book.author.isNotEmpty)
                  Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PillLabel(
                      label: book.status.shortLabel,
                      icon: book.status.icon,
                    ),
                    PillLabel(
                      label: book.format.shortLabel,
                      icon: book.format.icon,
                      background: AppColors.background,
                    ),
                    if (book.rating != null)
                      StarRating(rating: book.rating, size: 16),
                  ],
                ),
                if (BookRules.hasLength(book) ||
                    book.status == ReadingStatus.completed) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: PinkProgressBar(
                          value: BookRules.progress(book),
                          height: 6,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text('$percent%', style: theme.textTheme.labelMedium),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
