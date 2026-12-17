import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/cover_downloader.dart';
import '../../../core/services/network.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/isbn.dart';
import '../../../shared/models/book.dart';
import '../../library/presentation/book_dialogs.dart';
import '../../library/presentation/new_book_screen.dart';
import '../data/book_search_service.dart';
import '../domain/book_search_result.dart';
import 'isbn_scanner_screen.dart';

/// Shows a small "please wait" dialog while [task] runs.
Future<T> runWithProgress<T>(
  BuildContext context,
  String message,
  Future<T> Function() task,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox.square(
              dimension: 28,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    ),
  );
  try {
    return await task();
  } finally {
    navigator.pop();
  }
}

/// Downloads the cover of [result] and opens the pre-filled add form.
Future<void> addFromSearchResult(
  BuildContext context,
  WidgetRef ref,
  BookSearchResult result, {
  String? notice,
}) async {
  final downloader = ref.read(coverDownloaderProvider);
  final coverPath = await runWithProgress(
    context,
    'Getting the cover…',
    () => downloader.download(result.coverUrl),
  );
  if (!context.mounted) {
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => NewBookScreen(
        prefill: result.toBook(coverPath: coverPath),
        temporaryCoverPath: coverPath,
        notice: notice,
      ),
    ),
  );
}

/// Opens the barcode scanner, looks the ISBN up online and opens the
/// pre-filled add form. Falls back to a form with just the ISBN when the
/// book can't be found.
Future<void> scanAndAddBook(BuildContext context, WidgetRef ref) async {
  final isbn = await Navigator.of(context).push<String>(
    MaterialPageRoute<String>(builder: (_) => const IsbnScannerScreen()),
  );
  if (isbn == null || !context.mounted) {
    return;
  }
  await addByIsbn(context, ref, isbn);
}

/// Looks up [isbn] online and opens the pre-filled add form.
Future<void> addByIsbn(BuildContext context, WidgetRef ref, String isbn) async {
  final service = ref.read(bookSearchServiceProvider);
  final normalized = Isbn.normalize(isbn);
  final SearchOutcome outcome;
  try {
    outcome = await runWithProgress(
      context,
      'Looking up ISBN $normalized…',
      () => service.lookupIsbn(normalized),
    );
  } on Object catch (error) {
    if (context.mounted) {
      showMessage(context, Network.describe(error));
    }
    return;
  }
  if (!context.mounted) {
    return;
  }
  if (outcome.results.isNotEmpty) {
    await addFromSearchResult(context, ref, outcome.results.first);
    return;
  }
  final error = outcome.error;
  final notice = error != null
      ? '${Network.describe(error)} You can still add the book yourself.'
      : 'We couldn\'t find ISBN $normalized online. Please add the details '
            'yourself.';
  final book = Book.create(title: '').copyWith(
    isbn13: Isbn.isValidIsbn13(normalized)
        ? normalized
        : Isbn.isbn10To13(normalized),
    isbn10: Isbn.isValidIsbn10(normalized)
        ? normalized
        : Isbn.isbn13To10(normalized),
  );
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => NewBookScreen(prefill: book, notice: notice),
    ),
  );
}
