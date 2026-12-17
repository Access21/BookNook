import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/isbn.dart';

/// Scans the ISBN barcode (EAN-13 starting with 978 or 979) on the back of a
/// book and returns it. The camera permission is only requested when this
/// screen opens. The ISBN can also be typed in instead.
class IsbnScannerScreen extends StatefulWidget {
  const IsbnScannerScreen({super.key});

  @override
  State<IsbnScannerScreen> createState() => _IsbnScannerScreenState();
}

class _IsbnScannerScreenState extends State<IsbnScannerScreen> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.ean13],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _done = false;
  bool _warnedNotIsbn = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) {
      return;
    }
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value == null) {
        continue;
      }
      final code = Isbn.normalize(value);
      final isIsbn =
          (code.startsWith('978') || code.startsWith('979')) &&
          Isbn.isValidIsbn13(code);
      if (isIsbn) {
        _finish(code);
        return;
      }
    }
    if (!_warnedNotIsbn && mounted) {
      _warnedNotIsbn = true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'That barcode isn\'t an ISBN. Look for the one starting with '
            '978 or 979, usually above the price code.',
          ),
        ),
      );
    }
  }

  void _finish(String isbn) {
    if (_done) {
      return;
    }
    _done = true;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(isbn);
  }

  Future<void> _typeIsbn() async {
    final isbn = await showDialog<String>(
      context: context,
      builder: (context) => const _IsbnDialog(),
    );
    if (isbn != null && mounted) {
      _finish(isbn);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Scan ISBN'),
        actions: [
          IconButton(
            tooltip: 'Flashlight',
            onPressed: () => _controller.toggleTorch(),
            icon: const Icon(Icons.flashlight_on_outlined),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 280,
                height: 150,
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.pastelPink, width: 3),
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Container(
                margin: const EdgeInsets.all(AppSpacing.lg),
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Point the camera at the barcode on the back cover.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextButton.icon(
                      onPressed: _typeIsbn,
                      icon: const Icon(Icons.keyboard_outlined),
                      label: const Text('Type the ISBN instead'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IsbnDialog extends StatefulWidget {
  const _IsbnDialog();

  @override
  State<_IsbnDialog> createState() => _IsbnDialogState();
}

class _IsbnDialogState extends State<_IsbnDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final isbn = Isbn.normalize(_controller.text);
    if (!Isbn.isValidIsbn13(isbn) && !Isbn.isValidIsbn10(isbn)) {
      setState(() => _error = 'That isn\'t a valid ISBN-10 or ISBN-13');
      return;
    }
    Navigator.of(context).pop(isbn);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Enter ISBN'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.text,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(hintText: '978…', errorText: _error),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Look up')),
      ],
    );
  }
}
