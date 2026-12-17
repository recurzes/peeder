import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/peeder_buttons.dart';
import '../../../schedule/providers/config_providers.dart';
import '../../providers/feed_now_controller.dart';
import '../../providers/telemetry_providers.dart';

/// Prominent Home Dashboard **Feed Now** CTA matching Figma `04 Home` (`5:115`),
/// `05 Home · Dispensing` (`5:212`), and `06 Home · Alerts` (`5:308`).
///
/// Handles idle, dispensing/busy, and offline visual states and displays live
/// outcome feedback via both inline helper text and `SnackBar`.
class FeedNowButton extends ConsumerWidget {
  const FeedNowButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedState = ref.watch(feedNowControllerProvider);
    final isOnline = ref.watch(isFeederOnlineProvider);
    final motorBusy = ref.watch(motorBusyProvider);
    final waterPending = ref.watch(
      dispenseWaterControllerProvider.select((s) => s.isPending),
    );
    final isLowFood = ref.watch(
      telemetryProvider.select((t) => t.asData?.value?.isLowFood == true),
    );

    ref.listen<FeedNowState>(feedNowControllerProvider, (previous, next) {
      if (next.feedbackVersion != previous?.feedbackVersion &&
          next.feedbackMessage != null &&
          context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(next.feedbackMessage!)));
      }
    });

    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final statusColors = context.statusColors;

    final isDispensing = feedState.isPending || (isOnline && motorBusy);
    final isOfflineLocked = !isOnline && !feedState.isPending;

    final Widget button;
    final String caption;
    final Color captionColor;

    if (isOfflineLocked) {
      button = FilledButton(
        onPressed: null,
        style: FilledButton.styleFrom(
          disabledBackgroundColor: statusColors.surfaceAlt,
          disabledForegroundColor: statusColors.textMuted,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: AppSpacing.borderRadiusMd,
            side: BorderSide(color: statusColors.border),
          ),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.pets_rounded, size: 22),
            SizedBox(width: AppSpacing.sm),
            Text('Feeder offline'),
          ],
        ),
      );
      caption =
          feedState.feedbackMessage ??
          'Remote feeding is unavailable while offline';
      captionColor = _outcomeColor(feedState.outcome, statusColors);
    } else if (waterPending) {
      button = const PeederPrimaryButton(
        label: 'Feed now',
        icon: Icons.pets_rounded,
        onPressed: null,
      );
      caption = 'Available once the water refill finishes';
      captionColor = statusColors.textMuted;
    } else if (isDispensing) {
      button = FilledButton(
        onPressed: null,
        style: FilledButton.styleFrom(
          disabledBackgroundColor: statusColors.primarySoft,
          disabledForegroundColor: colorScheme.primary,
          minimumSize: const Size.fromHeight(52),
          shape: const RoundedRectangleBorder(
            borderRadius: AppSpacing.borderRadiusMd,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            const Text('Dispensing…'),
          ],
        ),
      );
      caption = 'Hang tight, the feeder is turning';
      captionColor = statusColors.textMuted;
    } else if (isLowFood) {
      button = const PeederPrimaryButton(
        label: 'Feed now',
        icon: Icons.pets_rounded,
        onPressed: null,
      );
      caption = 'Food is low. Refill the hopper to feed.';
      captionColor = statusColors.warning;
    } else {
      button = PeederPrimaryButton(
        label: 'Feed now',
        icon: Icons.pets_rounded,
        onPressed: () {
          ref.read(feedNowControllerProvider.notifier).triggerFeedNow();
        },
      );
      caption = feedState.feedbackMessage ?? 'Tap to dispense one portion now';
      captionColor = _outcomeColor(feedState.outcome, statusColors);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        button,
        const SizedBox(height: AppSpacing.sm),
        Text(
          caption,
          textAlign: TextAlign.center,
          style: textTheme.labelSmall?.copyWith(color: captionColor),
        ),
      ],
    );
  }

  Color _outcomeColor(FeedNowOutcome outcome, AppStatusColors statusColors) {
    return switch (outcome) {
      FeedNowOutcome.executed => statusColors.ok,
      FeedNowOutcome.expired || FeedNowOutcome.timedOut => statusColors.warning,
      FeedNowOutcome.error => statusColors.fault,
      FeedNowOutcome.idle || FeedNowOutcome.pending => statusColors.textMuted,
    };
  }
}
