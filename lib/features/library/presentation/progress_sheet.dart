import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/app_dates.dart';
import '../../../shared/models/book.dart';
import '../../../shared/models/reading_status.dart';
import '../../../shared/widgets/common.dart';
import '../domain/book_rules.dart';
import '../library_providers.dart';
import 'book_dialogs.dart';

/// Opens the "update progress" sheet for [book]. When the new progress
/// reaches the end of the book, offers to mark it as completed.
Future<void> showProgressSheet(BuildContext context, Book book) async {
  final updated = await showModalBottomSheet<Book>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _ProgressSheet(book: book),
  );
  if (updated == null || !context.mounted) {
    return;
  }
  if (BookRules.reachedEnd(updated)) {
    final complete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.celebration_rounded, color: AppColors.primary),
        title: const Text('You reached the end!'),
        content: Text('Mark "${updated.title}" as completed?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Not yet'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Mark completed'),
          ),
        ],
      ),
    );
    if (complete == true && context.mounted) {
      final container = ProviderScope.containerOf(context, listen: false);
      try {
        await container
            .read(bookActionsProvider.notifier)
            .changeStatus(updated, ReadingStatus.completed);
        if (context.mounted) {
          showMessage(context, 'Finished "${updated.title}". Lovely! ♡');
        }
      } on Object catch (error) {
        if (context.mounted) {
          showMessage(context, _errorText(error));
        }
      }
    }
  } else {
    showMessage(context, 'Progress saved');
  }
}

String _errorText(Object error) => error is BookValidationException
    ? error.errors.first
    : 'Couldn\'t save your progress. Please try again.';

class _ProgressSheet extends ConsumerStatefulWidget {
  const _ProgressSheet({required this.book});

  final Book book;

  @override
  ConsumerState<_ProgressSheet> createState() => _ProgressSheetState();
}

class _ProgressSheetState extends ConsumerState<_ProgressSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _current;
  late final TextEditingController _total;
  late final TextEditingController _hours;
  late final TextEditingController _minutes;
  bool _saving = false;

  Book get book => widget.book;
  bool get _isAudio => book.format.isAudio;

  @override
  void initState() {
    super.initState();
    _current = TextEditingController(
      text: book.currentPage > 0 ? '${book.currentPage}' : '',
    );
    _total = TextEditingController(
      text: book.totalPages > 0 ? '${book.totalPages}' : '',
    );
    _hours = TextEditingController(text: '${book.listenedMinutes ~/ 60}');
    _minutes = TextEditingController(text: '${book.listenedMinutes % 60}');
  }

  @override
  void dispose() {
    _current.dispose();
    _total.dispose();
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  int get _totalPages => int.tryParse(_total.text) ?? 0;

  void _bump(int pages) {
    final next = (int.tryParse(_current.text) ?? 0) + pages;
    final total = _totalPages;
    final clamped = total > 0 ? next.clamp(0, total) : next;
    setState(() => _current.text = '$clamped');
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _saving = true);
    try {
      final Book updated;
      if (_isAudio) {
        final listened =
            (int.tryParse(_hours.text) ?? 0) * 60 +
            (int.tryParse(_minutes.text) ?? 0);
        updated = BookRules.withProgress(
          book,
          listenedMinutes: listened,
          now: DateTime.now(),
        );
      } else {
        updated = BookRules.withProgress(
          book.copyWith(totalPages: _totalPages),
          currentPage: int.tryParse(_current.text) ?? 0,
          now: DateTime.now(),
        );
      }
      final saved = await ref.read(bookActionsProvider.notifier).save(updated);
      if (mounted) {
        Navigator.of(context).pop(saved);
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, _errorText(error));
      }
    }
  }

  String? _validatePage(String? value) {
    final page = int.tryParse(value ?? '');
    if (page == null) {
      return 'Enter a page number';
    }
    final total = _totalPages;
    if (total > 0 && page > total) {
      return 'This book has $total pages';
    }
    return null;
  }

  String? _validateTotal(String? value) {
    if (value == null || value.isEmpty) {
      return null;
    }
    final total = int.tryParse(value);
    if (total == null || total > BookRules.maxPages) {
      return 'Enter a number up to ${BookRules.maxPages}';
    }
    return null;
  }

  String? _validateListened(String? _) {
    final listened =
        (int.tryParse(_hours.text) ?? 0) * 60 +
        (int.tryParse(_minutes.text) ?? 0);
    if (book.totalMinutes > 0 && listened > book.totalMinutes) {
      return 'Longer than the audiobook '
          '(${AppDates.describeMinutes(book.totalMinutes)})';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final digits = [FilteringTextInputFormatter.digitsOnly];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.xl + inset,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Update progress', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              book.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            PinkProgressBar(value: BookRules.progress(book)),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Currently ${BookRules.progressPercent(book)}%',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_isAudio) ...[
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _hours,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: digits,
                      decoration: const InputDecoration(
                        labelText: 'Hours listened',
                      ),
                      validator: _validateListened,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextFormField(
                      controller: _minutes,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        ...digits,
                        LengthLimitingTextInputFormatter(2),
                      ],
                      decoration: const InputDecoration(labelText: 'Minutes'),
                      validator: (value) {
                        final minutes = int.tryParse(value ?? '') ?? 0;
                        return minutes > 59 ? 'Use 0-59' : null;
                      },
                    ),
                  ),
                ],
              ),
              if (book.totalMinutes > 0)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    'Length: ${AppDates.describeMinutes(book.totalMinutes)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ] else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _current,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        ...digits,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Current page',
                      ),
                      validator: _validatePage,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextFormField(
                      controller: _total,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        ...digits,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Total pages',
                      ),
                      validator: _validateTotal,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final step in const [1, 5, 10, 25])
                    ActionChip(
                      label: Text('+$step'),
                      onPressed: () => _bump(step),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.onDark,
                      ),
                    )
                  : const Icon(Icons.check_rounded),
              label: const Text('Save progress'),
            ),
          ],
        ),
      ),
    );
  }
}
