import 'package:flutter/material.dart';

const accent = Color(0xFFFF5A5F);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
    surface: const Color(0xFF121214),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFF0B0B0D),
    // Foco muy visible para el control remoto de TV.
    focusColor: accent.withValues(alpha: 0.28),
    listTileTheme: ListTileThemeData(
      selectedColor: accent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: Color(0xFF121214),
    ),
    sliderTheme: const SliderThemeData(trackHeight: 3),
  );
}
