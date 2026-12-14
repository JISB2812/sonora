import 'package:flutter/material.dart';

const accent = Color(0xFFFF5A5F);

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
    surface: dark ? const Color(0xFF121214) : null,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF0B0B0D) : null,
    // Foco muy visible para el control remoto de TV.
    focusColor: accent.withValues(alpha: 0.28),
    listTileTheme: ListTileThemeData(
      selectedColor: accent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surfaceContainerLow,
    ),
    sliderTheme: const SliderThemeData(trackHeight: 3),
  );
}
