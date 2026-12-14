import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Semantic severity levels aligned with Peeder hardware and sync states.
enum StatusTone {
  /// Healthy / normal / synced (e.g., food >= 15%, water OK, Synced to Feeder).
  ok,

  /// Attention / transition / degraded (e.g., low food, water LOW/REFILLING,
  /// Waiting for feeder, Offline).
  warning,

  /// Critical fault / alert (e.g., water FAULT, tilt alert active, error).
  fault,
}

/// Compact pill badge displaying semantic status color, icon, and label.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
  });

  final String label;
  final StatusTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final statusColors = context.statusColors;
    final (Color bg, Color fg, Color accent, IconData defaultIcon) =
        switch (tone) {
          StatusTone.ok => (
            statusColors.okContainer,
            statusColors.onOkContainer,
            statusColors.ok,
            Icons.check_circle_rounded,
          ),
          StatusTone.warning => (
            statusColors.warningContainer,
            statusColors.onWarningContainer,
            statusColors.warning,
            Icons.warning_amber_rounded,
          ),
          StatusTone.fault => (
            statusColors.faultContainer,
            statusColors.onFaultContainer,
            statusColors.fault,
            Icons.error_rounded,
          ),
        };

    return Container(
      padding: AppSpacing.chipPadding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppSpacing.borderRadiusFull,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon ?? defaultIcon, size: 16, color: accent),
          const SizedBox(width: AppSpacing.xs + 2),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
