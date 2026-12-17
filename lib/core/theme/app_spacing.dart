import 'package:flutter/widgets.dart';

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Content never stretches wider than this on tablets.
  static const double maxContentWidth = 1100;
  static const double maxFormWidth = 720;

  static const EdgeInsets screen = EdgeInsets.fromLTRB(lg, sm, lg, xl);
}

abstract final class AppRadii {
  static const double sm = 10;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 28;

  static const BorderRadius card = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius chip = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius cover = BorderRadius.all(Radius.circular(sm));
}

abstract final class AppBreakpoints {
  /// Below this width the app uses a bottom navigation bar.
  static const double rail = 600;

  /// From this width the navigation rail shows full labels.
  static const double extendedRail = 1100;
}
