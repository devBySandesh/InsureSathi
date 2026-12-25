import 'package:material_ui/material_ui.dart';

const appName = 'InsureSathi';
const appThemeColor = Color(0xFF8B4E1E);
const appBackgroundColor = Color(0xFFFBF4EE);
const appSurfaceColor = Color(0xFFFFFCF9);
const appTextColor = Color(0xFF2C2A28);
const appMutedTextColor = Color(0xFF6B5A4D);
const appSandColor = Color(0xFFE7D4C2);
const appGreen = Color(0xFF23553F);
const appLightGreen = Color(0xFFABDEC2);
const _bronze = Color(0xFFB87333);

final appTheme = ThemeData(
  colorScheme: ColorScheme.fromSeed(seedColor: _bronze).copyWith(
    primary: appThemeColor,
    onPrimary: appBackgroundColor,
    primaryContainer: appSandColor,
    onPrimaryContainer: appTextColor,
    secondary: appMutedTextColor,
    onSecondary: appBackgroundColor,
    secondaryContainer: Color.lerp(appBackgroundColor, appSandColor, .62),
    onSecondaryContainer: appTextColor,
    tertiary: _bronze,
    onTertiary: const Color(0xFF17120F),
    tertiaryContainer: appSandColor,
    onTertiaryContainer: appTextColor,
    surface: appSurfaceColor,
    surfaceContainerLowest: appSurfaceColor,
    surfaceContainerLow: appBackgroundColor,
    surfaceContainer: Color.lerp(appBackgroundColor, appSandColor, .27),
    surfaceContainerHigh: Color.lerp(appBackgroundColor, appSandColor, .43),
    surfaceContainerHighest: Color.lerp(appBackgroundColor, appSandColor, .68),
    onSurface: appTextColor,
    onSurfaceVariant: appMutedTextColor,
    outline: appMutedTextColor,
    outlineVariant: appSandColor,
    inverseSurface: appTextColor,
    onInverseSurface: appBackgroundColor,
    inversePrimary: appSandColor,
  ),
  scaffoldBackgroundColor: appBackgroundColor,
  cardTheme: const CardThemeData(
    color: appSurfaceColor,
    surfaceTintColor: Colors.transparent,
  ),
);

BoxDecoration appEdgeFade(Color color) {
  const fadeSteps = 32;
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      // Ease into the fade and taper it to transparent at the inner edge.
      colors: List<Color>.generate(fadeSteps + 1, (step) {
        final distance = step / fadeSteps;
        final fade = 1 - distance * distance;
        return color.withValues(alpha: fade * fade * fade);
      }, growable: false),
    ),
  );
}
