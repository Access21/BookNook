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
import '../ebook_providers.dart';
import 'free_ebook_details_screen.dart';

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

/// Book details: read, download or remove a free ebook.
class EbookBookCard extends ConsumerStatefulWidget {
  const EbookBookCard({super.key, required this.book});

  final Book book;

  @override
  ConsumerState<EbookBookCard> createState() => _EbookBookCardState();
}

class _EbookBookCardState extends ConsumerState<EbookBookCard> {
  bool _downloading = false;
  double? _progress;

  Book get book => widget.book;

  Future<void> _download(EbookRecord record) async {
    setState(() {
      _downloading = true;
      _progress = null;
    });
    try {
      final item = await ref
          .read(ebookActionsProvider.notifier)
          .downloadForRecord(
            record,
            onProgress: (value) {
              if (mounted) {
                setState(() => _progress = value);
              }
            },
          );
      if (!mounted) {
        return;
      }
      setState(() => _downloading = false);
      await openEbookReader(context, item);
    } on EbookException catch (error) {
      if (mounted) {
        setState(() => _downloading = false);
        showMessage(context, error.message);
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _downloading = false);
        showMessage(context, Network.describe(error));
      }
    }
  }

  Future<void> _remove(EbookRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove the download?'),
        content: const Text(
          'The ebook file is deleted from this device to free up space. The '
          'book, your rating, comment and progress stay in your library, and '
          'you can download it again any time.',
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
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      await ref.read(ebookActionsProvider.notifier).removeDownload(record);
      if (mounted) {
        showMessage(context, 'Download removed');
      }
    } on Object {
      if (mounted) {
        showMessage(
          context,
          'Couldn\'t remove the download. Please try again.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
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
        final progress = _progress;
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
                        ebook.isDownloaded
                            ? 'Free ebook on this device'
                            : 'Free ebook from Project Gutenberg',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  ebook.isDownloaded
                      ? 'From Project Gutenberg · ${ebook.totalPages} pages · '
                            '${(ebook.sizeBytes / 1024 / 1024).toStringAsFixed(1)} MB'
                      : 'Not downloaded yet. It downloads once, then works '
                            'offline.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                if (_downloading) ...[
                  PinkProgressBar(value: progress ?? 0.05, height: 8),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    progress == null
                        ? 'Downloading…'
                        : 'Downloading… ${(progress * 100).round()}%',
                    style: theme.textTheme.bodySmall,
                  ),
                ] else
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      if (ebook.isDownloaded) ...[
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
                          onPressed: () => _remove(ebook),
                          icon: const Icon(Icons.delete_outline_rounded),
                          label: const Text('Remove download'),
                        ),
                      ] else
                        FilledButton.icon(
                          onPressed: () => _download(ebook),
                          icon: const Icon(Icons.download_rounded),
                          label: const Text('Download & read'),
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
