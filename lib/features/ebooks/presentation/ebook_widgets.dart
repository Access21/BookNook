import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/network.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/models/book.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/common.dart';
import '../../library/presentation/book_dialogs.dart';
import '../domain/ebook_record.dart';
import '../domain/free_ebook.dart';
import '../ebook_providers.dart';
import 'free_ebook_sheet.dart';
import 'free_ebooks_screen.dart';

/// Home: the free ebooks the reader has downloaded, ready to open.
class YourEbooksSection extends ConsumerWidget {
  const YourEbooksSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ebooks = ref.watch(downloadedEbooksProvider);
    return ebooks.when(
      skipLoadingOnReload: true,
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (items) {
        if (items.isEmpty) {
          return const SizedBox.shrink();
        }
        final theme = Theme.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(title: 'Your ebooks'),
            SizedBox(
              height: 232,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: AppSpacing.md),
                itemBuilder: (context, index) {
                  final item = items[index];
                  return SizedBox(
                    width: 110,
                    child: GestureDetector(
                      onTap: () => openEbookReader(context, item),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          BookCover(book: item.book, width: 110, height: 160),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            item.book.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          PinkProgressBar(
                            value: item.ebook.progress,
                            height: 5,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.ebook.position == 0
                                ? 'Start reading'
                                : '${(item.ebook.progress * 100).round()}% read',
                            style: theme.textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Home: popular free classics that can be downloaded with one tap.
class FreeClassicsSection extends ConsumerWidget {
  const FreeClassicsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(popularEbooksProvider);
    final header = SectionHeader(
      title: 'Free classics',
      actionLabel: 'Browse all',
      onAction: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const FreeEbooksScreen())),
    );
    return catalog.when(
      skipLoadingOnReload: true,
      loading: () => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(
            height: 120,
            child: LoadingView(label: 'Loading free classics'),
          ),
        ],
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (result) {
        if (result.failed || result.books.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              SoftCard(
                child: Row(
                  children: [
                    const Icon(
                      Icons.wifi_off_rounded,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        result.failed
                            ? 'Connect to the internet to discover free '
                                  'classics. ${Network.describe(result.error!)}'
                            : 'No free classics to show right now.',
                      ),
                    ),
                    TextButton(
                      onPressed: () => ref.invalidate(popularEbooksProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            FreeEbookStrip(books: result.books.take(15).toList()),
          ],
        );
      },
    );
  }
}

/// A horizontal row of free ebook covers.
class FreeEbookStrip extends ConsumerWidget {
  const FreeEbookStrip({super.key, required this.books});

  final List<FreeEbook> books;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloaded = ref
        .watch(downloadedEbookIdsProvider)
        .when(
          data: (ids) => ids,
          loading: () => const <String>{},
          error: (_, _) => const <String>{},
        );
    final theme = Theme.of(context);
    return SizedBox(
      height: 206,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: books.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
        itemBuilder: (context, index) {
          final ebook = books[index];
          return SizedBox(
            width: 100,
            child: GestureDetector(
              onTap: () => showFreeEbookSheet(context, ebook),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      NetworkCover(
                        url: ebook.coverUrl,
                        title: ebook.title,
                        author: ebook.authorLine,
                        width: 100,
                      ),
                      if (downloaded.contains(ebook.sourceId))
                        const Positioned(
                          top: 4,
                          right: 4,
                          child: CircleAvatar(
                            radius: 11,
                            backgroundColor: AppColors.surface,
                            child: Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    ebook.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Book details: open or remove a downloaded ebook.
class EbookBookCard extends ConsumerWidget {
  const EbookBookCard({super.key, required this.book});

  final Book book;

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    EbookRecord record,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove the download?'),
        content: const Text(
          'The ebook file is deleted from this device to free up space. The '
          'book, your progress and notes stay in your library, and you can '
          'download it again any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    try {
      await ref.read(ebookActionsProvider.notifier).removeDownload(record);
      if (context.mounted) {
        showMessage(context, 'Download removed');
      }
    } on Object {
      if (context.mounted) {
        showMessage(
          context,
          'Couldn\'t remove the download. Please try again.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = book.id;
    if (id == null) {
      return const SizedBox.shrink();
    }
    final record = ref.watch(ebookForBookProvider(id));
    return record.when(
      skipLoadingOnReload: true,
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (ebook) {
        if (ebook == null) {
          return const SizedBox.shrink();
        }
        final theme = Theme.of(context);
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.lg),
          child: SoftCard(
            color: AppColors.softPink,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.auto_stories_rounded,
                      color: AppColors.primaryDark,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        'Free ebook on this device',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'From Project Gutenberg · ${ebook.totalPages} pages · '
                  '${(ebook.sizeBytes / 1024 / 1024).toStringAsFixed(1)} MB',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    FilledButton.icon(
                      onPressed: () => openEbookReader(
                        context,
                        DownloadedEbook(book: book, ebook: ebook),
                      ),
                      icon: const Icon(Icons.menu_book_rounded),
                      label: Text(
                        ebook.position == 0
                            ? 'Start reading'
                            : 'Continue reading',
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _remove(context, ref, ebook),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Remove download'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
