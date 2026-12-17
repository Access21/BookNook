import 'package:flutter/material.dart';

import '../../../shared/models/book.dart';
import 'book_details_screen.dart';
import 'book_form.dart';

/// Adds a book that was pre-filled from an online search or a barcode scan.
/// The reader can correct every field before saving.
class NewBookScreen extends StatelessWidget {
  const NewBookScreen({
    super.key,
    required this.prefill,
    this.temporaryCoverPath,
    this.notice,
  });

  final Book prefill;
  final String? temporaryCoverPath;

  /// A short message shown above the form, e.g. when nothing was found.
  final String? notice;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add a book')),
      body: BookForm(
        prefill: prefill,
        temporaryCoverPath: temporaryCoverPath,
        header: notice == null
            ? null
            : Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded),
                      const SizedBox(width: 12),
                      Expanded(child: Text(notice!)),
                    ],
                  ),
                ),
              ),
        submitLabel: 'Save book',
        onSaved: (saved) {
          final navigator = Navigator.of(context);
          final messenger = ScaffoldMessenger.of(context);
          navigator.popUntil((route) => route.isFirst);
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text('Added "${saved.title}" to your library ♡'),
              ),
            );
          final id = saved.id;
          if (id != null) {
            navigator.push(
              MaterialPageRoute<void>(
                builder: (_) => BookDetailsScreen(bookId: id),
              ),
            );
          }
        },
      ),
    );
  }
}
