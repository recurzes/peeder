import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import '../data/log_repository.dart';
import '../domain/activity_log.dart';

/// Provides [LogRepository] backed by [firebaseDatabaseProvider].
final logRepositoryProvider = Provider<LogRepository>(
  (ref) => LogRepository(ref.watch(firebaseDatabaseProvider)),
);

/// Streams the latest 30 [ActivityLog] entries (newest-first) for the bound
/// feeder.
final activityLogsProvider = StreamProvider<List<ActivityLog>>((ref) {
  final deviceId = ref.watch(
    boundDeviceIdProvider.select((asyncId) => asyncId.asData?.value),
  );
  if (deviceId == null || deviceId.trim().isEmpty) {
    return Stream<List<ActivityLog>>.value(const <ActivityLog>[]);
  }
  return ref.watch(logRepositoryProvider).watchLogs(deviceId);
});

/// Manages the selected category filter chip on the Activity History tab.
class HistoryFilterNotifier extends Notifier<HistoryFilterCategory> {
  @override
  HistoryFilterCategory build() => HistoryFilterCategory.all;

  void select(HistoryFilterCategory category) {
    state = category;
  }
}

/// Active category filter chip (`All`, `Feeding`, `Water`, `Alerts`).
final historyFilterProvider =
    NotifierProvider<HistoryFilterNotifier, HistoryFilterCategory>(
      HistoryFilterNotifier.new,
    );

/// Injectable clock for formatting `"Today"` / `"Yesterday"` day headers in
/// tests.
final historyNowProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);
