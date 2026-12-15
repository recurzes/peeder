import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_error_mapper.dart';
import '../../auth/providers/auth_providers.dart';
import '../../schedule/domain/feeder_config.dart';
import '../../schedule/providers/config_providers.dart';
import 'telemetry_providers.dart';

/// Progress steps for the two-step water `FAULT` recovery sequence
/// (`autoWaterEnabled: false` → wait for `configSyncedAt` → `autoWaterEnabled: true`).
enum WaterFaultResumeStep {
  idle,
  resetting,
  resuming,
  completed,
  timedOut,
  error,
}

/// Immutable state managed by [WaterFaultResumeController].
@immutable
class WaterFaultResumeState {
  const WaterFaultResumeState({
    this.step = WaterFaultResumeStep.idle,
    this.feedbackMessage,
    this.feedbackVersion = 0,
  });

  final WaterFaultResumeStep step;
  final String? feedbackMessage;
  final int feedbackVersion;

  bool get isRunning =>
      step == WaterFaultResumeStep.resetting ||
      step == WaterFaultResumeStep.resuming;

  WaterFaultResumeState copyWith({
    WaterFaultResumeStep? step,
    String? feedbackMessage,
    bool clearFeedbackMessage = false,
    int? feedbackVersion,
  }) {
    return WaterFaultResumeState(
      step: step ?? this.step,
      feedbackMessage: clearFeedbackMessage
          ? null
          : (feedbackMessage ?? this.feedbackMessage),
      feedbackVersion: feedbackVersion ?? this.feedbackVersion,
    );
  }
}

/// Timeout waiting for the feeder to acknowledge Step 1 (`autoWaterEnabled: false`).
final waterFaultSyncTimeoutProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 20),
);

/// Executes the canonical water `FAULT` recovery handshake:
/// 1. Atomically writes `desired_config` with `autoWaterEnabled: false`
/// 2. Waits (bounded by [waterFaultSyncTimeoutProvider]) until
///    `reported_state/configSyncedAt == desired_config/updatedAt`
/// 3. Atomically writes `desired_config` with `autoWaterEnabled: true`
class WaterFaultResumeController extends Notifier<WaterFaultResumeState> {
  Timer? _syncTimer;
  Completer<bool>? _syncWaiter;
  int _previousUpdatedAt = 0;
  int _generation = 0;

  @override
  WaterFaultResumeState build() {
    ref.watch(boundDeviceIdProvider.select((asyncId) => asyncId.asData?.value));
    _generation++;
    _cleanupWaiter();

    ref.onDispose(() {
      _generation++;
      _cleanupWaiter();
    });

    ref.listen<AsyncValue<FeederConfig>>(desiredConfigProvider, (prev, next) {
      _checkResetSynced();
    });

    ref.listen<int?>(configSyncedAtProvider, (prev, next) {
      _checkResetSynced();
    });

    return const WaterFaultResumeState();
  }

  /// Runs the two-step off → sync → on recovery sequence if online and idle.
  Future<void> resumeAutoRefill() async {
    if (state.isRunning) {
      return;
    }
    if (!ref.read(isFeederOnlineProvider)) {
      return;
    }

    final deviceId = ref.read(boundDeviceIdProvider).asData?.value;
    if (deviceId == null || deviceId.trim().isEmpty) {
      state = state.copyWith(
        step: WaterFaultResumeStep.error,
        feedbackMessage: 'No feeder is linked to your account.',
        feedbackVersion: state.feedbackVersion + 1,
      );
      return;
    }

    final baseConfig =
        ref.read(desiredConfigProvider).asData?.value ?? FeederConfig.defaults();
    final activeGeneration = _generation;
    _previousUpdatedAt = baseConfig.updatedAt;

    state = state.copyWith(
      step: WaterFaultResumeStep.resetting,
      clearFeedbackMessage: true,
    );

    final waiter = Completer<bool>();
    _syncWaiter = waiter;
    final timeout = ref.read(waterFaultSyncTimeoutProvider);
    _syncTimer = Timer(timeout, () {
      if (_generation == activeGeneration && !waiter.isCompleted) {
        waiter.complete(false);
      }
    });

    try {
      final configRepo = ref.read(configRepositoryProvider);
      await configRepo.saveDesiredConfig(
        deviceId,
        baseConfig.copyWith(autoWaterEnabled: false),
      );

      if (_generation != activeGeneration) {
        _cleanupWaiter();
        return;
      }

      _checkResetSynced();
      final synced = await waiter.future;
      _cleanupWaiter();

      if (_generation != activeGeneration) {
        return;
      }

      if (!synced) {
        state = state.copyWith(
          step: WaterFaultResumeStep.timedOut,
          feedbackMessage:
              'Feeder did not confirm reset in time. Check connection and try again.',
          feedbackVersion: state.feedbackVersion + 1,
        );
        return;
      }

      state = state.copyWith(step: WaterFaultResumeStep.resuming);

      final latestConfig =
          ref.read(desiredConfigProvider).asData?.value ?? baseConfig;
      await configRepo.saveDesiredConfig(
        deviceId,
        latestConfig.copyWith(autoWaterEnabled: true),
      );

      if (_generation != activeGeneration) {
        return;
      }

      state = state.copyWith(
        step: WaterFaultResumeStep.completed,
        feedbackMessage:
            'Auto refill resumed — waiting for feeder to clear fault.',
        feedbackVersion: state.feedbackVersion + 1,
      );
    } on Object catch (error) {
      _cleanupWaiter();
      if (_generation != activeGeneration) {
        return;
      }
      state = state.copyWith(
        step: WaterFaultResumeStep.error,
        feedbackMessage: AuthErrorMapper.map(error),
        feedbackVersion: state.feedbackVersion + 1,
      );
    }
  }

  void _checkResetSynced() {
    final waiter = _syncWaiter;
    if (waiter == null || waiter.isCompleted) {
      return;
    }
    final desired = ref.read(desiredConfigProvider).asData?.value;
    final syncedAt = ref.read(configSyncedAtProvider);
    if (desired == null || syncedAt == null) {
      return;
    }
    if (!desired.autoWaterEnabled &&
        desired.updatedAt > 0 &&
        desired.updatedAt != _previousUpdatedAt &&
        syncedAt == desired.updatedAt) {
      waiter.complete(true);
    }
  }

  void _cleanupWaiter() {
    _syncTimer?.cancel();
    _syncTimer = null;
    final waiter = _syncWaiter;
    _syncWaiter = null;
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete(false);
    }
  }
}

/// Provides live state and actions for the water `FAULT` recovery workflow.
final waterFaultResumeControllerProvider =
    NotifierProvider<WaterFaultResumeController, WaterFaultResumeState>(
      WaterFaultResumeController.new,
    );
