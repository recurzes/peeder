import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/feeder_config.dart';

/// Portion size calibration card (`1–5` auger rotations) matching Figma
/// `07 Schedule & Settings` (`6:263` Light / `6:686` Dark).
class PortionSizeCard extends StatelessWidget {
  const PortionSizeCard({
    super.key,
    required this.rotations,
    required this.onChanged,
  });

  final int rotations;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final safeRotations = rotations.clamp(minRotations, maxRotations);
    final canDecrement = safeRotations > minRotations;
    final canIncrement = safeRotations < maxRotations;
    final steps = stepsFromRotations(safeRotations);
    final unitLabel = safeRotations == 1 ? 'rotation' : 'rotations';

    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final statusColors = context.statusColors;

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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: statusColors.primarySoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.rice_bowl_outlined,
                  size: 22,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Rotations per meal', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      'Each rotation drops about ¼ cup. Calibrate on your feeder.',
                      style: textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _StepperCircleButton(
                icon: Icons.remove_rounded,
                tooltip: 'Decrease rotations',
                backgroundColor: statusColors.surfaceAlt,
                foregroundColor: canDecrement
                    ? colorScheme.onSurface
                    : statusColors.textMuted.withValues(alpha: 0.45),
                onPressed: canDecrement
                    ? () => onChanged(safeRotations - 1)
                    : null,
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      '$safeRotations',
                      style: textTheme.displaySmall?.copyWith(
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$unitLabel · $steps steps',
                      style: textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
              _StepperCircleButton(
                icon: Icons.add_rounded,
                tooltip: 'Increase rotations',
                backgroundColor: canIncrement
                    ? colorScheme.primary
                    : statusColors.primarySoft,
                foregroundColor: canIncrement
                    ? colorScheme.onPrimary
                    : colorScheme.primary.withValues(alpha: 0.45),
                onPressed: canIncrement
                    ? () => onChanged(safeRotations + 1)
                    : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepperCircleButton extends StatelessWidget {
  const _StepperCircleButton({
    required this.icon,
    required this.tooltip,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, size: 22, color: foregroundColor),
          ),
        ),
      ),
    );
  }
}
