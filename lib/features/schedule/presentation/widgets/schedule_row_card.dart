import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/schedule_slot.dart';

/// Individual daily feeding slot row matching Figma `Schedule Row` (`3:105`).
///
/// Tapping the card edits `(hour, minute)`; the switch toggles `enabled` in the
/// local draft; the delete button removes the slot (or communicates the 1-slot
/// minimum when [canDelete] is `false`).
class ScheduleRowCard extends StatelessWidget {
  const ScheduleRowCard({
    super.key,
    required this.slot,
    required this.canDelete,
    required this.onTapEdit,
    required this.onToggleEnabled,
    required this.onDelete,
  });

  final ScheduleSlot slot;
  final bool canDelete;
  final VoidCallback onTapEdit;
  final ValueChanged<bool> onToggleEnabled;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final statusColors = context.statusColors;

    final badgeBg = slot.enabled
        ? statusColors.primarySoft
        : statusColors.surfaceAlt;
    final badgeFg = slot.enabled ? colorScheme.primary : statusColors.textMuted;
    final timeColor = slot.enabled
        ? colorScheme.onSurface
        : statusColors.textMuted;
    final statusText = slot.enabled ? 'Enabled' : 'Paused';

    return Material(
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppSpacing.borderRadiusMd,
        side: BorderSide(color: statusColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTapEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.schedule_rounded,
                  size: 21,
                  color: badgeFg,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      slot.format12Hour(),
                      style: textTheme.titleMedium?.copyWith(
                        color: timeColor,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusText,
                      style: textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
              Switch(
                value: slot.enabled,
                onChanged: onToggleEnabled,
              ),
              IconButton(
                onPressed: onDelete,
                tooltip: canDelete
                    ? 'Delete feeding time'
                    : 'At least 1 feeding time is required',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: canDelete
                      ? statusColors.textMuted
                      : statusColors.textMuted.withValues(alpha: 0.35),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
