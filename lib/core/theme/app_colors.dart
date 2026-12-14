import 'package:material_ui/material_ui.dart';

/// Core brand and semantic color tokens for Peeder V1.
abstract final class AppColors {
  // Brand palette
  static const Color primary = Color(0xFF0D7C66);
  static const Color primaryDark = Color(0xFF095747);
  static const Color secondary = Color(0xFF2E6F95);
  static const Color surface = Color(0xFFF6F8F7);
  static const Color surfaceCard = Color(0xFFFFFFFF);
  static const Color outline = Color(0xFFD5DFDC);
  static const Color inkPrimary = Color(0xFF14211E);
  static const Color inkSecondary = Color(0xFF4F625D);

  // Semantic status: OK / Healthy / Synced
  static const Color ok = Color(0xFF15803D);
  static const Color okContainer = Color(0xFFDCFCE7);
  static const Color onOkContainer = Color(0xFF14532D);

  // Semantic status: Warning / Attention / Transition / Offline
  static const Color warning = Color(0xFFB45309);
  static const Color warningContainer = Color(0xFFFEF3C7);
  static const Color onWarningContainer = Color(0xFF78350F);

  // Semantic status: Fault / Critical Alert / Error
  static const Color fault = Color(0xFFB91C1C);
  static const Color faultContainer = Color(0xFFFEE2E2);
  static const Color onFaultContainer = Color(0xFF7F1D1D);
}

/// Semantic status color tokens exposed via [ThemeData.extensions].
///
/// Use `context.statusColors` in widgets instead of hardcoding hex values.
@immutable
class AppStatusColors extends ThemeExtension<AppStatusColors> {
  const AppStatusColors({
    required this.ok,
    required this.okContainer,
    required this.onOkContainer,
    required this.warning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.fault,
    required this.faultContainer,
    required this.onFaultContainer,
  });

  static const AppStatusColors light = AppStatusColors(
    ok: AppColors.ok,
    okContainer: AppColors.okContainer,
    onOkContainer: AppColors.onOkContainer,
    warning: AppColors.warning,
    warningContainer: AppColors.warningContainer,
    onWarningContainer: AppColors.onWarningContainer,
    fault: AppColors.fault,
    faultContainer: AppColors.faultContainer,
    onFaultContainer: AppColors.onFaultContainer,
  );

  final Color ok;
  final Color okContainer;
  final Color onOkContainer;

  final Color warning;
  final Color warningContainer;
  final Color onWarningContainer;

  final Color fault;
  final Color faultContainer;
  final Color onFaultContainer;

  @override
  AppStatusColors copyWith({
    Color? ok,
    Color? okContainer,
    Color? onOkContainer,
    Color? warning,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? fault,
    Color? faultContainer,
    Color? onFaultContainer,
  }) {
    return AppStatusColors(
      ok: ok ?? this.ok,
      okContainer: okContainer ?? this.okContainer,
      onOkContainer: onOkContainer ?? this.onOkContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      fault: fault ?? this.fault,
      faultContainer: faultContainer ?? this.faultContainer,
      onFaultContainer: onFaultContainer ?? this.onFaultContainer,
    );
  }

  @override
  AppStatusColors lerp(ThemeExtension<AppStatusColors>? other, double t) {
    if (other is! AppStatusColors) {
      return this;
    }
    return AppStatusColors(
      ok: Color.lerp(ok, other.ok, t) ?? ok,
      okContainer: Color.lerp(okContainer, other.okContainer, t) ?? okContainer,
      onOkContainer:
          Color.lerp(onOkContainer, other.onOkContainer, t) ?? onOkContainer,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      warningContainer:
          Color.lerp(warningContainer, other.warningContainer, t) ??
          warningContainer,
      onWarningContainer:
          Color.lerp(onWarningContainer, other.onWarningContainer, t) ??
          onWarningContainer,
      fault: Color.lerp(fault, other.fault, t) ?? fault,
      faultContainer:
          Color.lerp(faultContainer, other.faultContainer, t) ?? faultContainer,
      onFaultContainer:
          Color.lerp(onFaultContainer, other.onFaultContainer, t) ??
          onFaultContainer,
    );
  }
}

extension AppStatusColorsContext on BuildContext {
  AppStatusColors get statusColors =>
      Theme.of(this).extension<AppStatusColors>() ?? AppStatusColors.light;
}
