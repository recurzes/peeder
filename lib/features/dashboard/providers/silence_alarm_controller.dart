import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/rtdb_paths.dart';
import '../../auth/data/auth_error_mapper.dart';
import '../../auth/providers/auth_providers.dart';
import '../../schedule/domain/reported_state.dart';
import '../../schedule/providers/config_providers.dart';
import '../domain/telemetry.dart';
import 'feed_now_controller.dart';
import 'telemetry_providers.dart';

/// Lifecycle outcome for the **Silence Alarm** remote command flow.
enum SilenceAlarmOutcome {
  idle,
  pending,
  silenced,
  expired,
  timedOut,
  error,
}

/// Immutable state managed by [SilenceAlarmController].
@immutable
class SilenceAlarmState {
  const SilenceAlarmState({
    this.pendingCommandId,
    this.isSending = false,
    this.outcome = SilenceAlarmOutcome.idle,
    this.feedbackMessage,
    this.feedbackVersion = 0,
  });

  final String? pendingCommandId;
  final bool isSending;
  final SilenceAlarmOutcome outcome;
  final String? feedbackMessage;
  final int feedbackVersion;

  bool get isPending => isSending || pendingCommandId != null;

  SilenceAlarmState copyWith({
    String? pendingCommandId,
    bool clearPendingCommandId = false,
    bool? isSending,
    SilenceAlarmOutcome? outcome,
    String? feedbackMessage,
    bool clearFeedbackMessage = false,
    int? feedbackVersion,
  }) {
    return SilenceAlarmState(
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
}

/// Configurable failsafe timeout (`35s` by default) for silencing the buzzer.
final silenceAlarmTimeoutProvider = Provider<Duration>(
  (ref) => const Duration(seconds: PeederLimits.feedNowLockoutTimeoutSec),
);

/// Dispatches `SILENCE_ALARM` to `/devices/{deviceId}/commands/silenceAlarm`
/// and resolves cleanly when `telemetry/buzzerActive` clears, a matching
/// `reported_state/lastCommand` (`EXECUTED`/`EXPIRED`) arrives, or the timeout
/// elapses.
class SilenceAlarmController extends Notifier<SilenceAlarmState> {
  Timer? _timeoutTimer;
  int _generation = 0;

  @override
  SilenceAlarmState build() {
    ref.watch(boundDeviceIdProvider.select((asyncId) => asyncId.asData?.value));
    _generation++;
    _cancelTimer();

    ref.onDispose(() {
      _generation++;
      _cancelTimer();
    });

    ref.listen<AsyncValue<Telemetry?>>(telemetryProvider, (previous, next) {
      final telemetry = next.asData?.value;
      if (state.pendingCommandId != null &&
          telemetry != null &&
          !telemetry.buzzerActive) {
        _resolveSilenced();
      }
    });

    ref.listen<LastCommandResult?>(lastCommandProvider, (previous, next) {
      _tryResolveFromLastCommand(next);
    });

    return const SilenceAlarmState();
  }

  /// Sends a one-shot `SILENCE_ALARM` command if unlocked and feeder is online.
  Future<void> triggerSilenceAlarm() async {
    if (state.isPending) {
      return;
    }
    if (!ref.read(isFeederOnlineProvider)) {
      return;
    }

    final deviceId = ref.read(boundDeviceIdProvider).asData?.value;
    if (deviceId == null || deviceId.trim().isEmpty) {
      state = state.copyWith(
        outcome: SilenceAlarmOutcome.error,
        feedbackMessage: 'No feeder is linked to your account.',
        feedbackVersion: state.feedbackVersion + 1,
      );
      return;
    }

    final activeGeneration = _generation;
    state = state.copyWith(
      isSending: true,
      clearPendingCommandId: true,
      outcome: SilenceAlarmOutcome.pending,
      clearFeedbackMessage: true,
    );

    try {
      final commandId = await ref
          .read(commandRepositoryProvider)
          .sendSilenceAlarm(deviceId);

      if (_generation != activeGeneration) {
        return;
      }

      state = state.copyWith(
        isSending: false,
        pendingCommandId: commandId,
        outcome: SilenceAlarmOutcome.pending,
      );

      _startTimeoutTimer(activeGeneration);

      final currentTelemetry = ref.read(telemetryProvider).asData?.value;
      if (currentTelemetry != null && !currentTelemetry.buzzerActive) {
        _resolveSilenced();
        return;
      }
      _tryResolveFromLastCommand(ref.read(lastCommandProvider));
    } on Object catch (error) {
      if (_generation != activeGeneration) {
        return;
      }
      _cancelTimer();
      state = state.copyWith(
        isSending: false,
        clearPendingCommandId: true,
        outcome: SilenceAlarmOutcome.error,
        feedbackMessage: AuthErrorMapper.map(error),
        feedbackVersion: state.feedbackVersion + 1,
      );
    }
  }

  void _startTimeoutTimer(int activeGeneration) {
    _cancelTimer();
    final timeout = ref.read(silenceAlarmTimeoutProvider);
    _timeoutTimer = Timer(timeout, () {
      if (_generation != activeGeneration || state.pendingCommandId == null) {
        return;
      }
      _timeoutTimer = null;
      state = state.copyWith(
        isSending: false,
        clearPendingCommandId: true,
        outcome: SilenceAlarmOutcome.timedOut,
        feedbackMessage: 'No response from feeder — silence command timed out.',
        feedbackVersion: state.feedbackVersion + 1,
      );
    });
  }

  void _tryResolveFromLastCommand(LastCommandResult? lastCommand) {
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
        outcome: SilenceAlarmOutcome.expired,
        feedbackMessage:
            'Silence command expired before the feeder received it.',
        feedbackVersion: state.feedbackVersion + 1,
      );
      return;
    }

    if (lastCommand.isExecuted) {
      _resolveSilenced();
    }
  }

  void _resolveSilenced() {
    _cancelTimer();
    state = state.copyWith(
      isSending: false,
      clearPendingCommandId: true,
      outcome: SilenceAlarmOutcome.silenced,
      feedbackMessage: 'Alarm silenced.',
      feedbackVersion: state.feedbackVersion + 1,
    );
  }

  void _cancelTimer() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
  }
}

/// Provides live **Silence Alarm** state and dispatch controls.
final silenceAlarmControllerProvider =
    NotifierProvider<SilenceAlarmController, SilenceAlarmState>(
      SilenceAlarmController.new,
    );
