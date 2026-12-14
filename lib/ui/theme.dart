import 'package:flutter/material.dart';

const accent = Color(0xFFFF5A5F);

ThemeData buildTheme(
  Brightness brightness, {
  Color seed = accent,
  bool pureBlack = false,
}) {
  final dark = brightness == Brightness.dark;
  final bg = pureBlack ? Colors.black : const Color(0xFF0B0B0D);
  final scheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
    surface: dark ? (pureBlack ? Colors.black : const Color(0xFF121214)) : null,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? bg : null,
    // Foco muy visible para el control remoto de TV.
    focusColor: seed.withValues(alpha: 0.28),
    listTileTheme: ListTileThemeData(
      selectedColor: seed,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: dark && pureBlack
          ? Colors.black
          : scheme.surfaceContainerLow,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark && pureBlack ? Colors.black : null,
    ),
    sliderTheme: const SliderThemeData(trackHeight: 3),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
