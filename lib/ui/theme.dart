import 'package:flutter/material.dart';

import '../core/device_form.dart';
import '../core/settings.dart';
import 'kit/tokens.dart';
import 'player_skins.dart';

/// En la TV el elemento elegido con el control se marca más fuerte.
bool get _tvFocus => DeviceInfo.form == DeviceForm.tv;

const accent = Color(0xFFFF5A5F);

ThemeData buildTheme(
  Brightness brightness, {
  Color seed = accent,
  bool pureBlack = false,
  AppStyle style = AppStyle.clasico,
  int density = 1,
  SkinOpts? skin,
}) {
  if (skin != null && skin.skin.id != 'original') {
    return _withTokens(
      _skinTheme(skin, density, pureBlack: pureBlack),
      skin.skin.id,
      skin.color,
    );
  }
  return _withTokens(
    _baseTheme(brightness, seed, pureBlack, style, density),
    style == AppStyle.minimal ? 'minimal' : 'original',
    seed,
  );
}

/// Texto en TV: un poco más grande para leer a 3 m (diseño «10 pies»).
const tvTextScale = 1.15;

/// Agrega los tokens del sistema de diseño v2 y la escala tipográfica.
ThemeData _withTokens(ThemeData t, String skinId, Color accent) {
  final tokens = SonoraTokens.forSkin(skinId, accent: accent);
  final scale = _tvFocus ? tvTextScale : 1.0;
  return t.copyWith(
    textTheme: SonoraType.apply(t.textTheme, scale: scale),
    extensions: [tokens],
  );
}

ThemeData _baseTheme(
  Brightness brightness,
  Color seed,
  bool pureBlack,
  AppStyle style,
  int density,
) {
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
  // Superficies flotantes en negro puro cuando se elige AMOLED.
  final amoled = dark && pureBlack;
  return ThemeData(
    useMaterial3: true,
    // Densidad elegida en "Personalizar Inicio" (compacto/normal/grande).
    visualDensity: switch (density) {
      0 => VisualDensity.compact,
      2 => const VisualDensity(horizontal: 0.5, vertical: 0.5),
      _ => VisualDensity.standard,
    },
    bottomSheetTheme: amoled
        ? const BottomSheetThemeData(
            backgroundColor: Colors.black,
            modalBackgroundColor: Colors.black,
          )
        : null,
    dialogTheme: amoled
        ? const DialogThemeData(backgroundColor: Colors.black)
        : null,
    popupMenuTheme: amoled
        ? const PopupMenuThemeData(color: Color(0xFF0A0A0A))
        : null,
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      // Avisos que se descartan deslizando de costado (plan 2 · 03.39).
      dismissDirection: DismissDirection.horizontal,
    ),
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? bg : null,
    // Foco muy visible para el control remoto de TV.
    focusColor: seed.withValues(alpha: _tvFocus ? 0.55 : 0.28),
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

/// Tema de toda la app tomado del estilo del reproductor: colores, fondo,
/// letra y forma de las tarjetas.
ThemeData _skinTheme(SkinOpts o, int density, {bool pureBlack = false}) {
  final light = o.light;
  final bg = light && o.skin.id != 'minimal'
      ? const Color(0xFFFCEFF6) // anime claro (sakura)
      : pureBlack
      ? Colors.black
      : o.skin.bg;
  final scheme = ColorScheme.fromSeed(
    seedColor: o.color,
    brightness: light ? Brightness.light : Brightness.dark,
    dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
    primary: light ? null : o.color,
    // Texto sobre el acento: blanco o negro, el que más contraste dé (02.27).
    onPrimary: light ? null : _onColor(o.color),
    surface: Color.lerp(bg, Colors.white, light ? 0.5 : 0.05),
  );
  final radius = switch (o.skin.id) {
    'pixel' || 'matrix' => 2.0,
    'futurista' || 'cyberpunk' || 'rock' => 6.0,
    'anime' || 'oceano' || 'lava' || 'vaporwave' => 22.0,
    _ => 14.0,
  };
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
  );
  final glass = Color.lerp(
    bg,
    Colors.black,
    light ? 0 : 0.2,
  )!.withValues(alpha: 0.78);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: o.skin.font,
    visualDensity: switch (density) {
      0 => VisualDensity.compact,
      2 => const VisualDensity(horizontal: 0.5, vertical: 0.5),
      _ => VisualDensity.standard,
    },
    scaffoldBackgroundColor: bg,
    canvasColor: bg,
    focusColor: o.color.withValues(alpha: _tvFocus ? 0.55 : 0.3),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      // Avisos que se descartan deslizando de costado (plan 2 · 03.39).
      dismissDirection: DismissDirection.horizontal,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
    ),
    listTileTheme: ListTileThemeData(selectedColor: o.color, shape: shape),
    cardTheme: CardThemeData(
      color: scheme.surface.withValues(alpha: 0.72),
      shape: shape.copyWith(
        side: BorderSide(color: o.color.withValues(alpha: 0.25)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: glass,
      indicatorColor: o.color.withValues(alpha: 0.3),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: glass,
      indicatorColor: o.color.withValues(alpha: 0.3),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: bg,
      modalBackgroundColor: bg,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Color.lerp(bg, Colors.white, light ? 0.6 : 0.08),
    ),
    chipTheme: ChipThemeData(shape: shape),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: shape),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}

/// Blanco o negro según cuál contrasta más con [c].
Color _onColor(Color c) =>
    contrastRatio(Colors.white, c) >= contrastRatio(Colors.black, c)
    ? Colors.white
    : Colors.black;
