import 'package:material_ui/material_ui.dart';

/// Exact color palette for the ROVEX Intelligent Robotic Control System.
abstract final class RovexColors {
  /// Top bar / Dark Slate primary header & active accents.
  static const Color darkSlate = Color(0xFF232D38);

  /// Main screen background / Cool Grey canvas.
  static const Color canvasGrey = Color(0xFFC5CFD9);

  /// Elevated control cards & panels.
  static const Color cardSurface = Color(0xFFE5EAEF);

  /// Primary / START button surface.
  static const Color startButtonSurface = Color(0xFFB6C2CE);

  /// Secondary / RESET button surface.
  static const Color resetButtonSurface = Color(0xFFDCE3EA);

  /// Connected / Active status indicator.
  static const Color connectedGreen = Color(0xFF10B981);

  /// Connected badge light green background.
  static const Color connectedBadgeBg = Color(0xFFECFDF5);

  /// Pure white accent.
  static const Color white = Color(0xFFFFFFFF);

  /// Emergency Stop button surface.
  static const Color emergencyRed = Color(0xFFC83E3B);

  /// Primary text.
  static const Color textPrimary = Color(0xFF1E262E);

  /// Secondary / subtitle text.
  static const Color textSecondary = Color(0xFF4B5563);

  /// Slider / joystick track.
  static const Color trackGrey = Color(0xFF9AA6B2);

  /// Active slider / thumb fill.
  static const Color activeFill = Color(0xFF232D38);

  /// Subtle card border derived from primary palette.
  static const Color cardBorder = Color(0xFFB6C2CE);
}

/// Builds the Material theme for ROVEX.
ThemeData buildRovexTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: RovexColors.canvasGrey,
    colorScheme: const ColorScheme.light(
      primary: RovexColors.darkSlate,
      onPrimary: RovexColors.white,
      secondary: RovexColors.startButtonSurface,
      onSecondary: RovexColors.textPrimary,
      surface: RovexColors.cardSurface,
      onSurface: RovexColors.textPrimary,
      error: RovexColors.emergencyRed,
      onError: RovexColors.white,
    ),
    textTheme: const TextTheme(
      headlineMedium: TextStyle(
        color: RovexColors.textPrimary,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
      ),
      titleMedium: TextStyle(
        color: RovexColors.textPrimary,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
      ),
      bodyMedium: TextStyle(
        color: RovexColors.textPrimary,
        fontWeight: FontWeight.w500,
      ),
      bodySmall: TextStyle(
        color: RovexColors.textSecondary,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}
