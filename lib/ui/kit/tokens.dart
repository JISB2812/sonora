import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../core/device_form.dart';

/// Sistema de diseño v2 (plan 2 · 02.21–02.23, 03.21).
///
/// Un solo lugar con espacio, forma, elevación, movimiento y tipografía.
/// Cada estilo (skin) solo cambia los valores que lo distinguen; el resto
/// de la app lee `context.tokens` en lugar de números sueltos.
@immutable
class SonoraTokens extends ThemeExtension<SonoraTokens> {
  const SonoraTokens({
    this.radiusRow = 8,
    this.radiusCover = 12,
    this.radiusCard = 16,
    this.radiusSheet = 24,
    this.focusColor = Colors.white,
    this.tvScale = 1,
  });

  /// Tokens para el estilo/skin con identificador [skinId].
  factory SonoraTokens.forSkin(String skinId, {required Color accent}) {
    final tv = DeviceInfo.form == DeviceForm.tv;
    final (row, cover, card) = switch (skinId) {
      'pixel' || 'matrix' => (2.0, 2.0, 2.0),
      'futurista' || 'cyberpunk' || 'rock' => (4.0, 6.0, 6.0),
      'anime' || 'oceano' || 'lava' || 'vaporwave' => (12.0, 18.0, 22.0),
      'minimal' => (6.0, 8.0, 14.0),
      _ => (8.0, 12.0, 16.0),
    };
    return SonoraTokens(
      radiusRow: row,
      radiusCover: cover,
      radiusCard: card,
      focusColor: skinId == 'minimal' ? accent : Colors.white,
      tvScale: tv ? 1.15 : 1,
    );
  }

  // ── Espacio: grilla de 8 (4 solo para separaciones internas) ──
  static const double s1 = 4, s2 = 8, s3 = 12, s4 = 16, s5 = 24, s6 = 32;
  static const double s7 = 48;

  // ── Elevación: plano, tarjeta, flotante ──
  static const double elev0 = 0, elev1 = 2, elev2 = 8;

  // ── Movimiento ──
  static const fast = Duration(milliseconds: 150);
  static const medium = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 400);
  static const standard = Curves.easeInOutCubicEmphasized;
  static const enter = Curves.easeOutCubic;
  static const exit = Curves.easeInCubic;

  /// Escala del foco en TV y respuesta al presionar en táctil.
  static const double focusScale = 1.08, pressScale = 0.96;

  /// Toque mínimo: 48 dp táctil, 56 dp en TV.
  static double get minTap => DeviceInfo.form == DeviceForm.tv ? 56 : 48;

  /// Margen seguro de TV (5 % de overscan a 1080p ≈ 48×27 lógicos).
  static const tvSafe = EdgeInsets.symmetric(horizontal: 48, vertical: 27);

  final double radiusRow, radiusCover, radiusCard, radiusSheet;
  final Color focusColor;

  /// Escala de TV (diseño «10 pies»), 1 en el resto.
  final double tvScale;

  BorderRadius get rowRadius => BorderRadius.circular(radiusRow);
  BorderRadius get coverRadius => BorderRadius.circular(radiusCover);
  BorderRadius get cardRadius => BorderRadius.circular(radiusCard);

  @override
  SonoraTokens copyWith({
    double? radiusRow,
    double? radiusCover,
    double? radiusCard,
    double? radiusSheet,
    Color? focusColor,
    double? tvScale,
  }) => SonoraTokens(
    radiusRow: radiusRow ?? this.radiusRow,
    radiusCover: radiusCover ?? this.radiusCover,
    radiusCard: radiusCard ?? this.radiusCard,
    radiusSheet: radiusSheet ?? this.radiusSheet,
    focusColor: focusColor ?? this.focusColor,
    tvScale: tvScale ?? this.tvScale,
  );

  /// Interpola para que el cambio de estilo sea un fundido (03.27).
  @override
  SonoraTokens lerp(covariant SonoraTokens? other, double t) {
    if (other == null) return this;
    return SonoraTokens(
      radiusRow: lerpDouble(radiusRow, other.radiusRow, t)!,
      radiusCover: lerpDouble(radiusCover, other.radiusCover, t)!,
      radiusCard: lerpDouble(radiusCard, other.radiusCard, t)!,
      radiusSheet: lerpDouble(radiusSheet, other.radiusSheet, t)!,
      focusColor: Color.lerp(focusColor, other.focusColor, t)!,
      tvScale: lerpDouble(tvScale, other.tvScale, t)!,
    );
  }
}

/// Escala tipográfica fija de 7 niveles (02.22). En TV se multiplica ×1,5.
class SonoraType {
  static const double display = 40, title = 28, section = 20, body = 16;
  static const double meta = 14, label = 12, micro = 11;

  /// Aplica la escala al TextTheme de Material para que todas las
  /// pantallas compartan los mismos tamaños.
  static TextTheme apply(TextTheme base, {double scale = 1}) {
    TextStyle? s(TextStyle? t, double size, FontWeight w, [double ls = 0]) =>
        t?.copyWith(fontSize: size * scale, fontWeight: w, letterSpacing: ls);
    return base.copyWith(
      displaySmall: s(base.displaySmall, display, FontWeight.w800, -0.8),
      headlineMedium: s(base.headlineMedium, title, FontWeight.w800, -0.4),
      headlineSmall: s(base.headlineSmall, 24, FontWeight.w800, -0.3),
      titleLarge: s(base.titleLarge, section, FontWeight.w700, -0.2),
      titleMedium: s(base.titleMedium, body, FontWeight.w600),
      bodyLarge: s(base.bodyLarge, body, FontWeight.w400),
      bodyMedium: s(base.bodyMedium, meta, FontWeight.w400),
      bodySmall: s(base.bodySmall, label, FontWeight.w500),
      labelLarge: s(base.labelLarge, meta, FontWeight.w600),
      labelMedium: s(base.labelMedium, label, FontWeight.w600, 0.2),
      labelSmall: s(base.labelSmall, micro, FontWeight.w700, 1.2),
    );
  }
}

extension SonoraTokensX on BuildContext {
  SonoraTokens get tokens =>
      Theme.of(this).extension<SonoraTokens>() ?? const SonoraTokens();

  /// Reducción de movimiento del sistema (o de la app) activa.
  bool get reduceMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;
}

/// Contraste WCAG entre dos colores (1–21).
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}
