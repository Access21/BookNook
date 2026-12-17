import 'package:flutter/material.dart';

// The approved BookNook palette. Do not change these values without the
// project owner's permission.
//
// Contrast notes (WCAG):
// - text on background: 8.0:1, textSecondary on surface: 5.5:1.
// - White on primaryDark: 4.9:1, so filled buttons use primaryDark.
// - White on primary is only 3.1:1, so primary is used for accents,
//   icons and large shapes, never for small text on white.
abstract final class AppColors {
  static const Color background = Color(0xFFFFF5F8);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color softPink = Color(0xFFF9DDE8);
  static const Color pastelPink = Color(0xFFEAB5CD);
  static const Color primary = Color(0xFFCF789E);
  static const Color primaryDark = Color(0xFFAD5279);
  static const Color text = Color(0xFF713B53);
  static const Color textSecondary = Color(0xFF92576F);

  static const Color error = Color(0xFFB3261E);
  static const Color onDark = Color(0xFFFFFFFF);

  // Chart series, all drawn from the palette.
  static const List<Color> chartSeries = [
    primaryDark,
    primary,
    pastelPink,
    text,
    softPink,
  ];
}
