import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/rtdb_paths.dart';
import '../../auth/data/auth_error_mapper.dart';
import '../../auth/providers/auth_providers.dart';
import '../../schedule/domain/reported_state.dart';
import '../../schedule/providers/config_providers.dart';
import '../data/command_repository.dart';
import '../domain/telemetry.dart';
import 'telemetry_providers.dart';

/// Lifecycle outcome for the **Feed Now** manual dispense workflow.
enum FeedNowOutcome {
  idle,
  pending,
  executed,
  expired,
  timedOut,
  error,
}

/// Immutable state managed by [FeedNowController].
@immutable
class FeedNowState {
  const FeedNowState({
    this.pendingCommandId,
    this.isSending = false,
    this.outcome = FeedNowOutcome.idle,
    this.feedbackMessage,
    this.feedbackVersion = 0,
  });

  final String? pendingCommandId;
  final bool isSending;
  final FeedNowOutcome outcome;
  final String? feedbackMessage;
  final int feedbackVersion;

  /// `true` from the instant the user taps **Feed Now** until the command
  /// resolves (`EXECUTED`, `EXPIRED`, `timedOut`, or write `error`).
  bool get isPending => isSending || pendingCommandId != null;

  FeedNowState copyWith({
    String? pendingCommandId,
    bool clearPendingCommandId = false,
    bool? isSending,
    FeedNowOutcome? outcome,
    String? feedbackMessage,
    bool clearFeedbackMessage = false,
    int? feedbackVersion,
  }) {
    return FeedNowState(
      pendingCommandId: clearPendingCommandId
          ? null
          : (pendingCommandId ?? this.pendingCommandId),
      isSending: isSending ?? this.isSending,
      outcome: outcome ?? this.outcome,
      feedbackMessage: clearFeedbackMessage
          ? null
          : (feedbackMessage ?? this.feedbackMessage),
      feedbackVersion: feedbackVersion ?? this.feedbackVersion,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is FeedNowState &&
        other.pendingCommandId == pendingCommandId &&
        other.isSending == isSending &&
        other.outcome == outcome &&
        other.feedbackMessage == feedbackMessage &&
        other.feedbackVersion == feedbackVersion;
  }

  @override
  int get hashCode => Object.hash(
    pendingCommandId,
    isSending,
    outcome,
    feedbackMessage,
    feedbackVersion,
  );
}

/// Provides [CommandRepository] backed by [firebaseDatabaseProvider].
final commandRepositoryProvider = Provider<CommandRepository>(
  (ref) => CommandRepository(ref.watch(firebaseDatabaseProvider)),
);

/// Configurable failsafe unlock timeout (`35s` by default = 5s grace past the
/// 30s ESP32 command expiry window). Overridable in tests.
final feedNowTimeoutProvider = Provider<Duration>(
  (ref) => const Duration(seconds: PeederLimits.feedNowLockoutTimeoutSec),
);

/// Coordinates **Feed Now** command dispatch, double-tap/offline/busy lockouts,
/// `EXECUTED`/`EXPIRED` resolution from `reported_state/lastCommand`, and the
/// 35-second local safety timer.
class FeedNowController extends Notifier<FeedNowState> {
  Timer? _timeoutTimer;
  int _generation = 0;

  @protected
  Future<String> send(CommandRepository repository, String deviceId) =>
      repository.sendManualFeed(deviceId);

  // Both commands report through the single `reported_state/lastCommand`
  // slot, so only one may be in flight.
  // The feeder refuses to dispense when food is low but still reports
  // EXECUTED, so the app must not send it at all.
  @protected
  bool get canSend =>
      !ref.read(dispenseWaterControllerProvider).isPending &&
      ref.read(telemetryProvider).asData?.value?.isLowFood != true;

  @protected
  String get successMessage => 'Meal dispensed!';

  @protected
  Duration get timeout => ref.read(feedNowTimeoutProvider);

  @override
  FeedNowState build() {
    // Reset any pending command & timer whenever the bound feeder changes.
    ref.watch(boundDeviceIdProvider.select((asyncId) => asyncId.asData?.value));
    _generation++;
    _cancelTimer();

    ref.onDispose(() {
      _generation++;
      _cancelTimer();
    });

    ref.listen<LastCommandResult?>(lastCommandProvider, (previous, next) {
      _tryResolvePending(
        lastCommand: next,
        motorBusy: ref.read(motorBusyProvider),
      );
    });

    ref.listen<bool>(motorBusyProvider, (previous, next) {
      _tryResolvePending(
        lastCommand: ref.read(lastCommandProvider),
        motorBusy: next,
      );
    });

    return const FeedNowState();
  }

  /// Dispatches a one-shot `MANUAL_FEED` command when unlocked.
  ///
  /// Silently ignores taps while pending, offline, or while `motorBusy == true`
  /// so rapid double-taps can never trigger duplicate feeds.
  Future<void> triggerFeedNow() async {
    if (state.isPending) {
      return;
    }
    if (!ref.read(isFeederOnlineProvider) ||
        ref.read(motorBusyProvider) ||
        !canSend) {
      return;
    }

    final deviceId = ref.read(boundDeviceIdProvider).asData?.value;
    if (deviceId == null || deviceId.trim().isEmpty) {
      state = state.copyWith(
        outcome: FeedNowOutcome.error,
        feedbackMessage: 'No feeder is linked to your account.',
        feedbackVersion: state.feedbackVersion + 1,
      );
      return;
    }

    final activeGeneration = _generation;
    state = state.copyWith(
      isSending: true,
      clearPendingCommandId: true,
      outcome: FeedNowOutcome.pending,
      clearFeedbackMessage: true,
    );

    try {
      final commandId = await send(
        ref.read(commandRepositoryProvider),
        deviceId,
      );

      if (_generation != activeGeneration) {
        return;
      }

      state = state.copyWith(
        isSending: false,
        pendingCommandId: commandId,
        outcome: FeedNowOutcome.pending,
      );

      _startTimeoutTimer(activeGeneration);
      _tryResolvePending(
        lastCommand: ref.read(lastCommandProvider),
        motorBusy: ref.read(motorBusyProvider),
      );
    } on Object catch (error) {
      if (_generation != activeGeneration) {
        return;
      }
      _cancelTimer();
      state = state.copyWith(
        isSending: false,
        clearPendingCommandId: true,
        outcome: FeedNowOutcome.error,
        feedbackMessage: AuthErrorMapper.map(error),
        feedbackVersion: state.feedbackVersion + 1,
      );
    }
  }

  void _startTimeoutTimer(int activeGeneration) {
    _cancelTimer();
    _timeoutTimer = Timer(timeout, () {
      if (_generation != activeGeneration || state.pendingCommandId == null) {
        return;
      }
      _timeoutTimer = null;
      state = state.copyWith(
        isSending: false,
        clearPendingCommandId: true,
        outcome: FeedNowOutcome.timedOut,
        feedbackMessage: 'No response from feeder — command timed out.',
        feedbackVersion: state.feedbackVersion + 1,
      );
    });
  }

  void _tryResolvePending({
    required LastCommandResult? lastCommand,
    required bool motorBusy,
  }) {
    final pendingId = state.pendingCommandId;
    if (pendingId == null || lastCommand == null) {
      return;
    }
    if (lastCommand.commandId != pendingId) {
      return;
    }

    if (lastCommand.isExpired) {
      _cancelTimer();
      state = state.copyWith(
        isSending: false,
        clearPendingCommandId: true,
        outcome: FeedNowOutcome.expired,
        feedbackMessage: 'Command expired before the feeder received it.',
        feedbackVersion: state.feedbackVersion + 1,
      );
      return;
    }

    if (lastCommand.isExecuted && !motorBusy) {
      _cancelTimer();
      state = state.copyWith(
        isSending: false,
        clearPendingCommandId: true,
        outcome: FeedNowOutcome.executed,
        feedbackMessage: successMessage,
        feedbackVersion: state.feedbackVersion + 1,
      );
    }
  }

  void _cancelTimer() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
  }
}

/// Provides live **Feed Now** state and lockout/dispatch controls.
final feedNowControllerProvider =
    NotifierProvider<FeedNowController, FeedNowState>(
      FeedNowController.new,
    );

/// **Dispense water** reuses the Feed Now command lifecycle on the
/// `commands/manualWater` channel.
class DispenseWaterController extends FeedNowController {
  @override
  Future<String> send(CommandRepository repository, String deviceId) =>
      repository.sendManualWater(deviceId);

  @override
  bool get canSend =>
      !ref.read(feedNowControllerProvider).isPending &&
      ref.read(telemetryProvider).asData?.value?.waterState == WaterState.low;

  // A refill can run for 30s before the feeder reports back.
  @override
  Duration get timeout => super.timeout + const Duration(seconds: 25);

  // The feeder reports EXECUTED even when the 30s valve cutoff fired.
  @override
  String get successMessage =>
      ref.read(telemetryProvider).asData?.value?.waterState == WaterState.ok
      ? 'Water bowl refilled'
      : 'Bowl did not fill. Check the water reservoir.';
}

final dispenseWaterControllerProvider =
    NotifierProvider<DispenseWaterController, FeedNowState>(
      DispenseWaterController.new,
    );
