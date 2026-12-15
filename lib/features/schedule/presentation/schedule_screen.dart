import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';

/// Placeholder Schedule & Settings tab ready for Phase 4.
class ScheduleScreen extends StatelessWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: AppSpacing.screenPadding,
      children: [
        Card(
          child: Padding(
            padding: AppSpacing.cardPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Feeding Schedule & Settings', style: textTheme.titleLarge),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Daily feeding slots, portion calibration, auto water '
                  'refill toggle, and sync status will appear here in Phase 4.',
                  style: textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
