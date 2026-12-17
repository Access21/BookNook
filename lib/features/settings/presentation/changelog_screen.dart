import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/common.dart';

/// Shows CHANGELOG.md, bundled as an asset so the in-app history always
/// matches the installed version.
class ChangelogScreen extends StatelessWidget {
  const ChangelogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('What\'s new')),
      body: FutureBuilder<String>(
        future: rootBundle.loadString('CHANGELOG.md'),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const ErrorView(
              message: 'The changelog could not be loaded.',
            );
          }
          final text = snapshot.data;
          if (text == null) {
            return const LoadingView();
          }
          return ListView(
            padding: AppSpacing.screen,
            children: [
              ContentFrame(
                maxWidth: AppSpacing.maxFormWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _render(context, text),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// A tiny Markdown renderer for the headings and bullets the changelog
  /// uses, so no Markdown package is needed.
  static List<Widget> _render(BuildContext context, String markdown) {
    final theme = Theme.of(context);
    final widgets = <Widget>[];
    var started = false;
    for (final raw in markdown.split('\n')) {
      final line = raw.trimRight();
      // Skip the file's title and introduction; start at the first release.
      if (line.startsWith('## ')) {
        started = true;
      }
      if (!started || line.isEmpty || line.startsWith('<!--')) {
        continue;
      }
      if (line.startsWith('## ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.xl,
              bottom: AppSpacing.xs,
            ),
            child: Text(
              line.substring(3).replaceAll('[', '').replaceAll(']', ''),
              style: theme.textTheme.titleLarge,
            ),
          ),
        );
      } else if (line.startsWith('### ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.md,
              bottom: AppSpacing.xs,
            ),
            child: Text(
              line.substring(4),
              style: theme.textTheme.titleSmall?.copyWith(
                color: AppColors.primaryDark,
              ),
            ),
          ),
        );
      } else if (line.trimLeft().startsWith('- ')) {
        final indent = line.length - line.trimLeft().length;
        widgets.add(
          Padding(
            padding: EdgeInsets.only(left: indent * 4.0, bottom: AppSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('♡  ', style: TextStyle(color: AppColors.primary)),
                Expanded(
                  child: Text(
                    line
                        .trimLeft()
                        .substring(2)
                        .replaceAll('**', '')
                        .replaceAll('`', ''),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(line, style: theme.textTheme.bodyMedium),
          ),
        );
      }
    }
    return widgets;
  }
}
