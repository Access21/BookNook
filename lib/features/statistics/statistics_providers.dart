import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import 'data/stats_repository.dart';
import 'domain/reading_stats.dart';

final statsRepositoryProvider = Provider<StatsRepository>(
  (ref) => StatsRepository(ref.watch(appDatabaseProvider)),
);

/// Home dashboard figures, recalculated after every data change.
final dashboardStatsProvider = FutureProvider<DashboardStats>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(statsRepositoryProvider).dashboard(DateTime.now());
});

/// Statistics screen figures, recalculated after every data change.
final statisticsProvider = FutureProvider<LibraryStatistics>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(statsRepositoryProvider).statistics(DateTime.now());
});
