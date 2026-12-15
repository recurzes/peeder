import 'package:material_ui/material_ui.dart';

/// Consistent spacing scale and border radii aligned with Figma
/// `Smart-Pet-Feeder-App-V1`.
abstract final class AppSpacing {
  // Base spacing scale
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  // Common layout insets
  static const EdgeInsets screenPadding = EdgeInsets.symmetric(
    horizontal: lg,
    vertical: md,
  );
  static const EdgeInsets cardPadding = EdgeInsets.all(md);
  static const EdgeInsets chipPadding = EdgeInsets.fromLTRB(10, 5, 12, 5);

  // Corner radii
  static const double radiusSm = 10;
  static const double radiusField = 14;
  static const double radiusMd = 16;
  static const double radiusLg = 20;
  static const double radiusFull = 999;

  static const BorderRadius borderRadiusSm = BorderRadius.all(
    Radius.circular(radiusSm),
  );
  static const BorderRadius borderRadiusField = BorderRadius.all(
    Radius.circular(radiusField),
  );
  static const BorderRadius borderRadiusMd = BorderRadius.all(
    Radius.circular(radiusMd),
  );
  static const BorderRadius borderRadiusLg = BorderRadius.all(
    Radius.circular(radiusLg),
  );
  static const BorderRadius borderRadiusFull = BorderRadius.all(
    Radius.circular(radiusFull),
  );
}
