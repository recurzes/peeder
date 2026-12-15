import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/async_state_views.dart';
import '../../../core/widgets/peeder_buttons.dart';
import '../../../core/widgets/status_badge.dart';
import '../../auth/data/auth_error_mapper.dart';
import '../domain/feeder_config.dart';
import '../domain/schedule_slot.dart';
import '../domain/schedule_validation.dart';
import '../providers/config_providers.dart';
import '../providers/schedule_draft_notifier.dart';
import 'widgets/auto_refill_card.dart';
import 'widgets/portion_size_card.dart';
import 'widgets/schedule_row_card.dart';
import 'widgets/sync_status_badge.dart';

/// Schedule & Settings screen aligned with Figma `07 Schedule & Settings`
/// (`6:263` Light / `6:686` Dark).
class ScheduleScreen extends ConsumerWidget {
  const ScheduleScreen({super.key});

  void _showSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  TimeOfDay _suggestNextSlotTime(List<ScheduleSlot> slots) {
    const candidates = <TimeOfDay>[
      TimeOfDay(hour: 8, minute: 0),
      TimeOfDay(hour: 12, minute: 0),
      TimeOfDay(hour: 18, minute: 0),
      TimeOfDay(hour: 20, minute: 0),
      TimeOfDay(hour: 15, minute: 0),
      TimeOfDay(hour: 10, minute: 0),
    ];
    for (final candidate in candidates) {
      if (!hasDuplicateTime(
        slots,
        hour: candidate.hour,
        minute: candidate.minute,
      )) {
        return candidate;
      }
    }
    return const TimeOfDay(hour: 12, minute: 0);
  }

  Future<void> _addSlot(
    BuildContext context,
    WidgetRef ref,
    List<ScheduleSlot> currentSlots,
  ) async {
    if (!canAddSlot(currentSlots)) {
      _showSnackBar(
        context,
        'You can set at most $maxScheduleSlots feeding times.',
      );
      return;
    }

    final picked = await showTimePicker(
      context: context,
      initialTime: _suggestNextSlotTime(currentSlots),
    );
    if (picked == null || !context.mounted) {
      return;
    }

    final error = ref
        .read(scheduleDraftProvider.notifier)
        .addSlot(hour: picked.hour, minute: picked.minute);
    if (error != null) {
      _showSnackBar(context, error);
    }
  }

  Future<void> _editSlot(
    BuildContext context,
    WidgetRef ref,
    ScheduleSlot slot,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: slot.hour, minute: slot.minute),
    );
    if (picked == null || !context.mounted) {
      return;
    }

    final error = ref
        .read(scheduleDraftProvider.notifier)
        .updateSlotTime(slot.id, hour: picked.hour, minute: picked.minute);
    if (error != null) {
      _showSnackBar(context, error);
    }
  }

  void _deleteSlot(
    BuildContext context,
    WidgetRef ref,
    ScheduleSlot slot,
  ) {
    final error = ref.read(scheduleDraftProvider.notifier).deleteSlot(slot.id);
    if (error != null) {
      _showSnackBar(context, error);
    }
  }

  Future<void> _saveChanges(BuildContext context, WidgetRef ref) async {
    final result = await ref.read(scheduleDraftProvider.notifier).save();
    if (!context.mounted) {
      return;
    }

    if (result.success) {
      _showSnackBar(context, 'Settings saved — waiting for feeder to sync');
    } else if (result.errorMessage != null) {
      _showSnackBar(context, result.errorMessage!);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final configAsync = ref.watch(desiredConfigProvider);
    final draftState = ref.watch(scheduleDraftProvider);

    return configAsync.when(
      loading: () => const LoadingView(
        message: 'Loading feeding schedule...',
      ),
      error: (error, _) => ErrorStateView(
        title: 'Unable to load schedule',
        message: AuthErrorMapper.map(error),
        onRetry: () => ref.invalidate(desiredConfigProvider),
      ),
      data: (remoteConfig) {
        final draft =
            draftState.draft ??
            remoteConfig.copyWith(schedules: sortSchedules(remoteConfig.schedules));
        final slots = draft.sortedSchedules;
        final canAdd = canAddSlot(slots);
        final canDelete = canDeleteSlot(slots);
        final textTheme = Theme.of(context).textTheme;

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                const SyncStatusBadge(),
                if (draftState.isDirty)
                  const StatusBadge(
                    label: 'Unsaved changes',
                    tone: StatusTone.primary,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Feeding times', style: textTheme.titleMedium),
                Text(
                  '${slots.length} of $maxScheduleSlots',
                  style: textTheme.labelSmall,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (slots.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(
                  'No feeding times configured yet. Add at least one below.',
                  style: textTheme.bodyMedium,
                ),
              ),
            for (final slot in slots) ...[
              ScheduleRowCard(
                key: ValueKey<String>(slot.id),
                slot: slot,
                canDelete: canDelete,
                onTapEdit: () => _editSlot(context, ref, slot),
                onToggleEnabled: (enabled) {
                  ref
                      .read(scheduleDraftProvider.notifier)
                      .toggleSlot(slot.id, enabled);
                },
                onDelete: () => _deleteSlot(context, ref, slot),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            OutlinedButton(
              onPressed: canAdd && !draftState.isSaving
                  ? () => _addSlot(context, ref, slots)
                  : null,
              child: const Text('+ Add feeding time'),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Portion size', style: textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            PortionSizeCard(
              rotations: draft.rotations,
              onChanged: (rotations) {
                ref
                    .read(scheduleDraftProvider.notifier)
                    .setPortionRotations(rotations);
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Water', style: textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            AutoRefillCard(
              enabled: draft.autoWaterEnabled,
              onChanged: (enabled) {
                ref
                    .read(scheduleDraftProvider.notifier)
                    .setAutoWaterEnabled(enabled);
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            PeederPrimaryButton(
              label: 'Save changes',
              isLoading: draftState.isSaving,
              onPressed: () => _saveChanges(context, ref),
            ),
          ],
        );
      },
    );
  }
}
