import 'package:material_ui/material_ui.dart';

/// Core brand and semantic color tokens from Figma `Smart-Pet-Feeder-App-V1`
/// (Light and Dark modes).
abstract final class AppColors {
  // Light mode palette
  static const Color bgLight = Color(0xFFFFF8F1);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceAltLight = Color(0xFFFFF0E1);
  static const Color borderLight = Color(0xFFF0E1D3);
  static const Color textLight = Color(0xFF2B2118);
  static const Color textMutedLight = Color(0xFF8C7B6C);
  static const Color primaryLight = Color(0xFFF28C28);
  static const Color primarySoftLight = Color(0xFFFFE6CC);
  static const Color onPrimaryLight = Color(0xFFFFFFFF);

  // Dark mode palette
  static const Color bgDark = Color(0xFF18120E);
  static const Color surfaceDark = Color(0xFF241C16);
  static const Color surfaceAltDark = Color(0xFF30261E);
  static const Color borderDark = Color(0xFF3B2F26);
  static const Color textDark = Color(0xFFF7EDE4);
  static const Color textMutedDark = Color(0xFFB3A193);
  static const Color primaryDarkMode = Color(0xFFFF9F43);
  static const Color primarySoftDark = Color(0xFF43301F);
  static const Color onPrimaryDark = Color(0xFF24160A);

  // Semantic statuses (Light)
  static const Color okLight = Color(0xFF2FA56C);
  static const Color okContainerLight = Color(0xFFE0F5EA);
  static const Color waterLight = Color(0xFF2F9FDB);
  static const Color waterContainerLight = Color(0xFFE2F2FB);
  static const Color warningLight = Color(0xFFE09B0E);
  static const Color warningContainerLight = Color(0xFFFFF3D4);
  static const Color faultLight = Color(0xFFE04B43);
  static const Color faultContainerLight = Color(0xFFFDE6E4);

  // Semantic statuses (Dark)
  static const Color okDark = Color(0xFF4FCB8C);
  static const Color okContainerDark = Color(0xFF1A3628);
  static const Color waterDark = Color(0xFF5BBCF0);
  static const Color waterContainerDark = Color(0xFF1B3240);
  static const Color warningDark = Color(0xFFFFC94D);
  static const Color warningContainerDark = Color(0xFF3D3116);
  static const Color faultDark = Color(0xFFFF6B63);
  static const Color faultContainerDark = Color(0xFF42211F);

  // Elevation shadows
  static const Color buttonShadow = Color(0x4DF28C29);
  static const Color cardShadow = Color(0x1A8C521A);

  // Convenience aliases (defaulting to Light tokens)
  static const Color primary = primaryLight;
  static const Color primarySoft = primarySoftLight;
  static const Color secondary = waterLight;
  static const Color surface = bgLight;
  static const Color surfaceCard = surfaceLight;
  static const Color outline = borderLight;
  static const Color inkPrimary = textLight;
  static const Color inkSecondary = textMutedLight;

  static const Color ok = okLight;
  static const Color okContainer = okContainerLight;
  static const Color onOkContainer = okLight;

  static const Color warning = warningLight;
  static const Color warningContainer = warningContainerLight;
  static const Color onWarningContainer = warningLight;

  static const Color fault = faultLight;
  static const Color faultContainer = faultContainerLight;
  static const Color onFaultContainer = faultLight;

  static const Color water = waterLight;
  static const Color waterContainer = waterContainerLight;
  static const Color onWaterContainer = waterLight;
}

/// Semantic surface and status color tokens exposed via [ThemeData.extensions].
///
/// Use `context.statusColors` in widgets so both Light and Dark themes resolve
/// automatically without hardcoded hex values.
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
    required this.water,
    required this.waterContainer,
    required this.onWaterContainer,
    required this.primarySoft,
    required this.surfaceAlt,
    required this.border,
    required this.textMuted,
  });

  static const AppStatusColors light = AppStatusColors(
    ok: AppColors.okLight,
    okContainer: AppColors.okContainerLight,
    onOkContainer: AppColors.okLight,
    warning: AppColors.warningLight,
    warningContainer: AppColors.warningContainerLight,
    onWarningContainer: AppColors.warningLight,
    fault: AppColors.faultLight,
    faultContainer: AppColors.faultContainerLight,
    onFaultContainer: AppColors.faultLight,
    water: AppColors.waterLight,
    waterContainer: AppColors.waterContainerLight,
    onWaterContainer: AppColors.waterLight,
    primarySoft: AppColors.primarySoftLight,
    surfaceAlt: AppColors.surfaceAltLight,
    border: AppColors.borderLight,
    textMuted: AppColors.textMutedLight,
  );

  static const AppStatusColors dark = AppStatusColors(
    ok: AppColors.okDark,
    okContainer: AppColors.okContainerDark,
    onOkContainer: AppColors.okDark,
    warning: AppColors.warningDark,
    warningContainer: AppColors.warningContainerDark,
    onWarningContainer: AppColors.warningDark,
    fault: AppColors.faultDark,
    faultContainer: AppColors.faultContainerDark,
    onFaultContainer: AppColors.faultDark,
    water: AppColors.waterDark,
    waterContainer: AppColors.waterContainerDark,
    onWaterContainer: AppColors.waterDark,
    primarySoft: AppColors.primarySoftDark,
    surfaceAlt: AppColors.surfaceAltDark,
    border: AppColors.borderDark,
    textMuted: AppColors.textMutedDark,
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

  final Color water;
  final Color waterContainer;
  final Color onWaterContainer;

  final Color primarySoft;
  final Color surfaceAlt;
  final Color border;
  final Color textMuted;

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
    Color? water,
    Color? waterContainer,
    Color? onWaterContainer,
    Color? primarySoft,
    Color? surfaceAlt,
    Color? border,
    Color? textMuted,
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
      water: water ?? this.water,
      waterContainer: waterContainer ?? this.waterContainer,
      onWaterContainer: onWaterContainer ?? this.onWaterContainer,
      primarySoft: primarySoft ?? this.primarySoft,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      border: border ?? this.border,
      textMuted: textMuted ?? this.textMuted,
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
      water: Color.lerp(water, other.water, t) ?? water,
      waterContainer:
          Color.lerp(waterContainer, other.waterContainer, t) ?? waterContainer,
      onWaterContainer:
          Color.lerp(onWaterContainer, other.onWaterContainer, t) ??
          onWaterContainer,
      primarySoft:
          Color.lerp(primarySoft, other.primarySoft, t) ?? primarySoft,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t) ?? surfaceAlt,
      border: Color.lerp(border, other.border, t) ?? border,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
    );
  }
}

extension AppStatusColorsContext on BuildContext {
  AppStatusColors get statusColors =>
      Theme.of(this).extension<AppStatusColors>() ?? AppStatusColors.light;
}
