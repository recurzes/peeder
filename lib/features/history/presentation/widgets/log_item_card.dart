import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/activity_log.dart';

/// Individual event log row matching Figma `Log Item` (`3:160`) on `08 History`
/// (`6:380` Light / `6:731` Dark).
class LogItemCard extends StatelessWidget {
  const LogItemCard({
    super.key,
    required this.log,
  });

  final ActivityLog log;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final statusColors = context.statusColors;

    final (IconData icon, Color badgeBg, Color badgeFg) = switch (log.type) {
      ActivityLogType.feedManual => (
        Icons.pets_rounded,
        statusColors.primarySoft,
        colorScheme.primary,
      ),
      ActivityLogType.feedScheduled => (
        Icons.schedule_rounded,
        statusColors.primarySoft,
        colorScheme.primary,
      ),
      ActivityLogType.waterRefilled => (
        Icons.water_drop_outlined,
        statusColors.waterContainer,
        statusColors.water,
      ),
      ActivityLogType.alertLowFood => (
        Icons.inventory_2_outlined,
        statusColors.warningContainer,
        statusColors.warning,
      ),
      ActivityLogType.alertTilt => (
        Icons.warning_amber_rounded,
        statusColors.faultContainer,
        statusColors.fault,
      ),
      ActivityLogType.alertValveTimeout => (
        Icons.error_outline_rounded,
        statusColors.faultContainer,
        statusColors.fault,
      ),
      ActivityLogType.unknown => (
        Icons.info_outline_rounded,
        statusColors.surfaceAlt,
        statusColors.textMuted,
      ),
    };

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: AppSpacing.borderRadiusMd,
        border: Border.all(color: statusColors.border),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, size: 21, color: badgeFg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  log.type.displayTitle,
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  log.message,
                  style: textTheme.labelSmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            formatLogTime12Hour(log.localDateTime),
            style: textTheme.labelSmall?.copyWith(
              fontFeatures: const <FontFeature>[
                FontFeature.tabularFigures(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
