import 'package:firebase_database/firebase_database.dart';

import '../../../core/constants/rtdb_paths.dart';
import '../domain/activity_log.dart';

/// Streams the latest device activity logs from `/devices/{deviceId}/logs`
/// using the indexed `orderByChild('timestamp').limitToLast(30)` query.
class LogRepository {
  LogRepository(this._database);

  final FirebaseDatabase _database;

  /// Streams the most recent [limit] logs (default `30`), sorted newest-first.
  Stream<List<ActivityLog>> watchLogs(
    String deviceId, {
    int limit = PeederLimits.historyLogLimit,
  }) {
    return _database
        .ref(RtdbPaths.logs(deviceId))
        .orderByChild('timestamp')
        .limitToLast(limit)
        .onValue
        .map((event) {
          if (!event.snapshot.exists || event.snapshot.value == null) {
            return const <ActivityLog>[];
          }
          final entries = <ActivityLog>[];
          for (final child in event.snapshot.children) {
            final value = child.value;
            if (value is Map<Object?, Object?>) {
              entries.add(ActivityLog.fromMap(child.key ?? '', value));
            }
          }
          return sortLogsNewestFirst(entries);
        });
  }
}
