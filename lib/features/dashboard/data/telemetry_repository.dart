import 'package:firebase_database/firebase_database.dart';

import '../../../core/constants/rtdb_paths.dart';
import '../domain/telemetry.dart';

/// Streams live feeder telemetry and Firebase server clock offset from RTDB.
class TelemetryRepository {
  TelemetryRepository(this._database);

  final FirebaseDatabase _database;

  /// Streams `/devices/{deviceId}/telemetry`, emitting `null` when the node
  /// has not been initialized by the ESP32 yet.
  Stream<Telemetry?> watchTelemetry(String deviceId) {
    return _database.ref(RtdbPaths.telemetry(deviceId)).onValue.map((event) {
      final value = event.snapshot.value;
      if (!event.snapshot.exists || value == null) {
        return null;
      }
      if (value is Map<Object?, Object?>) {
        return Telemetry.fromMap(value);
      }
      return null;
    });
  }

  /// Streams Firebase RTDB's `.info/serverTimeOffset` in milliseconds.
  Stream<int> watchServerTimeOffset() {
    return _database.ref(RtdbPaths.serverTimeOffset).onValue.map((event) {
      final value = event.snapshot.value;
      if (value is num) {
        return value.round();
      }
      return 0;
    });
  }
}
