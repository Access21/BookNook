import 'package:flutter/material.dart';

import '../../../shared/models/book.dart';
import 'book_dialogs.dart';
import 'book_form.dart';

/// The Add Book tab: manual entry. Online search and ISBN scanning arrive
/// in Phase 4 (see ROADMAP.md).
class AddBookScreen extends StatefulWidget {
  const AddBookScreen({super.key});

  @override
  State<AddBookScreen> createState() => _AddBookScreenState();
}

class _AddBookScreenState extends State<AddBookScreen> {
  /// Changing the key gives the next book a fresh, empty form.
  int _formGeneration = 0;

  void _onSaved(Book saved) {
    setState(() => _formGeneration++);
    showMessage(
      context,
      'Added "${saved.title}" to your library ♡',
      action: SnackBarAction(
        label: 'View',
        onPressed: () => openBookDetails(context, saved),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add a book')),
      body: BookForm(
        key: ValueKey(_formGeneration),
        submitLabel: 'Save book',
        onSaved: _onSaved,
      ),
    );
  }
}
