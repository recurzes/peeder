import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Semantic tone variants for [AlertBanner] aligned with Figma `Alert Banner`
/// (`3:187`) on `06 Home · Alerts` (`5:308` Light / `6:640` Dark).
enum AlertBannerTone {
  /// Critical safety alert (e.g., Feeder tipped over).
  danger,

  /// Attention / low resource warning (e.g., Low food).
  warning,

  /// Connectivity / offline notice (e.g., Offline: running on local RTC).
  offline,
}

/// Reusable high-visibility alert banner with semantic tint, icon, bold title,
/// descriptive body copy, and an optional bottom [action] slot.
class AlertBanner extends StatelessWidget {
  const AlertBanner({
    super.key,
    required this.tone,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final AlertBannerTone tone;
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final statusColors = context.statusColors;

    final (Color bg, Color iconColor, Color titleColor) = switch (tone) {
      AlertBannerTone.danger => (
        statusColors.faultContainer,
        statusColors.fault,
        statusColors.fault,
      ),
      AlertBannerTone.warning => (
        statusColors.warningContainer,
        statusColors.warning,
        colorScheme.onSurface,
      ),
      AlertBannerTone.offline => (
        statusColors.surfaceAlt,
        statusColors.textMuted,
        colorScheme.onSurface,
      ),
    };

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppSpacing.borderRadiusLg,
      ),
      padding: AppSpacing.cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 22, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: textTheme.titleMedium?.copyWith(color: titleColor),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      message,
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
          if (action != null) ...[
            const SizedBox(height: 12),
            action!,
          ],
        ],
      ),
    );
  }
}
