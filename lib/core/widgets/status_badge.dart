import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Semantic severity levels aligned with Figma `Status Chip` (`2:159`) and
/// Peeder hardware/sync states.
enum StatusTone {
  /// Healthy / normal / synced (e.g., Feeder online, Good, Synced to Feeder).
  ok,

  /// Attention / transition / degraded (e.g., Low food, Waiting for feeder).
  warning,

  /// Critical fault / alert (e.g., Water FAULT, Tilt Alert Active).
  fault,

  /// Hydration / water status (e.g., Water OK, Refilling).
  water,

  /// Warm brand highlight (e.g., Motor busy, active filter).
  primary,

  /// Neutral / muted metadata (e.g., Offline · 4 min, Queued).
  neutral,
}

/// Compact pill chip displaying a semantic status dot (or optional icon) and
/// label matching Figma `Status Chip`.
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
    final colorScheme = Theme.of(context).colorScheme;

    final (Color bg, Color fg) = switch (tone) {
      StatusTone.ok => (statusColors.okContainer, statusColors.ok),
      StatusTone.warning => (
        statusColors.warningContainer,
        statusColors.warning,
      ),
      StatusTone.fault => (statusColors.faultContainer, statusColors.fault),
      StatusTone.water => (statusColors.waterContainer, statusColors.water),
      StatusTone.primary => (statusColors.primarySoft, colorScheme.primary),
      StatusTone.neutral => (statusColors.surfaceAlt, statusColors.textMuted),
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
          if (icon != null)
            Icon(icon, size: 14, color: fg)
          else
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: fg,
                shape: BoxShape.circle,
              ),
            ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}
