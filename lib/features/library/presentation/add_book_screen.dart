import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/models/book.dart';
import '../../../shared/widgets/common.dart';
import '../../ebooks/presentation/free_ebooks_screen.dart';
import '../../search/presentation/book_search_screen.dart';
import '../../search/presentation/online_add_flow.dart';
import 'book_dialogs.dart';
import 'book_form.dart';

/// The Add Book tab: find a book online, scan its barcode, grab a free
/// ebook, or enter it by hand.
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
        header: const _FindOnlineCard(),
        submitLabel: 'Save book',
        onSaved: _onSaved,
      ),
    );
  }
}

class _FindOnlineCard extends ConsumerWidget {
  const _FindOnlineCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return SoftCard(
      color: AppColors.softPink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Find it faster', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Search online or scan the barcode and the details fill in '
            'themselves. Or type them in below.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const BookSearchScreen(),
                  ),
                ),
                icon: const Icon(Icons.travel_explore_rounded),
                label: const Text('Search online'),
              ),
              OutlinedButton.icon(
                onPressed: () => scanAndAddBook(context, ref),
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('Scan barcode'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const FreeEbooksScreen(),
                  ),
                ),
                icon: const Icon(Icons.menu_book_rounded),
                label: const Text('Free ebooks'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
