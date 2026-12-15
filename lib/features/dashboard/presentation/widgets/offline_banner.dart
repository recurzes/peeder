import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';

/// Displays the `"Offline: running on local RTC"` banner matching Figma
/// `Alert Banner` (`3:187`) on `06 Home · Alerts` (`5:308`).
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final statusColors = context.statusColors;

    return Container(
      decoration: BoxDecoration(
        color: statusColors.surfaceAlt,
        borderRadius: AppSpacing.borderRadiusLg,
      ),
      padding: AppSpacing.cardPadding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.wifi_off_rounded,
              size: 22,
              color: statusColors.textMuted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Offline: running on local RTC',
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Scheduled meals still run. Feed Now is paused until the '
                  'feeder reconnects.',
                  style: textTheme.labelSmall?.copyWith(
                    fontSize: 13,
                    height: 18 / 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
