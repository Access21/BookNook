import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/network.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/book_cover.dart';
import '../../../shared/widgets/common.dart';
import '../../library/presentation/book_dialogs.dart';
import '../domain/ebook_record.dart';
import '../domain/free_ebook.dart';
import '../ebook_providers.dart';
import 'ebook_reader_screen.dart';

/// Opens the page of a free catalog book.
Future<void> openFreeEbookDetails(BuildContext context, FreeEbook ebook) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => FreeEbookDetailsScreen(ebook: ebook),
    ),
  );
}

/// Opens the in-app reader for a downloaded ebook.
Future<void> openEbookReader(BuildContext context, DownloadedEbook item) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => EbookReaderScreen(item: item)),
  );
}

/// A free classic's page: start reading, rate it and leave a comment.
class FreeEbookDetailsScreen extends ConsumerStatefulWidget {
  const FreeEbookDetailsScreen({super.key, required this.ebook});

  final FreeEbook ebook;

  @override
  ConsumerState<FreeEbookDetailsScreen> createState() =>
      _FreeEbookDetailsScreenState();
}

class _FreeEbookDetailsScreenState
    extends ConsumerState<FreeEbookDetailsScreen> {
  static const int maxCommentLength = 2000;

  final _comment = TextEditingController();
  bool _commentLoaded = false;
  bool _commentDirty = false;
  bool _savingComment = false;
  bool _downloading = false;
  double? _progress;
  String? _error;
  int? _pendingRating;

  FreeEbook get ebook => widget.ebook;

  @override
  void initState() {
    super.initState();
    // Fill the comment box with the saved comment once it has loaded.
    ref.listenManual(catalogBookProvider(ebook.sourceId), (previous, next) {
      if (_commentLoaded) {
        return;
      }
      if (next case AsyncData(:final value)) {
        _commentLoaded = true;
        final review = value?.book.review;
        if (review != null && !_commentDirty) {
          _comment.text = review;
        }
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _startReading() async {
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
      setState(() => _downloading = false);
      await openEbookReader(context, item);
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

  Future<void> _rate(int? rating) async {
    setState(() => _pendingRating = rating ?? 0);
    try {
      await ref.read(ebookActionsProvider.notifier).rate(ebook, rating);
      if (mounted) {
        showMessage(
          context,
          rating == null ? 'Rating removed' : 'Rated $rating ★',
        );
      }
    } on Object catch (error) {
      if (mounted) {
        showMessage(context, Network.describe(error));
      }
    } finally {
      if (mounted) {
        setState(() => _pendingRating = null);
      }
    }
  }

  Future<void> _saveComment() async {
    FocusScope.of(context).unfocus();
    setState(() => _savingComment = true);
    try {
      await ref
          .read(ebookActionsProvider.notifier)
          .saveComment(ebook, _comment.text);
      if (mounted) {
        setState(() => _commentDirty = false);
        showMessage(context, 'Comment saved ♡');
      }
    } on Object catch (error) {
      if (mounted) {
        showMessage(context, Network.describe(error));
      }
    } finally {
      if (mounted) {
        setState(() => _savingComment = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final linked = ref
        .watch(catalogBookProvider(ebook.sourceId))
        .when(data: (item) => item, loading: () => null, error: (_, _) => null);
    final pending = _pendingRating;
    final rating = pending != null
        ? (pending == 0 ? null : pending)
        : linked?.book.rating;
    final downloaded = linked?.ebook.isDownloaded ?? false;
    final readLabel = !downloaded
        ? 'Start reading'
        : (linked!.ebook.position > 0 ? 'Continue reading' : 'Start reading');

    return Scaffold(
      appBar: AppBar(title: const Text('Free ebook')),
      body: ListView(
        padding: AppSpacing.screen,
        children: [
          ContentFrame(
            maxWidth: 820,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(ebook: ebook),
                const SizedBox(height: AppSpacing.xl),
                if (_downloading) ...[
                  PinkProgressBar(value: _progress ?? 0.05, height: 10),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _progress == null
                        ? 'Downloading…'
                        : 'Downloading… ${(_progress! * 100).round()}%',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ] else
                  FilledButton.icon(
                    onPressed: _startReading,
                    icon: const Icon(Icons.auto_stories_rounded),
                    label: Text(readLabel),
                  ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  downloaded
                      ? 'Saved on this device, so it works offline.'
                      : 'Downloads once (free), then works offline.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ],
                const SectionHeader(title: 'Your rating'),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StarRating(rating: rating, size: 36, onChanged: _rate),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        linked == null
                            ? 'Tap a star to rate. Rating adds the book to '
                                  'your library.'
                            : 'Tap the same star again to clear your rating.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SectionHeader(title: 'Your comment'),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _comment,
                        minLines: 3,
                        maxLines: 8,
                        maxLength: maxCommentLength,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) {
                          if (!_commentDirty) {
                            setState(() => _commentDirty = true);
                          }
                        },
                        decoration: const InputDecoration(
                          hintText:
                              'What did you think? Favorite moments, '
                              'quotes, feelings…',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: _savingComment || !_commentDirty
                              ? null
                              : _saveComment,
                          icon: _savingComment
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.onDark,
                                  ),
                                )
                              : const Icon(Icons.check_rounded),
                          label: const Text('Save comment'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (linked != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  SoftCard(
                    color: AppColors.softPink,
                    onTap: () => openBookDetails(context, linked.book),
                    child: Row(
                      children: [
                        Icon(
                          linked.book.status.icon,
                          color: AppColors.primaryDark,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            'In your library · ${linked.book.status.label}',
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                ],
                if (ebook.summary != null || ebook.subjects.isNotEmpty) ...[
                  const SectionHeader(title: 'About this book'),
                  SoftCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (ebook.summary != null)
                          Text(
                            ebook.summary!,
                            style: theme.textTheme.bodyMedium,
                          ),
                        if (ebook.summary != null && ebook.subjects.isNotEmpty)
                          const SizedBox(height: AppSpacing.md),
                        if (ebook.subjects.isNotEmpty)
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              for (final subject in ebook.subjects.take(8))
                                PillLabel(
                                  label: subject,
                                  background: AppColors.background,
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                Text(
                  'From Project Gutenberg: free to read and in the public '
                  'domain in the United States.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.ebook});

  final FreeEbook ebook;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(ebook.title, style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacing.xs),
        Text(
          ebook.authorLine,
          style: theme.textTheme.titleMedium?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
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
        if (ebook.downloadCount > 0) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            '${_compact(ebook.downloadCount)} readers downloaded this recently',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final cover = NetworkCover(
          url: ebook.coverUrl,
          title: ebook.title,
          author: ebook.authorLine,
          width: constraints.maxWidth >= 520 ? 170 : 130,
        );
        if (constraints.maxWidth >= 520) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cover,
              const SizedBox(width: AppSpacing.xl),
              Expanded(child: info),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: cover),
            const SizedBox(height: AppSpacing.lg),
            info,
          ],
        );
      },
    );
  }

  static String _compact(int value) {
    if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(value >= 10000 ? 0 : 1)}k';
    }
    return '$value';
  }
}
