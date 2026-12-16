import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/alert_banner.dart';
import '../../../core/widgets/async_state_views.dart';
import '../../../core/widgets/status_badge.dart';
import '../../auth/data/auth_error_mapper.dart';
import '../../auth/providers/auth_providers.dart';
import '../../schedule/presentation/widgets/sync_status_badge.dart';
import '../../schedule/providers/config_providers.dart';
import '../domain/telemetry.dart';
import '../providers/feed_now_controller.dart';
import '../providers/telemetry_providers.dart';
import 'widgets/dispense_water_button.dart';
import 'widgets/feed_now_button.dart';
import 'widgets/food_gauge_card.dart';
import 'widgets/offline_banner.dart';
import 'widgets/silence_alarm_button.dart';
import 'widgets/water_fault_footer.dart';
import 'widgets/water_status_card.dart';

/// Home Dashboard displaying live feeder telemetry, presence/offline status,
/// food hopper level, and water bowl state aligned with Figma `04 Home`
/// (`5:115`) and `06 Home · Alerts` (`5:308`).
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telemetryAsync = ref.watch(telemetryProvider);
    final boundDeviceId = ref.watch(boundDeviceIdProvider).asData?.value;

    return telemetryAsync.when(
      loading: () => const LoadingView(
        message: 'Connecting to your feeder...',
      ),
      error: (error, _) => ErrorStateView(
        title: 'Unable to load feeder status',
        message: AuthErrorMapper.map(error),
        onRetry: () => ref.invalidate(telemetryProvider),
      ),
      data: (telemetry) {
        if (telemetry == null) {
          return EmptyStateView(
            icon: Icons.sensors_rounded,
            title: 'Waiting for your feeder',
            message: boundDeviceId != null
                ? 'No telemetry has been received from $boundDeviceId yet. '
                    'Power on your feeder or start the simulator to see live '
                    'food and water readings.'
                : 'No telemetry has been received from your feeder yet.',
            action: OutlinedButton.icon(
              onPressed: () => ref.invalidate(telemetryProvider),
              icon: const Icon(Icons.refresh_rounded, size: 20),
              label: const Text('Check again'),
            ),
          );
        }

        return _DashboardBody(
          telemetry: telemetry,
          boundDeviceId: boundDeviceId,
        );
      },
    );
  }
}

class _DashboardBody extends ConsumerWidget {
  const _DashboardBody({
    required this.telemetry,
    required this.boundDeviceId,
  });

  final Telemetry telemetry;
  final String? boundDeviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnline = ref.watch(isFeederOnlineProvider);
    final offlineChipLabel = ref.watch(offlineChipLabelProvider);
    final autoWaterEnabled =
        ref.watch(desiredConfigProvider).asData?.value.autoWaterEnabled ?? true;
    final motorBusy = ref.watch(motorBusyProvider);

    // Listened here, not in DispenseWaterButton: that button unmounts on FAULT,
    // which is exactly when the failure message arrives.
    ref.listen<FeedNowState>(dispenseWaterControllerProvider, (previous, next) {
      if (next.feedbackVersion != previous?.feedbackVersion &&
          next.feedbackMessage != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(next.feedbackMessage!)));
      }
    });

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            StatusBadge(
              label: isOnline ? 'Feeder online' : offlineChipLabel,
              tone: isOnline ? StatusTone.ok : StatusTone.neutral,
            ),
            if (isOnline && motorBusy)
              const StatusBadge(
                label: 'Motor busy',
                tone: StatusTone.primary,
              ),
            const SyncStatusBadge(),
            if (boundDeviceId != null && boundDeviceId!.isNotEmpty)
              StatusBadge(
                label: boundDeviceId!,
                tone: StatusTone.neutral,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (!isOnline) ...[
          const OfflineBanner(),
          const SizedBox(height: AppSpacing.md),
        ],
        if (telemetry.tiltAlertActive) ...[
          const AlertBanner(
            tone: AlertBannerTone.danger,
            icon: Icons.warning_amber_rounded,
            title: 'Feeder tipped over',
            message:
                'The buzzer is sounding. Set the feeder upright, then silence it.',
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (telemetry.buzzerActive) ...[
          const SilenceAlarmButton(),
          const SizedBox(height: AppSpacing.md),
        ],
        FoodGaugeCard(foodLevelPct: telemetry.foodLevelPct),
        const SizedBox(height: AppSpacing.md),
        WaterStatusCard(
          waterState: telemetry.waterState,
          autoWaterEnabled: autoWaterEnabled,
          motorBusy: motorBusy,
          footer: telemetry.waterState == WaterState.fault
              ? const WaterFaultFooter()
              : const DispenseWaterButton(),
        ),
        const SizedBox(height: AppSpacing.lg),
        const FeedNowButton(),
      ],
    );
  }
}
