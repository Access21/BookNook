import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// The BookNook mark: an open book with a heart, drawn in code so no image
/// asset needs to be bundled. Matches the launcher icon.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 40, this.withBackground = true});

  final double size;
  final bool withBackground;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'BookNook logo',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _LogoPainter(withBackground: withBackground),
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter({required this.withBackground});

  final bool withBackground;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    if (withBackground) {
      final rect = RRect.fromRectAndRadius(
        Offset.zero & Size.square(side),
        Radius.circular(side * 0.24),
      );
      canvas.drawRRect(rect, Paint()..color = AppColors.softPink);
    }

    // Artwork is designed on the 108-unit adaptive icon canvas; its central
    // 72 units fill the logo.
    canvas.save();
    canvas.scale(side / 72);
    canvas.translate(-18, -18);
    canvas.translate(54, 54);
    canvas.scale(0.85);
    canvas.translate(-54, -54);

    final fill = Paint()..isAntiAlias = true;

    final cover = Path()
      ..moveTo(26, 52)
      ..lineTo(26, 80)
      ..quadraticBezierTo(40, 74.5, 54, 80)
      ..quadraticBezierTo(68, 74.5, 82, 80)
      ..lineTo(82, 52)
      ..quadraticBezierTo(68, 46.5, 54, 52)
      ..quadraticBezierTo(40, 46.5, 26, 52)
      ..close();
    canvas.drawPath(cover, fill..color = AppColors.primary);

    final leftPage = Path()
      ..moveTo(29, 50)
      ..quadraticBezierTo(41.5, 44, 54, 50.5)
      ..lineTo(54, 77)
      ..quadraticBezierTo(41.5, 71.5, 29, 77)
      ..close();
    canvas.drawPath(leftPage, fill..color = AppColors.surface);

    final rightPage = Path()
      ..moveTo(54, 50.5)
      ..quadraticBezierTo(66.5, 44, 79, 50)
      ..lineTo(79, 77)
      ..quadraticBezierTo(66.5, 71.5, 54, 77)
      ..close();
    canvas.drawPath(rightPage, fill..color = AppColors.background);

    final lines = Paint()
      ..color = AppColors.pastelPink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(54, 50.5), const Offset(54, 77), lines);
    for (final y in const [57.0, 62.0, 67.0]) {
      for (final x in const [34.0, 59.0]) {
        final line = Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(x + 7.5, y - 3, x + 15, y);
        canvas.drawPath(line, lines);
      }
    }

    final heart = Path()
      ..moveTo(54, 44)
      ..cubicTo(47, 39.5, 44, 36, 44, 32.5)
      ..cubicTo(44, 29.6, 46.2, 27.5, 49, 27.5)
      ..cubicTo(51.2, 27.5, 53, 28.8, 54, 30.6)
      ..cubicTo(55, 28.8, 56.8, 27.5, 59, 27.5)
      ..cubicTo(61.8, 27.5, 64, 29.6, 64, 32.5)
      ..cubicTo(64, 36, 61, 39.5, 54, 44)
      ..close();
    canvas.drawPath(heart, fill..color = AppColors.primaryDark);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) =>
      oldDelegate.withBackground != withBackground;
}
