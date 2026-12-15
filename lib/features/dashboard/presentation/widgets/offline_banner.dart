import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/alert_banner.dart';

/// Displays the `"Offline: running on local RTC"` banner matching Figma
/// `Alert Banner` (`3:187`) on `06 Home · Alerts` (`5:308`).
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return const AlertBanner(
      tone: AlertBannerTone.offline,
      icon: Icons.wifi_off_rounded,
      title: 'Offline: running on local RTC',
      message:
          'Scheduled meals still run. Feed Now is paused until the feeder '
          'reconnects.',
    );
  }
}
