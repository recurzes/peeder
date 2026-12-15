import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../providers/silence_alarm_controller.dart';
import '../../providers/telemetry_providers.dart';

/// Full-width soft-danger **`"Silence alarm"`** button matching Figma
/// `06 Home · Alerts` (`5:308` Light / `6:640` Dark).
class SilenceAlarmButton extends ConsumerWidget {
  const SilenceAlarmButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final silenceState = ref.watch(silenceAlarmControllerProvider);
    final isOnline = ref.watch(isFeederOnlineProvider);
    final statusColors = context.statusColors;

    ref.listen<SilenceAlarmState>(silenceAlarmControllerProvider, (
      previous,
      next,
    ) {
      if (next.feedbackVersion != previous?.feedbackVersion &&
          next.feedbackMessage != null &&
          context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(next.feedbackMessage!)));
      }
    });

    final enabled = isOnline && !silenceState.isPending;

    return FilledButton(
      onPressed: enabled
          ? () {
              ref
                  .read(silenceAlarmControllerProvider.notifier)
                  .triggerSilenceAlarm();
            }
          : null,
      style: FilledButton.styleFrom(
        backgroundColor: statusColors.faultContainer,
        foregroundColor: statusColors.fault,
        disabledBackgroundColor: silenceState.isPending
            ? statusColors.faultContainer
            : statusColors.surfaceAlt,
        disabledForegroundColor: silenceState.isPending
            ? statusColors.fault
            : statusColors.textMuted,
        minimumSize: const Size.fromHeight(52),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppSpacing.borderRadiusMd,
          side: BorderSide(
            color: enabled || silenceState.isPending
                ? statusColors.fault.withValues(alpha: 0.25)
                : statusColors.border,
          ),
        ),
      ),
      child: silenceState.isPending
          ? Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: statusColors.fault,
                  ),
                ),
                const SizedBox(width: 10),
                const Text('Silencing…'),
              ],
            )
          : const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.volume_off_rounded, size: 22),
                SizedBox(width: AppSpacing.sm),
                Text('Silence alarm'),
              ],
            ),
    );
  }
}
