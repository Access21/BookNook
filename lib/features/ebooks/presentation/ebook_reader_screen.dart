import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/models/reading_status.dart';
import '../../../shared/widgets/common.dart';
import '../../library/library_providers.dart';
import '../../settings/data/settings_store.dart';
import '../../settings/settings_providers.dart';
import '../domain/ebook_record.dart';
import '../ebook_providers.dart';

/// A calm, paged reader for downloaded free ebooks. Swipe (or use the arrow
/// keys) to turn pages; the place is remembered and the book's reading
/// progress updates by itself.
class EbookReaderScreen extends ConsumerStatefulWidget {
  const EbookReaderScreen({super.key, required this.item});

  final DownloadedEbook item;

  @override
  ConsumerState<EbookReaderScreen> createState() => _EbookReaderScreenState();
}

class _EbookReaderScreenState extends ConsumerState<EbookReaderScreen>
    with WidgetsBindingObserver {
  static const double _minFont = 14;
  static const double _maxFont = 28;

  late final EbookActions _actions;
  late final SettingsStore _settings;
  List<String>? _pages;
  Object? _error;
  PageController? _controller;
  int _page = 0;
  double _fontSize = 18;
  Timer? _saveTimer;
  bool _offeredFinish = false;

  @override
  void initState() {
    super.initState();
    _actions = ref.read(ebookActionsProvider.notifier);
    _settings = ref.read(settingsStoreProvider);
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  /// Saves the place right away when the app goes to the background, so it
  /// is kept even if Android closes the app afterwards.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _savePendingPosition();
    }
  }

  void _savePendingPosition() {
    if (_saveTimer?.isActive ?? false) {
      _saveTimer?.cancel();
      _actions.savePosition(widget.item, _page);
    }
  }

  Future<void> _load() async {
    try {
      final savedFont = double.tryParse(
        await _settings.read(SettingKeys.readerFontSize) ?? '',
      );
      final pages = await _actions.loadPages(widget.item.ebook);
      if (!mounted) {
        return;
      }
      if (pages.isEmpty) {
        setState(() => _error = StateError('No readable text'));
        return;
      }
      final start = widget.item.ebook.position.clamp(0, pages.length - 1);
      setState(() {
        _pages = pages;
        _page = start;
        _controller = PageController(initialPage: start);
        if (savedFont != null) {
          _fontSize = savedFont.clamp(_minFont, _maxFont);
        }
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _savePendingPosition();
    _controller?.dispose();
    super.dispose();
  }

  void _onPageChanged(int page) {
    setState(() => _page = page);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), () {
      _actions.savePosition(widget.item, page);
    });
    final pages = _pages;
    if (pages != null && page == pages.length - 1 && !_offeredFinish) {
      _offerFinish();
    }
  }

  Future<void> _offerFinish() async {
    _offeredFinish = true;
    final book = await ref
        .read(bookRepositoryProvider)
        .getById(widget.item.book.id!);
    if (!mounted || book == null || book.status == ReadingStatus.completed) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final bookActions = ref.read(bookActionsProvider.notifier);
    messenger.showSnackBar(
      SnackBar(
        content: const Text('You reached the end! 🎉'),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: 'Mark completed',
          onPressed: () =>
              bookActions.changeStatus(book, ReadingStatus.completed),
        ),
      ),
    );
  }

  void _turn(int delta) {
    final controller = _controller;
    final pages = _pages;
    if (controller == null || pages == null) {
      return;
    }
    final target = (_page + delta).clamp(0, pages.length - 1);
    controller.animateToPage(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _changeFont(double delta) {
    final size = (_fontSize + delta).clamp(_minFont, _maxFont);
    setState(() => _fontSize = size);
    _settings.write(SettingKeys.readerFontSize, size.toStringAsFixed(0));
  }

  void _showInfo() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('About this ebook'),
        content: const Text(
          'This ebook comes from Project Gutenberg (gutenberg.org) and is '
          'free to read. It is in the public domain in the United States; '
          'if you live elsewhere, check your local laws before sharing it.\n\n'
          'The full Project Gutenberg license is kept with the downloaded '
          'file on your device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pages = _pages;
    final controller = _controller;

    Widget body;
    if (_error != null) {
      body = ErrorView(
        message:
            'This ebook could not be opened. You can remove the download '
            'from the book\'s page and download it again.',
        onRetry: () {
          setState(() => _error = null);
          _load();
        },
      );
    } else if (pages == null || controller == null) {
      body = const LoadingView(label: 'Opening your book');
    } else {
      body = CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _turn(1),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _turn(-1),
          const SingleActivator(LogicalKeyboardKey.pageDown): () => _turn(1),
          const SingleActivator(LogicalKeyboardKey.pageUp): () => _turn(-1),
        },
        child: Focus(
          autofocus: true,
          child: Column(
            children: [
              PinkProgressBar(
                value: pages.length <= 1 ? 1 : _page / (pages.length - 1),
                height: 3,
              ),
              Expanded(
                child: PageView.builder(
                  controller: controller,
                  itemCount: pages.length,
                  onPageChanged: _onPageChanged,
                  itemBuilder: (context, index) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      AppSpacing.xl,
                      AppSpacing.xl,
                      AppSpacing.xxl,
                    ),
                    child: ContentFrame(
                      maxWidth: 720,
                      child: SelectableText(
                        pages[index],
                        style: TextStyle(
                          fontFamily: AppTheme.headingFont,
                          fontSize: _fontSize,
                          height: 1.6,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous page',
                        onPressed: _page > 0 ? () => _turn(-1) : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: Text(
                          'Page ${_page + 1} of ${pages.length} · '
                          '${pages.length <= 1 ? 100 : (_page * 100 / (pages.length - 1)).round()}%',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next page',
                        onPressed: _page < pages.length - 1
                            ? () => _turn(1)
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.item.book.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Smaller text',
            onPressed: _fontSize > _minFont ? () => _changeFont(-2) : null,
            icon: const Icon(Icons.text_decrease_rounded),
          ),
          IconButton(
            tooltip: 'Larger text',
            onPressed: _fontSize < _maxFont ? () => _changeFont(2) : null,
            icon: const Icon(Icons.text_increase_rounded),
          ),
          IconButton(
            tooltip: 'About this ebook',
            onPressed: _showInfo,
            icon: const Icon(Icons.info_outline_rounded),
          ),
        ],
      ),
      body: body,
    );
  }
}
