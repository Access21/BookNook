import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/reading_status.dart';
import 'book_details_screen.dart';

/// Opens the details page for a saved book.
Future<void> openBookDetails(BuildContext context, Book book) async {
  final id = book.id;
  if (id == null) {
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => BookDetailsScreen(bookId: id)),
  );
}

/// Shows a short message at the bottom of the screen.
void showMessage(
  BuildContext context,
  String message, {
  SnackBarAction? action,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) {
    return;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action));
}

/// Asks before permanently deleting a book.
Future<bool> confirmDeleteBook(BuildContext context, Book book) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
      title: const Text('Delete this book?'),
      content: Text(
        '"${book.title}" and everything you recorded about it will be '
        'removed from this device. This cannot be undone.\n\n'
        'Tip: archive it instead to hide it but keep your history.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Warns that similar books already exist. Returns true to add anyway.
Future<bool> confirmPossibleDuplicate(
  BuildContext context,
  List<Book> matches,
) async {
  final theme = Theme.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.content_copy_rounded),
      title: const Text('Already in your library?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              matches.length == 1
                  ? 'This looks like a book you already have:'
                  : 'These look like books you already have:',
            ),
            const SizedBox(height: AppSpacing.md),
            for (final match in matches.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(
                  '• ${match.title}'
                  '${match.author.isEmpty ? '' : ' by ${match.author}'}'
                  ' (${match.isArchived ? 'archived' : match.status.shortLabel})',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            const Text('Add it again anyway?'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Don\'t add'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Add anyway'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Lets the reader pick a reading status.
Future<ReadingStatus?> pickReadingStatus(
  BuildContext context,
  ReadingStatus current,
) {
  return showModalBottomSheet<ReadingStatus>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(
              'Reading status',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          for (final status in ReadingStatus.values)
            ListTile(
              leading: Icon(status.icon),
              title: Text(status.label),
              trailing: status == current
                  ? const Icon(
                      Icons.check_rounded,
                      color: AppColors.primaryDark,
                    )
                  : null,
              selected: status == current,
              onTap: () => Navigator.of(context).pop(status),
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    ),
  );
}
