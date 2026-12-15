import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/rtdb_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/status_badge.dart';

/// Displays remaining hopper kibble percentage matching Figma's `"Food in hopper"`
/// card (`04 Home` `5:115` and `06 Home · Alerts` `5:308`).
class FoodGaugeCard extends StatelessWidget {
  const FoodGaugeCard({
    super.key,
    required this.foodLevelPct,
  });

  final int foodLevelPct;

  @override
  Widget build(BuildContext context) {
    final clampedPct = foodLevelPct.clamp(0, 100);
    final isLow = clampedPct < PeederLimits.lowFoodThresholdPct;

    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final statusColors = context.statusColors;

    final barColor = isLow ? statusColors.warning : colorScheme.primary;
    final subtitle = isLow ? 'Refill the hopper soon' : 'Plenty for today';
    final metricCaption = isLow ? 'below 15% alert threshold' : 'in dry hopper';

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
                    Text('Food in hopper', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(subtitle, style: textTheme.labelSmall),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              StatusBadge(
                label: isLow ? 'Low' : 'Good',
                tone: isLow ? StatusTone.warning : StatusTone.ok,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$clampedPct%',
                style: textTheme.displayLarge?.copyWith(
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  metricCaption,
                  style: textTheme.labelSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: AppSpacing.borderRadiusFull,
            child: LinearProgressIndicator(
              value: clampedPct / 100,
              minHeight: 10,
              backgroundColor: statusColors.surfaceAlt,
              color: barColor,
            ),
          ),
        ],
      ),
    );
  }
}
