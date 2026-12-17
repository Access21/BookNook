import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/network.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/common.dart';
import '../domain/ebook_record.dart';
import '../domain/free_ebook.dart';
import '../ebook_providers.dart';
import 'ebook_reader_screen.dart';

/// Details of a free ebook with a Download (or Read) button.
Future<void> showFreeEbookSheet(BuildContext context, FreeEbook ebook) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _FreeEbookSheet(ebook: ebook),
  );
}

/// Opens the in-app reader for a downloaded ebook.
Future<void> openEbookReader(BuildContext context, DownloadedEbook item) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => EbookReaderScreen(item: item)),
  );
}

class _FreeEbookSheet extends ConsumerStatefulWidget {
  const _FreeEbookSheet({required this.ebook});

  final FreeEbook ebook;

  @override
  ConsumerState<_FreeEbookSheet> createState() => _FreeEbookSheetState();
}

class _FreeEbookSheetState extends ConsumerState<_FreeEbookSheet> {
  bool _downloading = false;
  double? _progress;
  String? _error;

  FreeEbook get ebook => widget.ebook;

  Future<void> _downloadAndRead() async {
    setState(() {
      _downloading = true;
      _progress = null;
      _error = null;
    });
    try {
      final item = await ref
          .read(ebookActionsProvider.notifier)
          .download(
            ebook,
            onProgress: (value) {
              if (mounted) {
                setState(() => _progress = value);
              }
            },
          );
      if (!mounted) {
        return;
      }
      final navigator = Navigator.of(context);
      navigator.pop();
      await navigator.push(
        MaterialPageRoute<void>(builder: (_) => EbookReaderScreen(item: item)),
      );
    } on EbookException catch (error) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _error = error.message;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _error = Network.describe(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final downloaded = ref
        .watch(downloadedEbookIdsProvider)
        .when(
          data: (ids) => ids.contains(ebook.sourceId),
          loading: () => false,
          error: (_, _) => false,
        );
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;
    final progress = _progress;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            0,
            AppSpacing.xl,
            AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NetworkCover(
                    url: ebook.coverUrl,
                    title: ebook.title,
                    author: ebook.authorLine,
                    width: 96,
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(ebook.title, style: theme.textTheme.titleLarge),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          ebook.authorLine,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            const PillLabel(
                              label: 'Free',
                              icon: Icons.volunteer_activism_outlined,
                            ),
                            if (ebook.languageLabel != null)
                              PillLabel(
                                label: ebook.languageLabel!,
                                icon: Icons.translate_rounded,
                                background: AppColors.background,
                              ),
                            if (ebook.genre != null)
                              PillLabel(
                                label: ebook.genre!,
                                icon: Icons.sell_outlined,
                                background: AppColors.background,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (ebook.summary != null) ...[
                const SizedBox(height: AppSpacing.lg),
                Text(
                  ebook.summary!,
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Text(
                'From Project Gutenberg. Free to read and in the public '
                'domain in the United States. It downloads once, then works '
                'offline.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.xl),
              if (_downloading) ...[
                PinkProgressBar(value: progress ?? 0.05, height: 10),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  progress == null
                      ? 'Downloading…'
                      : 'Downloading… ${(progress * 100).round()}%',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ] else
                FilledButton.icon(
                  onPressed: _downloadAndRead,
                  icon: Icon(
                    downloaded
                        ? Icons.auto_stories_rounded
                        : Icons.download_rounded,
                  ),
                  label: Text(downloaded ? 'Read' : 'Download & read'),
                ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
