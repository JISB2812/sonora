import 'package:flutter/material.dart';

import '../core/settings.dart';

const accent = Color(0xFFFF5A5F);

ThemeData buildTheme(
  Brightness brightness, {
  Color seed = accent,
  bool pureBlack = false,
  AppStyle style = AppStyle.clasico,
}) {
  final dark = brightness == Brightness.dark;
  final neon = style == AppStyle.neon;
  final bg = pureBlack
      ? Colors.black
      : neon
      ? const Color(0xFF0D0820)
      : const Color(0xFF0B0B0D);
  final scheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
    dynamicSchemeVariant: neon
        ? DynamicSchemeVariant.vibrant
        : style == AppStyle.minimal
        ? DynamicSchemeVariant.neutral
        : DynamicSchemeVariant.tonalSpot,
    surface: dark
        ? (pureBlack
              ? Colors.black
              : neon
              ? const Color(0xFF150D2E)
              : const Color(0xFF121214))
        : (style == AppStyle.minimal ? const Color(0xFFF7F7F9) : null),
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
    sliderTheme: SliderThemeData(trackHeight: neon ? 4 : 3),
    cardTheme: CardThemeData(
      elevation: style == AppStyle.minimal ? 0 : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(neon ? 20 : 12),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
