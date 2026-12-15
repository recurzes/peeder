import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_error_mapper.dart';
import '../../auth/providers/auth_providers.dart';
import '../domain/feeder_config.dart';
import '../domain/schedule_slot.dart';
import '../domain/schedule_validation.dart';
import 'config_providers.dart';

/// Result returned by [ScheduleDraftNotifier.save].
@immutable
class SaveConfigResult {
  const SaveConfigResult._({
    required this.success,
    this.errorMessage,
  });

  const SaveConfigResult.ok() : this._(success: true);

  const SaveConfigResult.failure(String message)
    : this._(success: false, errorMessage: message);

  final bool success;
  final String? errorMessage;
}

/// Immutable state for the local editable Schedule & Settings draft.
@immutable
class ScheduleDraftState {
  const ScheduleDraftState({
    this.draft,
    this.syncedBase,
    this.isSaving = false,
  });

  final FeederConfig? draft;
  final FeederConfig? syncedBase;
  final bool isSaving;

  /// `true` when the local editable draft differs from the last loaded/saved
  /// remote `desired_config`.
  bool get isDirty {
    if (draft == null || syncedBase == null) {
      return false;
    }
    return !draft!.hasSameSettingsAs(syncedBase!);
  }

  ScheduleDraftState copyWith({
    FeederConfig? draft,
    FeederConfig? syncedBase,
    bool? isSaving,
  }) {
    return ScheduleDraftState(
      draft: draft ?? this.draft,
      syncedBase: syncedBase ?? this.syncedBase,
      isSaving: isSaving ?? this.isSaving,
    );
  }
}

/// Manages local editable draft state for `/devices/{deviceId}/desired_config`
/// so users can modify multiple slots, portions, and toggles before committing
/// one atomic write to Firebase RTDB.
class ScheduleDraftNotifier extends Notifier<ScheduleDraftState> {
  @override
  ScheduleDraftState build() {
    // Reset local draft automatically when the bound feeder changes or signs out.
    ref.watch(boundDeviceIdProvider.select((asyncId) => asyncId.asData?.value));

    ref.listen<AsyncValue<FeederConfig>>(
      desiredConfigProvider,
      (previous, next) {
        final remote = next.asData?.value;
        if (remote != null) {
          _onRemoteConfig(remote);
        }
      },
    );

    final initialRemote = ref.read(desiredConfigProvider).asData?.value;
    if (initialRemote != null) {
      final normalized = _normalize(initialRemote);
      return ScheduleDraftState(
        draft: normalized,
        syncedBase: normalized,
      );
    }

    return const ScheduleDraftState();
  }

  void _onRemoteConfig(FeederConfig remote) {
    final normalized = _normalize(remote);
    if (state.draft == null || !state.isDirty) {
      state = state.copyWith(
        draft: normalized,
        syncedBase: normalized,
      );
    } else {
      // Preserve in-progress user edits while keeping the synced baseline fresh.
      state = state.copyWith(syncedBase: normalized);
    }
  }

  FeederConfig _normalize(FeederConfig config) {
    return config.copyWith(schedules: sortSchedules(config.schedules));
  }

  /// Toggles an individual feeding slot on or off in the local draft.
  void toggleSlot(String slotId, bool enabled) {
    final current = state.draft;
    if (current == null) {
      return;
    }
    final updated = current.schedules
        .map((slot) => slot.id == slotId ? slot.copyWith(enabled: enabled) : slot)
        .toList();
    state = state.copyWith(
      draft: current.copyWith(schedules: sortSchedules(updated)),
    );
  }

  /// Adds a new feeding slot to the local draft.
  ///
  /// Returns `null` on success or a user-readable validation message if blocked
  /// by the 6-slot limit or duplicate-time rule.
  String? addSlot({required int hour, required int minute}) {
    final current = state.draft;
    if (current == null) {
      return 'Schedule is still loading. Please try again.';
    }
    if (!canAddSlot(current.schedules)) {
      return 'You can set at most $maxScheduleSlots feeding times.';
    }
    if (hasDuplicateTime(current.schedules, hour: hour, minute: minute)) {
      final label = formatScheduleTime12Hour(hour: hour, minute: minute);
      return 'A feeding time at $label already exists.';
    }

    final nextSlot = ScheduleSlot(
      id: generateNextSlotId(current.schedules),
      hour: hour,
      minute: minute,
      enabled: true,
    );
    final updated = sortSchedules(<ScheduleSlot>[...current.schedules, nextSlot]);
    state = state.copyWith(draft: current.copyWith(schedules: updated));
    return null;
  }

  /// Updates an existing slot's `(hour, minute)` in the local draft.
  ///
  /// Returns `null` on success or a user-readable validation message if the new
  /// time collides with another slot.
  String? updateSlotTime(
    String slotId, {
    required int hour,
    required int minute,
  }) {
    final current = state.draft;
    if (current == null) {
      return 'Schedule is still loading. Please try again.';
    }
    if (hasDuplicateTime(
      current.schedules,
      hour: hour,
      minute: minute,
      excludeSlotId: slotId,
    )) {
      final label = formatScheduleTime12Hour(hour: hour, minute: minute);
      return 'A feeding time at $label already exists.';
    }

    final updated = current.schedules
        .map(
          (slot) => slot.id == slotId
              ? slot.copyWith(hour: hour, minute: minute)
              : slot,
        )
        .toList();
    state = state.copyWith(
      draft: current.copyWith(schedules: sortSchedules(updated)),
    );
    return null;
  }

  /// Deletes a slot from the local draft while enforcing the minimum 1-slot rule.
  ///
  /// Returns `null` on success or a user-readable message if blocked.
  String? deleteSlot(String slotId) {
    final current = state.draft;
    if (current == null) {
      return 'Schedule is still loading. Please try again.';
    }
    if (!canDeleteSlot(current.schedules)) {
      return 'At least $minScheduleSlots feeding time is required.';
    }

    final updated = current.schedules
        .where((slot) => slot.id != slotId)
        .toList();
    state = state.copyWith(
      draft: current.copyWith(schedules: sortSchedules(updated)),
    );
    return null;
  }

  /// Updates meal portion size in rotations (`1..5`), stored as `portionSteps`.
  void setPortionRotations(int rotations) {
    final current = state.draft;
    if (current == null) {
      return;
    }
    final nextSteps = stepsFromRotations(rotations);
    state = state.copyWith(
      draft: current.copyWith(portionSteps: nextSteps),
    );
  }

  /// Toggles `autoWaterEnabled` in the local draft.
  void setAutoWaterEnabled(bool enabled) {
    final current = state.draft;
    if (current == null) {
      return;
    }
    state = state.copyWith(
      draft: current.copyWith(autoWaterEnabled: enabled),
    );
  }

  /// Reverts unsaved local draft edits back to the last loaded remote config.
  void discardChanges() {
    final base = state.syncedBase;
    if (base == null) {
      return;
    }
    state = state.copyWith(draft: _normalize(base));
  }

  /// Validates the current draft and atomically saves it to
  /// `/devices/{deviceId}/desired_config` with a fresh `ServerValue.timestamp`.
  Future<SaveConfigResult> save() async {
    if (state.isSaving) {
      return const SaveConfigResult.failure('Save already in progress.');
    }

    final current = state.draft;
    if (current == null) {
      return const SaveConfigResult.failure(
        'Schedule has not finished loading yet.',
      );
    }

    final validationError = validateConfig(current);
    if (validationError != null) {
      return SaveConfigResult.failure(validationError);
    }

    final deviceId = ref.read(boundDeviceIdProvider).asData?.value;
    if (deviceId == null || deviceId.trim().isEmpty) {
      return const SaveConfigResult.failure(
        'No feeder is linked to your account.',
      );
    }

    final normalizedDraft = _normalize(current);
    state = state.copyWith(draft: normalizedDraft, isSaving: true);

    try {
      await ref
          .read(configRepositoryProvider)
          .saveDesiredConfig(deviceId, normalizedDraft);

      // Keep the saved draft as the new baseline so incoming RTDB echoes stay
      // cleanly synced without clearing user edits on failure.
      state = state.copyWith(
        draft: normalizedDraft,
        syncedBase: normalizedDraft,
        isSaving: false,
      );
      return const SaveConfigResult.ok();
    } on Object catch (error) {
      state = state.copyWith(isSaving: false);
      return SaveConfigResult.failure(AuthErrorMapper.map(error));
    }
  }
}

/// Provides the local editable Schedule & Settings draft state.
final scheduleDraftProvider =
    NotifierProvider<ScheduleDraftNotifier, ScheduleDraftState>(
      ScheduleDraftNotifier.new,
    );
