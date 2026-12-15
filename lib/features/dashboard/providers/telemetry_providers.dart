import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import '../data/telemetry_repository.dart';
import '../domain/telemetry.dart';

/// Provides [TelemetryRepository] backed by [firebaseDatabaseProvider].
final telemetryRepositoryProvider = Provider<TelemetryRepository>(
  (ref) => TelemetryRepository(ref.watch(firebaseDatabaseProvider)),
);

/// Streams live [Telemetry] for the currently bound feeder, or `null` when
/// unlinked or before the feeder has written its first telemetry snapshot.
final telemetryProvider = StreamProvider<Telemetry?>((ref) {
  final deviceId = ref.watch(
    boundDeviceIdProvider.select((asyncId) => asyncId.asData?.value),
  );
  if (deviceId == null || deviceId.trim().isEmpty) {
    return Stream<Telemetry?>.value(null);
  }
  return ref.watch(telemetryRepositoryProvider).watchTelemetry(deviceId);
});

/// Streams `.info/serverTimeOffset` (milliseconds) from Firebase RTDB.
final serverTimeOffsetProvider = StreamProvider<int>((ref) {
  return ref.watch(telemetryRepositoryProvider).watchServerTimeOffset();
});

/// Periodic local clock ticker (every 5 seconds) used to re-evaluate telemetry
/// staleness even if the ESP32 loses power silently without emitting an event.
final dashboardClockProvider = StreamProvider<int>((ref) async* {
  yield DateTime.now().millisecondsSinceEpoch;
  yield* Stream<int>.periodic(
    const Duration(seconds: 5),
    (_) => DateTime.now().millisecondsSinceEpoch,
  );
});

/// Evaluates whether the bound feeder is online using `telemetry.isOnline` and
/// server-clock-adjusted `lastSeenAt` staleness (`<= 45s`).
///
/// Reused by Phase 5 (`FeedNowButton` lockouts) and Phase 6 (`Silence Alarm` /
/// `Resume Auto Refill`).
final isFeederOnlineProvider = Provider<bool>((ref) {
  final telemetry = ref.watch(telemetryProvider).asData?.value;
  final offsetMs = ref.watch(serverTimeOffsetProvider).asData?.value ?? 0;
  final nowMs =
      ref.watch(dashboardClockProvider).asData?.value ??
      DateTime.now().millisecondsSinceEpoch;

  return isTelemetryOnline(
    telemetry: telemetry,
    nowMs: nowMs,
    serverTimeOffsetMs: offsetMs,
  );
});

/// Formats the Figma offline chip label (e.g., `"Offline · 4 min"`).
final offlineChipLabelProvider = Provider<String>((ref) {
  final telemetry = ref.watch(telemetryProvider).asData?.value;
  final offsetMs = ref.watch(serverTimeOffsetProvider).asData?.value ?? 0;
  final nowMs =
      ref.watch(dashboardClockProvider).asData?.value ??
      DateTime.now().millisecondsSinceEpoch;

  return formatOfflineChipLabel(
    lastSeenAtMs: telemetry?.lastSeenAt,
    nowMs: nowMs,
    serverTimeOffsetMs: offsetMs,
  );
});
