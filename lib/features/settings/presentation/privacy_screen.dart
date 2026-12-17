import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/common.dart';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const List<(IconData, String, String)> _points = [
    (
      Icons.phone_android_rounded,
      'Your data stays on this device',
      'Books, progress, ratings, notes and settings are stored only in '
          'BookNook\'s private storage on your device.',
    ),
    (
      Icons.no_accounts_outlined,
      'No account, no tracking',
      'BookNook has no sign-up, no ads, no analytics and no trackers.',
    ),
    (
      Icons.wifi_rounded,
      'Online only for finding books',
      'Your library works fully offline. The internet is used only to search '
          'Google Books and Open Library, download covers, and browse and '
          'download free ebooks from Project Gutenberg (through Gutendex). '
          'Only your search words or a scanned ISBN are sent, never your '
          'library.',
    ),
    (
      Icons.qr_code_scanner_rounded,
      'Camera only for scanning',
      'The camera is asked for only when you open the barcode scanner, and '
          'it only looks for ISBN barcodes. No photos are taken or kept.',
    ),
    (
      Icons.photo_library_outlined,
      'Photos only when you choose',
      'BookNook only sees an image when you pick one as a cover. It is '
          'copied into the app; your gallery is never scanned.',
    ),
    (
      Icons.delete_outline_rounded,
      'You are in control',
      'Deleting a book removes it and its cover. Uninstalling the app '
          'removes everything it stored.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy')),
      body: ListView(
        padding: AppSpacing.screen,
        children: [
          ContentFrame(
            maxWidth: AppSpacing.maxFormWidth,
            child: Column(
              children: [
                for (final (icon, title, body) in _points)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: SoftCard(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(icon, color: AppColors.primary),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, style: theme.textTheme.titleMedium),
                                const SizedBox(height: AppSpacing.xs),
                                Text(body, style: theme.textTheme.bodyMedium),
                              ],
                            ),
                          ),
                        ],
                      ),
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
