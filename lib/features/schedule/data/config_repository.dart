import 'package:firebase_database/firebase_database.dart';

import '../../../core/constants/rtdb_paths.dart';
import '../domain/feeder_config.dart';
import '../domain/reported_state.dart';
import '../domain/schedule_validation.dart';

/// Reads and atomically writes `/devices/{deviceId}/desired_config`, and
/// streams `/devices/{deviceId}/reported_state` from Firebase RTDB.
class ConfigRepository {
  ConfigRepository(this._database);

  final FirebaseDatabase _database;

  /// Streams `/devices/{deviceId}/desired_config`, falling back to
  /// [FeederConfig.defaults] when the node has not been created yet.
  Stream<FeederConfig> watchDesiredConfig(String deviceId) {
    return _database.ref(RtdbPaths.desiredConfig(deviceId)).onValue.map((
      event,
    ) {
      final value = event.snapshot.value;
      if (!event.snapshot.exists || value == null) {
        return FeederConfig.defaults();
      }
      if (value is Map<Object?, Object?>) {
        return FeederConfig.fromMap(value);
      }
      return FeederConfig.defaults();
    });
  }

  /// Atomically writes the complete validated [config] to
  /// `/devices/{deviceId}/desired_config` in a single `update()` call with a
  /// fresh `ServerValue.timestamp` for `updatedAt`.
  Future<void> saveDesiredConfig(String deviceId, FeederConfig config) async {
    final validationError = validateConfig(config);
    if (validationError != null) {
      throw ArgumentError(validationError);
    }

    final sorted = sortSchedules(config.schedules);
    final payload = <String, Object?>{
      'schedules': sorted.map((slot) => slot.toMap()).toList(),
      'portionSteps': config.portionSteps,
      'autoWaterEnabled': config.autoWaterEnabled,
      'updatedAt': ServerValue.timestamp,
    };

    await _database.ref(RtdbPaths.desiredConfig(deviceId)).update(payload);
  }

  /// Streams `/devices/{deviceId}/reported_state`, emitting `null` when the
  /// device has not published reported state yet.
  Stream<ReportedState?> watchReportedState(String deviceId) {
    return _database.ref(RtdbPaths.reportedState(deviceId)).onValue.map((
      event,
    ) {
      final value = event.snapshot.value;
      if (!event.snapshot.exists || value == null) {
        return null;
      }
      if (value is Map<Object?, Object?>) {
        return ReportedState.fromMap(value);
      }
      return null;
    });
  }
}
