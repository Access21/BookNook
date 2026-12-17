import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/navigation.dart';
import '../../../core/constants/app_info.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_logo.dart';
import '../../../shared/widgets/common.dart';
import '../../library/library_providers.dart';
import '../../library/presentation/book_dialogs.dart';
import '../settings_providers.dart';
import 'changelog_screen.dart';
import 'privacy_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _editName(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _NameDialog(initial: current),
    );
    if (name == null || !context.mounted) {
      return;
    }
    try {
      await ref.read(profileControllerProvider.notifier).setName(name);
      if (context.mounted) {
        showMessage(context, 'Profile updated');
      }
    } on Object {
      if (context.mounted) {
        showMessage(context, 'Couldn\'t save your name. Please try again.');
      }
    }
  }

  void _openArchive(WidgetRef ref) {
    ref.read(libraryQueryProvider.notifier).setArchived(true);
    ref.read(currentTabProvider.notifier).select(AppTab.library);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final name = ref
        .watch(profileNameProvider)
        .when(data: (value) => value, loading: () => '', error: (_, _) => '');

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: AppSpacing.screen,
        children: [
          ContentFrame(
            maxWidth: AppSpacing.maxFormWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SoftCard(
                  onTap: () => _editName(context, ref, name),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: AppColors.softPink,
                        child: name.isEmpty
                            ? const Icon(
                                Icons.person_rounded,
                                color: AppColors.primaryDark,
                                size: 32,
                              )
                            : Text(
                                name.characters.first.toUpperCase(),
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: AppColors.primaryDark,
                                ),
                              ),
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name.isEmpty ? 'Add your name' : name,
                              style: theme.textTheme.titleLarge,
                            ),
                            Text(
                              'Used for your greeting on Home',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.edit_outlined,
                        color: AppColors.primaryDark,
                      ),
                    ],
                  ),
                ),
                const SectionHeader(title: 'Library'),
                SoftCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.inventory_2_outlined),
                    title: const Text('Archived books'),
                    subtitle: const Text('Books you tidied away'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _openArchive(ref),
                  ),
                ),
                const SectionHeader(title: 'About'),
                SoftCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.info_outline_rounded),
                        title: const Text('Version'),
                        trailing: Text(
                          AppInfo.fullVersion,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                      const Divider(
                        indent: AppSpacing.lg,
                        endIndent: AppSpacing.lg,
                      ),
                      ListTile(
                        leading: const Icon(Icons.history_rounded),
                        title: const Text('What\'s new'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ChangelogScreen(),
                          ),
                        ),
                      ),
                      const Divider(
                        indent: AppSpacing.lg,
                        endIndent: AppSpacing.lg,
                      ),
                      ListTile(
                        leading: const Icon(Icons.privacy_tip_outlined),
                        title: const Text('Privacy'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const PrivacyScreen(),
                          ),
                        ),
                      ),
                      const Divider(
                        indent: AppSpacing.lg,
                        endIndent: AppSpacing.lg,
                      ),
                      ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: const Text('Open-source licenses'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => showLicensePage(
                          context: context,
                          applicationName: AppInfo.name,
                          applicationVersion: AppInfo.fullVersion,
                          applicationIcon: const Padding(
                            padding: EdgeInsets.all(AppSpacing.sm),
                            child: AppLogo(size: 56),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),
                const Center(child: AppLogo(size: 64)),
                const SizedBox(height: AppSpacing.md),
                Text(
                  '${AppInfo.name} ♡',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  AppInfo.tagline,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial});

  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Your name'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: ProfileController.maxNameLength,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(hintText: 'What should we call you?'),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
