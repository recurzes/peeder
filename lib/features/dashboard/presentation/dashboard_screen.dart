import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/status_badge.dart';
import '../../auth/providers/auth_providers.dart';

/// Placeholder Dashboard tab ready for Phase 3 live telemetry and Feed Now.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final boundDeviceId = ref.watch(boundDeviceIdProvider).asData?.value;

    return ListView(
      padding: AppSpacing.screenPadding,
      children: [
        if (boundDeviceId != null) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: StatusBadge(
              label: 'Linked: $boundDeviceId',
              tone: StatusTone.ok,
              icon: Icons.link_rounded,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        Card(
          child: Padding(
            padding: AppSpacing.cardPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Feeder Dashboard', style: textTheme.titleLarge),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Live food level, water bowl state, offline status, and '
                  'Feed Now controls will appear here in Phase 3.',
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
