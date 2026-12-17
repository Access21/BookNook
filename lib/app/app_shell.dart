import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_spacing.dart';
import '../features/dashboard/presentation/dashboard_screen.dart';
import '../features/library/presentation/add_book_screen.dart';
import '../features/library/presentation/library_screen.dart';
import '../features/settings/presentation/profile_screen.dart';
import '../features/statistics/presentation/statistics_screen.dart';
import '../shared/widgets/app_logo.dart';
import 'navigation.dart';

/// The app frame: a bottom navigation bar on phones and a navigation rail
/// on tablets and in landscape.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  /// Tabs are built the first time they are opened and then kept alive, so
  /// scroll positions and form input survive switching tabs.
  final Set<AppTab> _opened = {AppTab.home};

  Widget _pageFor(AppTab tab) => switch (tab) {
    AppTab.home => const DashboardScreen(),
    AppTab.library => const LibraryScreen(),
    AppTab.add => const AddBookScreen(),
    AppTab.statistics => const StatisticsScreen(),
    AppTab.profile => const ProfileScreen(),
  };

  void _select(int index) {
    ref.read(currentTabProvider.notifier).select(AppTab.values[index]);
  }

  @override
  Widget build(BuildContext context) {
    final tab = ref.watch(currentTabProvider);
    _opened.add(tab);

    final body = IndexedStack(
      index: tab.index,
      children: [
        for (final t in AppTab.values)
          _opened.contains(t) ? _pageFor(t) : const SizedBox.shrink(),
      ],
    );

    return PopScope(
      canPop: tab == AppTab.home,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          ref.read(currentTabProvider.notifier).select(AppTab.home);
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          if (width < AppBreakpoints.rail) {
            return Scaffold(
              body: body,
              bottomNavigationBar: NavigationBar(
                selectedIndex: tab.index,
                onDestinationSelected: _select,
                destinations: [
                  for (final t in AppTab.values)
                    NavigationDestination(
                      icon: Icon(t.icon),
                      selectedIcon: Icon(t.selectedIcon),
                      label: t.label,
                    ),
                ],
              ),
            );
          }

          final extended = width >= AppBreakpoints.extendedRail;
          return Scaffold(
            body: Row(
              children: [
                SafeArea(
                  right: false,
                  child: NavigationRail(
                    extended: extended,
                    minExtendedWidth: 200,
                    labelType: extended
                        ? NavigationRailLabelType.none
                        : NavigationRailLabelType.all,
                    selectedIndex: tab.index,
                    onDestinationSelected: _select,
                    groupAlignment: -0.85,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.lg,
                      ),
                      child: AppLogo(size: extended ? 48 : 40),
                    ),
                    destinations: [
                      for (final t in AppTab.values)
                        NavigationRailDestination(
                          icon: Icon(t.icon),
                          selectedIcon: Icon(t.selectedIcon),
                          label: Text(t.label),
                        ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            ),
          );
        },
      ),
    );
  }
}
