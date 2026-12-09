import 'package:material_ui/material_ui.dart';

const appName = 'InsureSathi';
const appThemeColor = Color(0xFF6C5CE7);
const appBackgroundColor = Color(0xFFF8F9FA);
const appTextColor = Color(0xFF2D3436);

final appTheme = ThemeData(
  colorScheme: ColorScheme.fromSeed(seedColor: appThemeColor).copyWith(
    primary: appThemeColor,
    onPrimary: Colors.white,
    secondary: const Color(0xFFA29BFE),
    onSecondary: appTextColor,
    secondaryContainer: const Color(0xFFE7E4FF),
    onSecondaryContainer: appTextColor,
    tertiary: const Color(0xFF00B894),
    onTertiary: appTextColor,
    tertiaryContainer: const Color(0xFFDCF8F1),
    onTertiaryContainer: const Color(0xFF095648),
    surface: Colors.white,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: appBackgroundColor,
    onSurface: appTextColor,
    onSurfaceVariant: const Color(0xFF5F6669),
    inverseSurface: appTextColor,
    onInverseSurface: Colors.white,
  ),
  scaffoldBackgroundColor: appBackgroundColor,
  cardTheme: const CardThemeData(
    color: Colors.white,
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
