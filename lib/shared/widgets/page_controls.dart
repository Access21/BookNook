import 'package:flutter/material.dart';

import '../../core/theme/app_spacing.dart';

/// First · Back · Page X of Y · Next · Last.
class PageControls extends StatelessWidget {
  const PageControls({
    super.key,
    required this.page,
    required this.pageCount,
    required this.onPageChanged,
  });

  /// 1-based.
  final int page;
  final int pageCount;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final canGoBack = page > 1;
    final canGoForward = page < pageCount;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.xs,
        children: [
          IconButton.outlined(
            tooltip: 'First page',
            onPressed: canGoBack ? () => onPageChanged(1) : null,
            icon: const Icon(Icons.first_page_rounded),
          ),
          IconButton.outlined(
            tooltip: 'Previous page',
            onPressed: canGoBack ? () => onPageChanged(page - 1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              'Page $page of $pageCount',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          IconButton.outlined(
            tooltip: 'Next page',
            onPressed: canGoForward ? () => onPageChanged(page + 1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          IconButton.outlined(
            tooltip: 'Last page',
            onPressed: canGoForward ? () => onPageChanged(pageCount) : null,
            icon: const Icon(Icons.last_page_rounded),
          ),
        ],
      ),
    );
  }
}
