import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../domain/telemetry.dart';

/// Displays the live water bowl state (`OK`, `LOW`, `REFILLING`, `FAULT`,
/// `UNKNOWN`, plus `Queued` when `motorBusy`) matching Figma's `"Water bowl"`
/// card (`04 Home` `5:115`, `05 Home · Dispensing` `5:212`, `06 Home · Alerts`
/// `5:308`).
class WaterStatusCard extends StatelessWidget {
  const WaterStatusCard({
    super.key,
    required this.waterState,
    this.autoWaterEnabled = true,
    this.motorBusy = false,
    this.footer,
  });

  final WaterState waterState;
  final bool autoWaterEnabled;
  final bool motorBusy;

  /// Optional bottom slot used by Phase 6 (`37 · feat/water-fault-resume`) to
  /// display troubleshooting copy and the `"Resume auto refill"` action.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final statusColors = context.statusColors;

    final (String chipLabel, StatusTone chipTone, String subtitle) =
        switch (waterState) {
          WaterState.ok => (
            'OK',
            StatusTone.water,
            autoWaterEnabled ? 'Auto refill is on' : 'Auto refill is off',
          ),
          WaterState.low when motorBusy => (
            'Queued',
            StatusTone.neutral,
            'Queued until feeding ends',
          ),
          WaterState.low => (
            'Low',
            StatusTone.warning,
            'Bowl level is low',
          ),
          WaterState.refilling => (
            'Refilling',
            StatusTone.water,
            'Refilling bowl...',
          ),
          WaterState.fault => (
            'Fault',
            StatusTone.fault,
            'Refill timed out (15 s)',
          ),
          WaterState.unknown => (
            'Unknown',
            StatusTone.neutral,
            'Status unavailable',
          ),
        };

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: AppSpacing.borderRadiusLg,
        border: Border.all(color: statusColors.border),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: AppColors.cardShadow,
            offset: Offset(0, 6),
            blurRadius: 18,
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: statusColors.waterContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.water_drop_outlined,
                  size: 22,
                  color: statusColors.water,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Water bowl', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(subtitle, style: textTheme.labelSmall),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              StatusBadge(label: chipLabel, tone: chipTone),
            ],
          ),
          if (footer != null) ...[
            const SizedBox(height: 14),
            footer!,
          ],
        ],
      ),
    );
  }
}
