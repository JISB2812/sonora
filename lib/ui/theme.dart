import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/settings.dart';
import 'kit/surface.dart';
import 'kit/tokens.dart';
import 'player_skins.dart';

const accent = Color(0xFFFF5A5F);

/// Texto en TV: un poco más grande para leer a 3 m (diseño «10 pies»).
const tvTextScale = 1.15;

/// Tema de toda la app. Los colores y materiales salen de
/// `kit/surface.dart`; acá solo se reparten entre las piezas de Material,
/// así ninguna pantalla mezcla formas.
ThemeData buildTheme(
  Brightness brightness, {
  Color seed = accent,
  bool pureBlack = false,
  AppStyle style = AppStyle.clasico,
  int density = 1,
  SkinOpts? skin,
}) {
  final skinned = skin != null && skin.skin.id != 'original';
  final dark = brightness == Brightness.dark;
  final palette = skinned
      ? SkinPalette.of(skin)
      : !dark
      ? SkinPalette.originalLight
      : style == AppStyle.neon
      ? SkinPalette.neonDark
      : SkinPalette.originalDark;
  final s = SonoraSurface(
    palette,
    skinned ? skin.skin.fx : const SkinFx(),
    SonoraSurface.readable(skinned ? skin.color : seed, palette),
    black: pureBlack && !palette.light,
  );
  final id = skinned
      ? skin.skin.id
      : style == AppStyle.minimal
      ? 'minimal'
      : 'original';
  return _theme(
    s,
    id,
    density: density,
    font: skinned ? skin.skin.font : null,
    look: skinned ? SkinLook(skin) : null,
  );
}

/// Letra propia del estilo en los títulos; el resto sigue siendo fácil de
/// leer.
TextTheme _titleFont(TextTheme t, SkinFx fx) {
  final font = fx.titleFont;
  if (font == null) return t;
  // Las letras de un solo grosor van sin negrita: la falsa las ensucia.
  const variable = {'Cinzel', 'Orbitron', 'Quicksand'};
  TextStyle? f(TextStyle? s) => s?.copyWith(
    fontFamily: font,
    fontSize: s.fontSize! * fx.titleScale,
    letterSpacing: 0,
    fontWeight: FontWeight.w400,
    fontVariations: [
      if (variable.contains(font)) const FontVariation('wght', 700),
    ],
  );
  return t.copyWith(
    displaySmall: f(t.displaySmall),
    headlineMedium: f(t.headlineMedium),
    headlineSmall: f(t.headlineSmall),
    titleLarge: f(t.titleLarge),
  );
}

ThemeData _theme(
  SonoraSurface s,
  String id, {
  required int density,
  String? font,
  SkinLook? look,
}) {
  final cs = s.scheme;
  final tv = tvFocusStrong;
  final focus = s.light ? s.accent : Colors.white;
  final side = BorderSide(color: s.line, width: math.max(1, s.lineWidth));
  // En la TV, lo enfocado lleva un aro que se ve desde el sillón.
  final ring = BorderSide(color: focus, width: 3);
  BorderSide? ringed(Set<WidgetState> st, [BorderSide? rest]) =>
      tv && st.contains(WidgetState.focused) ? ring : rest;
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    fontFamily: font,
    scaffoldBackgroundColor: s.bg,
    canvasColor: s.bg,
  );
  final text = _titleFont(
    SonoraType.apply(base.textTheme, scale: tv ? tvTextScale : 1),
    s.fx,
  );
  ButtonStyle button({BorderSide? border}) => ButtonStyle(
    shape: WidgetStatePropertyAll(s.button),
    textStyle: WidgetStatePropertyAll(text.labelLarge),
    elevation: const WidgetStatePropertyAll(0),
    side: WidgetStateProperty.resolveWith((st) => ringed(st, border)),
  );
  final tokens = SonoraTokens.forSkin(id, accent: s.accent).copyWith(
    radiusRow: s.tileRadius,
    radiusCover: s.coverRadius,
    radiusCard: s.radius,
    focusColor: focus,
  );
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(
      s.button is StadiumBorder ? 28 : math.min(s.radius, 6),
    ),
    borderSide: side,
  );
  return base.copyWith(
    textTheme: text,
    visualDensity: switch (density) {
      0 => VisualDensity.compact,
      2 => const VisualDensity(horizontal: 0.5, vertical: 0.5),
      _ => VisualDensity.standard,
    },
    focusColor: s.accent.withValues(alpha: tv ? 0.42 : 0.2),
    hoverColor: s.text.withValues(alpha: 0.05),
    splashColor: s.accent.withValues(alpha: 0.12),
    highlightColor: s.accent.withValues(alpha: 0.08),
    dividerColor: s.line,
    dividerTheme: DividerThemeData(color: s.hairline, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: s.text,
      titleTextStyle: text.titleLarge?.copyWith(color: s.text),
    ),
    listTileTheme: ListTileThemeData(
      // Filas de al menos 56 dp en la TV (plan 2 · 04.54): se apuntan
      // mejor con el control desde lejos.
      minTileHeight: tv ? 56 : null,
      selectedColor: s.accent,
      iconColor: s.muted,
      shape: s.shape(s.tileRadius),
    ),
    cardTheme: CardThemeData(
      color: s.cardColor,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: s.card().shape,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      elevation: 0,
      backgroundColor: s.low.withValues(alpha: 0.96),
      indicatorColor: s.tonal,
      indicatorShape: s.button,
      iconTheme: WidgetStateProperty.resolveWith(
        (st) => IconThemeData(
          color: st.contains(WidgetState.selected) ? s.accent : s.muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (st) => text.labelMedium?.copyWith(
          // Las letras de ancho fijo son más anchas: «Biblioteca» entra.
          fontSize: font == null ? null : 10.5,
          letterSpacing: 0,
          color: st.contains(WidgetState.selected) ? s.text : s.muted,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      elevation: 0,
      backgroundColor: s.low.withValues(alpha: 0.96),
      indicatorColor: s.tonal,
      indicatorShape: s.button,
      selectedIconTheme: IconThemeData(color: s.accent),
      unselectedIconTheme: IconThemeData(color: s.muted),
      selectedLabelTextStyle: text.labelMedium?.copyWith(color: s.text),
      unselectedLabelTextStyle: text.labelMedium?.copyWith(color: s.muted),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: s.low,
      modalBackgroundColor: s.low,
      dragHandleColor: s.muted.withValues(alpha: 0.5),
      shape: s.shape(math.min(s.radius * 1.4, 26)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: s.cardColor,
      elevation: 6,
      shape: s.card().shape,
      titleTextStyle: text.titleLarge?.copyWith(color: s.text),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: s.high,
      elevation: 6,
      shape: s.shape(s.tileRadius, side),
      textStyle: text.bodyMedium?.copyWith(color: s.text),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      // Avisos que se descartan deslizando de costado (plan 2 · 03.39).
      dismissDirection: DismissDirection.horizontal,
      backgroundColor: s.high,
      // En la TV se lee desde el sillón: más grande, en una caja angosta que
      // no corta el texto en renglones larguísimos (plan 2 · 11.23).
      contentTextStyle: (tvFocusStrong ? text.titleMedium : text.bodyMedium)
          ?.copyWith(color: s.text),
      width: tvFocusStrong ? 640 : null,
      actionTextColor: s.accent,
      closeIconColor: s.muted,
      shape: s.shape(s.tileRadius, side),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: ShapeDecoration(
        color: s.high,
        shape: s.shape(math.min(s.radius, 6), side),
      ),
      textStyle: text.bodySmall?.copyWith(color: s.text),
    ),
    chipTheme: ChipThemeData(
      shape: s.button,
      backgroundColor: s.cardColor,
      selectedColor: s.tonal,
      disabledColor: s.cardColor,
      checkmarkColor: s.accent,
      labelStyle: text.labelLarge?.copyWith(color: s.text),
      side: WidgetStateBorderSide.resolveWith(
        (st) => ringed(
          st,
          st.contains(WidgetState.selected)
              ? BorderSide(color: s.accent, width: side.width)
              : BorderSide(
                  color: s.line.withValues(alpha: s.light ? 1 : 0.7),
                  width: side.width,
                ),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: button()),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button(
        border: BorderSide(color: cs.outline, width: side.width),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(style: button()),
    textButtonTheme: TextButtonThemeData(style: button()),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(s.round),
        side: WidgetStateProperty.resolveWith((st) => ringed(st)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(s.button),
        side: WidgetStateProperty.resolveWith((st) => ringed(st, side)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? s.tonal : s.cardColor,
        ),
        foregroundColor: WidgetStatePropertyAll(s.text),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (st) => st.contains(WidgetState.selected) ? s.onAccent : s.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (st) => st.contains(WidgetState.selected) ? s.accent : s.high,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (st) => st.contains(WidgetState.selected) ? s.accent : cs.outline,
      ),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 4,
      activeTrackColor: s.accent,
      thumbColor: s.accent,
      inactiveTrackColor: s.high,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: s.accent,
      linearTrackColor: s.hairline,
      circularTrackColor: Colors.transparent,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: s.text,
      unselectedLabelColor: s.muted,
      labelStyle: text.labelLarge,
      unselectedLabelStyle: text.labelLarge,
      indicatorColor: s.accent,
      dividerColor: s.hairline,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: s.cardColor,
      hintStyle: text.bodyMedium?.copyWith(color: s.muted),
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(
        borderSide: BorderSide(color: s.accent, width: 2),
      ),
    ),
    searchBarTheme: SearchBarThemeData(
      backgroundColor: WidgetStatePropertyAll(s.cardColor),
      elevation: const WidgetStatePropertyAll(0),
      shape: WidgetStatePropertyAll(s.button),
      side: WidgetStateProperty.resolveWith(
        (st) => st.contains(WidgetState.focused)
            ? BorderSide(color: s.accent, width: 2)
            : side,
      ),
      hintStyle: WidgetStatePropertyAll(
        text.bodyLarge?.copyWith(color: s.muted),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        // Atrás predictivo de Android 14+ (plan 2 · 04.51); sin el gesto,
        // la misma transición de siempre.
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      },
    ),
    extensions: [tokens, s, ?look],
  );
}
