import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The five primary sections of the app.
enum AppTab {
  home('Home', Icons.home_outlined, Icons.home_rounded),
  library('Library', Icons.local_library_outlined, Icons.local_library_rounded),
  add('Add Book', Icons.add_circle_outline_rounded, Icons.add_circle_rounded),
  statistics('Statistics', Icons.insights_outlined, Icons.insights_rounded),
  profile('Profile', Icons.person_outline_rounded, Icons.person_rounded);

  const AppTab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class CurrentTabController extends Notifier<AppTab> {
  @override
  AppTab build() => AppTab.home;

  void select(AppTab tab) => state = tab;
}

final currentTabProvider = NotifierProvider<CurrentTabController, AppTab>(
  CurrentTabController.new,
);
