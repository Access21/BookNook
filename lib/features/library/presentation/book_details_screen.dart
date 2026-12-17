import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/app_dates.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/reading_status.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/common.dart';
import '../../ebooks/presentation/ebook_widgets.dart';
import '../domain/book_rules.dart';
import '../library_providers.dart';
import 'book_dialogs.dart';
import 'edit_book_screen.dart';
import 'progress_sheet.dart';

class BookDetailsScreen extends ConsumerWidget {
  const BookDetailsScreen({super.key, required this.bookId});

  final int bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookAsync = ref.watch(bookByIdProvider(bookId));
    return bookAsync.when(
      skipLoadingOnReload: true,
      loading: () => Scaffold(appBar: AppBar(), body: const LoadingView()),
      error: (error, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorView(
          message: 'This book could not be loaded.',
          onRetry: () => ref.invalidate(bookByIdProvider(bookId)),
        ),
      ),
      data: (book) {
        if (book == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.menu_book_rounded,
              title: 'Book not found',
              message: 'This book is no longer in your library.',
            ),
          );
        }
        return _BookDetails(book: book);
      },
    );
  }
}

class _BookDetails extends ConsumerWidget {
  const _BookDetails({required this.book});

  final Book book;

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action, {
    String? success,
  }) async {
    try {
      await action();
      if (success != null && context.mounted) {
        showMessage(context, success);
      }
    } on BookValidationException catch (error) {
      if (context.mounted) {
        showMessage(context, error.errors.first);
      }
    } on Object {
      if (context.mounted) {
        showMessage(context, 'Something went wrong. Please try again.');
      }
    }
  }

  Future<void> _changeStatus(BuildContext context, WidgetRef ref) async {
    final status = await pickReadingStatus(context, book.status);
    if (status == null || status == book.status || !context.mounted) {
      return;
    }
    await _run(
      context,
      () => ref.read(bookActionsProvider.notifier).changeStatus(book, status),
      success: status == ReadingStatus.completed
          ? 'Finished "${book.title}". Lovely! ♡'
          : 'Moved to ${status.label}',
    );
  }

  Future<void> _archive(BuildContext context, WidgetRef ref) async {
    final actions = ref.read(bookActionsProvider.notifier);
    final archive = !book.isArchived;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await actions.setArchived(book, archive);
    } on Object {
      if (context.mounted) {
        showMessage(context, 'Couldn\'t update this book. Please try again.');
      }
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            archive
                ? 'Archived "${book.title}"'
                : 'Restored "${book.title}" to your library',
          ),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => actions.setArchived(book, !archive),
          ),
        ),
      );
    if (archive) {
      navigator.pop();
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmDeleteBook(context, book);
    if (!confirmed || !context.mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(bookActionsProvider.notifier).delete(book);
    } on Object {
      if (context.mounted) {
        showMessage(context, 'Couldn\'t delete this book. Please try again.');
      }
      return;
    }
    navigator.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Deleted "${book.title}"')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(bookActionsProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: book.isFavorite
                ? 'Remove from favorites'
                : 'Add to favorites',
            onPressed: () => _run(
              context,
              () => actions.setFavorite(book, !book.isFavorite),
            ),
            icon: Icon(
              book.isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: book.isFavorite ? AppColors.primary : null,
            ),
          ),
          IconButton(
            tooltip: 'Edit',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => EditBookScreen(book: book),
              ),
            ),
            icon: const Icon(Icons.edit_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (value) {
              if (value == 'archive') {
                _archive(context, ref);
              } else if (value == 'delete') {
                _delete(context, ref);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'archive',
                child: ListTile(
                  leading: Icon(
                    book.isArchived
                        ? Icons.unarchive_outlined
                        : Icons.archive_outlined,
                  ),
                  title: Text(book.isArchived ? 'Restore' : 'Archive'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.error,
                  ),
                  title: Text('Delete'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: AppSpacing.screen,
          children: [
            ContentFrame(
              maxWidth: 900,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (book.isArchived)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                      child: SoftCard(
                        color: AppColors.softPink,
                        child: Row(
                          children: [
                            const Icon(
                              Icons.inventory_2_outlined,
                              color: AppColors.primaryDark,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            const Expanded(
                              child: Text(
                                'This book is archived. It is hidden from '
                                'your library and statistics.',
                              ),
                            ),
                            TextButton(
                              onPressed: () => _archive(context, ref),
                              child: const Text('Restore'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  _Header(
                    book: book,
                    onStatusTap: () => _changeStatus(context, ref),
                    onRate: (rating) =>
                        _run(context, () => actions.setRating(book, rating)),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  EbookBookCard(book: book),
                  _ProgressCard(book: book),
                  const SizedBox(height: AppSpacing.lg),
                  _DatesCard(book: book),
                  const SizedBox(height: AppSpacing.lg),
                  _InfoCard(book: book),
                  if (book.description != null)
                    _TextCard(title: 'Description', text: book.description!),
                  if (book.review != null)
                    _TextCard(title: 'My review', text: book.review!),
                  if (book.notes != null)
                    _TextCard(title: 'Notes', text: book.notes!),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.book,
    required this.onStatusTap,
    required this.onRate,
  });

  final Book book;
  final VoidCallback onStatusTap;
  final ValueChanged<int?> onRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(book.title, style: theme.textTheme.headlineSmall),
        if (book.author.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            book.author,
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            PillLabel(label: book.format.label, icon: book.format.icon),
            if (book.genre != null)
              PillLabel(label: book.genre!, icon: Icons.sell_outlined),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        ActionChip(
          avatar: Icon(book.status.icon, color: AppColors.primaryDark),
          label: Text(book.status.label),
          onPressed: onStatusTap,
          tooltip: 'Change reading status',
        ),
        const SizedBox(height: AppSpacing.sm),
        StarRating(rating: book.rating, onChanged: onRate),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 520;
        final cover = BookCover(book: book, width: wide ? 160 : 120);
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: cover),
            const SizedBox(height: AppSpacing.lg),
            info,
          ],
        );
      },
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = BookRules.progressPercent(book);
    final String detail;
    if (book.format.isAudio) {
      detail = book.totalMinutes > 0
          ? '${AppDates.describeMinutes(book.listenedMinutes)} of '
                '${AppDates.describeMinutes(book.totalMinutes)} · '
                '${AppDates.describeMinutes(BookRules.minutesRemaining(book))} left'
          : 'Add the audiobook length to track progress';
    } else {
      detail = book.totalPages > 0
          ? 'Page ${book.currentPage} of ${book.totalPages} · '
                '${BookRules.pagesRemaining(book)} pages left'
          : 'Add the total pages to track progress';
    }
    final canUpdate = book.status != ReadingStatus.completed;

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Progress', style: theme.textTheme.titleMedium),
              ),
              Text(
                '$percent%',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          PinkProgressBar(value: BookRules.progress(book), height: 10),
          const SizedBox(height: AppSpacing.sm),
          Text(detail, style: theme.textTheme.bodySmall),
          if (canUpdate) ...[
            const SizedBox(height: AppSpacing.lg),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () => showProgressSheet(context, book),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('Update progress'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DatesCard extends StatelessWidget {
  const _DatesCard({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final duration = BookRules.readingDurationDays(book, DateTime.now());
    final started = book.dateStarted;
    final finished = book.dateFinished;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Reading dates', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          _InfoRow(
            icon: Icons.library_add_outlined,
            label: 'Added',
            value: AppDates.formatDate(book.dateAdded),
          ),
          _InfoRow(
            icon: Icons.play_circle_outline_rounded,
            label: 'Started',
            value: started == null
                ? 'Not started'
                : AppDates.formatDate(started),
          ),
          _InfoRow(
            icon: Icons.event_available_outlined,
            label: 'Finished',
            value: finished == null ? '—' : AppDates.formatDate(finished),
          ),
          if (duration != null)
            _InfoRow(
              icon: Icons.timelapse_rounded,
              label: book.status == ReadingStatus.completed
                  ? 'Reading time'
                  : 'Reading for',
              value: AppDates.describeDays(duration),
            ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final rows = <_InfoRow>[
      if (book.format.isAudio && book.totalMinutes > 0)
        _InfoRow(
          icon: Icons.headphones_rounded,
          label: 'Length',
          value: AppDates.describeMinutes(book.totalMinutes),
        ),
      if (!book.format.isAudio && book.totalPages > 0)
        _InfoRow(
          icon: Icons.description_outlined,
          label: 'Pages',
          value: '${book.totalPages}',
        ),
      if (book.publisher != null)
        _InfoRow(
          icon: Icons.business_outlined,
          label: 'Publisher',
          value: book.publisher!,
        ),
      if (book.publishedDate != null)
        _InfoRow(
          icon: Icons.calendar_today_outlined,
          label: 'Published',
          value: book.publishedDate!,
        ),
      if (book.language != null)
        _InfoRow(
          icon: Icons.translate_rounded,
          label: 'Language',
          value: book.language!,
        ),
      if (book.isbn13 != null)
        _InfoRow(
          icon: Icons.qr_code_rounded,
          label: 'ISBN-13',
          value: book.isbn13!,
        ),
      if (book.isbn10 != null)
        _InfoRow(
          icon: Icons.qr_code_rounded,
          label: 'ISBN-10',
          value: book.isbn10!,
        ),
    ];
    if (rows.isEmpty) {
      return const SizedBox.shrink();
    }
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Details', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          ...rows,
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs + 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: AppSpacing.md),
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(value, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _TextCard extends StatelessWidget {
  const _TextCard({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            SelectableText(text, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}
