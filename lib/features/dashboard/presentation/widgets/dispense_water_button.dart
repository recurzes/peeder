import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../schedule/providers/config_providers.dart';
import '../../domain/telemetry.dart';
import '../../providers/feed_now_controller.dart';
import '../../providers/telemetry_providers.dart';

/// One-tap manual bowl refill, shown in the water card when not in `FAULT`.
/// Outcome snackbars are shown by the dashboard, which outlives this widget.
class DispenseWaterButton extends ConsumerWidget {
  const DispenseWaterButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final water = ref.watch(dispenseWaterControllerProvider);
    final feedPending = ref.watch(
      feedNowControllerProvider.select((s) => s.isPending),
    );
    final isOnline = ref.watch(isFeederOnlineProvider);
    final motorBusy = ref.watch(motorBusyProvider);
    final waterState = ref.watch(telemetryProvider).asData?.value?.waterState;

    final refilling =
        water.isPending || (isOnline && waterState == WaterState.refilling);

    final String? blockedReason = switch (waterState) {
      _ when refilling => 'Filling until the bowl is full',
      _ when !isOnline => 'Unavailable while offline',
      _ when feedPending || motorBusy => 'Wait for the feeder to finish',
      WaterState.ok => 'Bowl is already full',
      WaterState.low => null,
      _ => 'Water level unavailable',
    };

    final statusColors = context.statusColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: blockedReason == null
              ? () => ref
                    .read(dispenseWaterControllerProvider.notifier)
                    .triggerFeedNow()
              : null,
          icon: water.isPending
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                )
              : const Icon(Icons.water_drop_outlined, size: 20),
          label: Text(refilling ? 'Refilling…' : 'Dispense water'),
        ),
        if (blockedReason != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            blockedReason,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: statusColors.textMuted),
          ),
        ],
      ],
    );
  }
}
