import 'package:flutter/material.dart';

import '../../../shared/models/book.dart';
import 'book_dialogs.dart';
import 'book_form.dart';

class EditBookScreen extends StatelessWidget {
  const EditBookScreen({super.key, required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit book')),
      body: BookForm(
        initial: book,
        submitLabel: 'Save changes',
        onSaved: (saved) {
          Navigator.of(context).pop();
          showMessage(context, 'Changes saved');
        },
      ),
    );
  }
}
