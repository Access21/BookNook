import 'package:flutter/material.dart';

import 'free_ebooks_browser.dart';

/// Browse and search Project Gutenberg's free, public-domain classics.
class FreeEbooksScreen extends StatelessWidget {
  const FreeEbooksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Free ebooks')),
      body: const FreeEbooksBrowser(),
    );
  }
}
