import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import '../data/config_repository.dart';
import '../domain/feeder_config.dart';
import '../domain/reported_state.dart';

/// Provides [ConfigRepository] backed by [firebaseDatabaseProvider].
final configRepositoryProvider = Provider<ConfigRepository>(
  (ref) => ConfigRepository(ref.watch(firebaseDatabaseProvider)),
);

/// Streams live [FeederConfig] from `/devices/{deviceId}/desired_config` for
/// the currently bound feeder.
final desiredConfigProvider = StreamProvider<FeederConfig>((ref) {
  final deviceId = ref.watch(
    boundDeviceIdProvider.select((asyncId) => asyncId.asData?.value),
  );
  if (deviceId == null || deviceId.trim().isEmpty) {
    return Stream<FeederConfig>.value(FeederConfig.defaults());
  }
  return ref.watch(configRepositoryProvider).watchDesiredConfig(deviceId);
});

/// Streams live [ReportedState] from `/devices/{deviceId}/reported_state` for
/// the currently bound feeder.
final reportedStateProvider = StreamProvider<ReportedState?>((ref) {
  final deviceId = ref.watch(
    boundDeviceIdProvider.select((asyncId) => asyncId.asData?.value),
  );
  if (deviceId == null || deviceId.trim().isEmpty) {
    return Stream<ReportedState?>.value(null);
  }
  return ref.watch(configRepositoryProvider).watchReportedState(deviceId);
});

/// Exposes `/devices/{deviceId}/reported_state/configSyncedAt`, or `null` if
/// unavailable.
final configSyncedAtProvider = Provider<int?>((ref) {
  return ref.watch(reportedStateProvider).asData?.value?.configSyncedAt;
});

/// Exposes `/devices/{deviceId}/reported_state/motorBusy` (defaults to `false`).
final motorBusyProvider = Provider<bool>((ref) {
  return ref.watch(reportedStateProvider).asData?.value?.motorBusy ?? false;
});

/// Exposes `/devices/{deviceId}/reported_state/lastCommand`, or `null` if no
/// command outcome has been reported yet.
final lastCommandProvider = Provider<LastCommandResult?>((ref) {
  return ref.watch(reportedStateProvider).asData?.value?.lastCommand;
});

/// Evaluates whether the feeder has acknowledged the latest saved
/// `desired_config` (`updatedAt > 0 && configSyncedAt == updatedAt`).
final isConfigSyncedProvider = Provider<bool>((ref) {
  final desiredUpdatedAt =
      ref.watch(desiredConfigProvider).asData?.value.updatedAt;
  final reportedConfigSyncedAt = ref.watch(configSyncedAtProvider);

  return isConfigSynced(
    desiredUpdatedAt: desiredUpdatedAt,
    reportedConfigSyncedAt: reportedConfigSyncedAt,
  );
});
