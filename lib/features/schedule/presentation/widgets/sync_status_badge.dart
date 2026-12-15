import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/status_badge.dart';
import '../../providers/config_providers.dart';

/// Live configuration sync status badge built on Figma's `Status Chip` (`2:159`).
///
/// Displays green **"Synced to Feeder"** when
/// `desired_config.updatedAt > 0 && reported_state.configSyncedAt == updatedAt`,
/// and amber **"Waiting for feeder"** otherwise.
class SyncStatusBadge extends ConsumerWidget {
  const SyncStatusBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final synced = ref.watch(isConfigSyncedProvider);
    return StatusBadge(
      label: synced ? 'Synced to Feeder' : 'Waiting for feeder',
      tone: synced ? StatusTone.ok : StatusTone.warning,
    );
  }
}
