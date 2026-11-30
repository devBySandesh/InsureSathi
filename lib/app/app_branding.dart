import 'package:material_ui/material_ui.dart';

const appName = 'InsureSathi';
const appThemeColor = Color(0xFF164E63);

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
