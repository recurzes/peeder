import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../providers/telemetry_providers.dart';
import '../../providers/water_fault_resume_controller.dart';

/// Embedded troubleshooting guide and inline soft-amber **`"Resume auto refill"`**
/// button rendered inside `WaterStatusCard.footer` when `waterState == FAULT`,
/// matching Figma `06 Home · Alerts` (`5:308` Light / `6:640` Dark).
class WaterFaultFooter extends ConsumerWidget {
  const WaterFaultFooter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resumeState = ref.watch(waterFaultResumeControllerProvider);
    final isOnline = ref.watch(isFeederOnlineProvider);

    ref.listen<WaterFaultResumeState>(waterFaultResumeControllerProvider, (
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

    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final statusColors = context.statusColors;

    final enabled = isOnline && !resumeState.isRunning;
    final label = switch (resumeState.step) {
      WaterFaultResumeStep.resetting => 'Resetting…',
      WaterFaultResumeStep.resuming => 'Resuming…',
      _ => 'Resume auto refill',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Check the reservoir and the water sensor, then resume.',
          style: textTheme.labelSmall?.copyWith(
            fontSize: 13,
            height: 18 / 13,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: enabled
              ? () {
                  ref
                      .read(waterFaultResumeControllerProvider.notifier)
                      .resumeAutoRefill();
                }
              : null,
          style: FilledButton.styleFrom(
            backgroundColor: statusColors.primarySoft,
            foregroundColor: colorScheme.primary,
            disabledBackgroundColor: resumeState.isRunning
                ? statusColors.primarySoft
                : statusColors.surfaceAlt,
            disabledForegroundColor: resumeState.isRunning
                ? colorScheme.primary
                : statusColors.textMuted,
            minimumSize: const Size.fromHeight(46),
            elevation: 0,
            shape: const RoundedRectangleBorder(
              borderRadius: AppSpacing.borderRadiusField,
            ),
          ),
          child: resumeState.isRunning
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(label),
                  ],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.refresh_rounded, size: 20),
                    const SizedBox(width: AppSpacing.sm),
                    Text(label),
                  ],
                ),
        ),
      ],
    );
  }
}
