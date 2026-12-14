import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'status_badge.dart';

/// Temporary Phase 1 showcase verifying typography, spacing, and semantic
/// OK / Warning / Fault status cards before Phase 2 AuthGate replaces it.
class ThemePreviewScreen extends StatelessWidget {
  const ThemePreviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final statusColors = context.statusColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Peeder'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: AppSpacing.md),
            child: StatusBadge(
              label: 'Synced to Feeder',
              tone: StatusTone.ok,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: AppSpacing.screenPadding,
        children: [
          Text(
            'Design System Preview',
            style: textTheme.headlineMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Phase 1 foundation: Material 3 theme, spacing tokens, and semantic hardware statuses.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Status Badges', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          const Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              StatusBadge(label: 'Water OK', tone: StatusTone.ok),
              StatusBadge(label: 'Low Food (< 15%)', tone: StatusTone.warning),
              StatusBadge(
                label: 'Waiting for feeder',
                tone: StatusTone.warning,
                icon: Icons.sync_rounded,
              ),
              StatusBadge(label: 'Water FAULT', tone: StatusTone.fault),
              StatusBadge(
                label: 'Tilt Alert Active',
                tone: StatusTone.fault,
                icon: Icons.notifications_active_rounded,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Semantic Status Cards', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          _StatusSampleCard(
            title: 'Hopper Healthy (85%)',
            subtitle: 'Food level is well above the 15% low-food alert threshold.',
            badgeLabel: 'OK',
            tone: StatusTone.ok,
            borderColor: statusColors.ok,
          ),
          const SizedBox(height: AppSpacing.sm),
          _StatusSampleCard(
            title: 'Offline: running on local RTC',
            subtitle: 'Remote commands are paused until the feeder reconnects.',
            badgeLabel: 'Warning',
            tone: StatusTone.warning,
            borderColor: statusColors.warning,
          ),
          const SizedBox(height: AppSpacing.sm),
          _StatusSampleCard(
            title: 'Water Valve Timeout Fault',
            subtitle: 'Check the reservoir and bowl sensor, then tap Resume Auto Refill.',
            badgeLabel: 'Fault',
            tone: StatusTone.fault,
            borderColor: statusColors.fault,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Controls & Inputs', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          const TextField(
            decoration: InputDecoration(
              labelText: 'Email address',
              hintText: 'owner@peeder.test',
              prefixIcon: Icon(Icons.mail_outline_rounded),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.restaurant_rounded),
            label: const Text('Feed Now'),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.volume_off_rounded),
            label: const Text('Silence Alarm'),
          ),
        ],
      ),
    );
  }
}

class _StatusSampleCard extends StatelessWidget {
  const _StatusSampleCard({
    required this.title,
    required this.subtitle,
    required this.badgeLabel,
    required this.tone,
    required this.borderColor,
  });

  final String title;
  final String subtitle;
  final String badgeLabel;
  final StatusTone tone;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: AppSpacing.borderRadiusLg,
        side: BorderSide(color: borderColor.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: textTheme.titleMedium)),
                const SizedBox(width: AppSpacing.sm),
                StatusBadge(label: badgeLabel, tone: tone),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(subtitle, style: textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}
