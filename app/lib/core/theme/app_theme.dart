import 'package:flutter/material.dart';

/// Design tokens: soft pastel gradients, frosted glass, generous radii.
abstract final class AppTheme {
  static const double radius = 28;

  /// Mesh-like background stops (light).
  static const lightGradient = [
    Color(0xFFB8E3D6), // mint
    Color(0xFFA9CFEF), // sky
    Color(0xFFF2C9C0), // peach
    Color(0xFFCDBDEB), // lilac
  ];

  static const darkGradient = [
    Color(0xFF1F3A36),
    Color(0xFF1C2D45),
    Color(0xFF3A2A30),
    Color(0xFF2C2440),
  ];

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF6C8FD6),
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      textTheme: Typography.material2021(platform: TargetPlatform.android).black
          .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
          shape: const StadiumBorder(),
        ),
      ),
    );
  }
}
