import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/device_form.dart';
import '../player_skins.dart';
import 'tokens.dart';

// Sistema de superficies: de qué está hecha cada pieza de la app (tarjetas,
// chips, botones, mini reproductor, barras y diálogos). Es el único lugar
// donde se decide relleno, borde, esquina y sombra; las pantallas piden
// `context.surface.card()` o usan [SurfaceCard].

/// Material de las piezas. La luz viene siempre de arriba.
enum Finish {
  /// Un solo tono, sin borde.
  liso,

  /// Un solo tono con borde fino.
  filo,

  /// Más claro arriba y borde luminoso, como un vidrio grueso.
  vidrio,

  /// Placa con volumen: madera, latón, cromo.
  relieve,

  /// Hoja apoyada: borde suave y sombra corta.
  papel,

  /// Contorno grueso y sombra dura desplazada, como impreso.
  tinta,

  /// Pieza oscura con el contorno encendido.
  neon,

  /// Doble filete, como un marco grabado.
  doble,
}

/// Neutros y apoyo de un estilo, elegidos a mano. El acento lo pone la
/// persona, por eso no está acá.
class SkinPalette {
  const SkinPalette(
    this.finish, {
    required this.bg,
    required this.low,
    required this.card,
    required this.high,
    required this.text,
    required this.muted,
    required this.line,
    required this.support,
    this.light = false,
  });

  final Finish finish;
  final bool light;

  /// Pantalla, barras, tarjetas y piezas sobre una tarjeta, de atrás hacia
  /// adelante.
  final Color bg, low, card, high;
  final Color text, muted, line;

  /// Segundo color: detalles, nunca texto largo.
  final Color support;

  static SkinPalette of(SkinOpts o) =>
      _skins['${o.skin.id}:${o.variant}'] ??
      _skins[o.skin.id] ??
      (o.light ? originalLight : originalDark);

  static const originalDark = SkinPalette(
    Finish.liso,
    bg: Color(0xFF0B0B0D),
    low: Color(0xFF121215),
    card: Color(0xFF19191D),
    high: Color(0xFF26262B),
    text: Color(0xFFF4F4F6),
    muted: Color(0xFFA8A8B1),
    line: Color(0xFF303037),
    support: Color(0xFF8AA4C8),
  );
  static const originalLight = SkinPalette(
    Finish.papel,
    light: true,
    bg: Color(0xFFF6F6F8),
    low: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    high: Color(0xFFEAEAEF),
    text: Color(0xFF17171B),
    muted: Color(0xFF5D5D68),
    line: Color(0xFFE0E0E7),
    support: Color(0xFF4F6F9C),
  );
  static const neonDark = SkinPalette(
    Finish.filo,
    bg: Color(0xFF0D0820),
    low: Color(0xFF130C2B),
    card: Color(0xFF1A1236),
    high: Color(0xFF281C4F),
    text: Color(0xFFF3EEFF),
    muted: Color(0xFFB1A5D6),
    line: Color(0xFF3D2E70),
    support: Color(0xFF7AE7FF),
  );

  // Clave: id del estilo, o `id:variante` cuando la variante cambia de sala.
  static const _skins = <String, SkinPalette>{
    'futurista': SkinPalette(
      Finish.neon,
      bg: Color(0xFF04060C),
      low: Color(0xFF070C14),
      card: Color(0xFF0A141E),
      high: Color(0xFF11222E),
      text: Color(0xFFE4F4F8),
      muted: Color(0xFF8FAAB5),
      line: Color(0xFF1F4554),
      support: Color(0xFF7FB7C9),
    ),
    'tocadiscos': SkinPalette(
      Finish.relieve,
      bg: Color(0xFF1A110A),
      low: Color(0xFF21160D),
      card: Color(0xFF2E1E12),
      high: Color(0xFF402B1A),
      text: Color(0xFFF5E9D6),
      muted: Color(0xFFC4AD90),
      line: Color(0xFF5C4027),
      support: Color(0xFFB98A5A),
    ),
    'tocadiscos:2': SkinPalette(
      Finish.relieve,
      bg: Color(0xFF0D0D0F),
      low: Color(0xFF121214),
      card: Color(0xFF1B1B1E),
      high: Color(0xFF2A2A2E),
      text: Color(0xFFF5F1EA),
      muted: Color(0xFFB2ACA2),
      line: Color(0xFF3E3B37),
      support: Color(0xFFB98A5A),
    ),
    // Anime de día (sakura) y de noche.
    'anime:0': SkinPalette(
      Finish.papel,
      light: true,
      bg: Color(0xFFFDF2F7),
      low: Color(0xFFFFF9FC),
      card: Color(0xFFFFFFFF),
      high: Color(0xFFFBE4EE),
      text: Color(0xFF38213F),
      muted: Color(0xFF74587A),
      line: Color(0xFFF2CFE0),
      support: Color(0xFF7567CF),
    ),
    'anime': SkinPalette(
      Finish.liso,
      bg: Color(0xFF1B1438),
      low: Color(0xFF211944),
      card: Color(0xFF2A2054),
      high: Color(0xFF3A2D6E),
      text: Color(0xFFF6EFFF),
      muted: Color(0xFFBDB0DA),
      line: Color(0xFF4B3D85),
      support: Color(0xFF7EC8FF),
    ),
    'rock': SkinPalette(
      Finish.filo,
      bg: Color(0xFF0E0808),
      low: Color(0xFF140E0E),
      card: Color(0xFF1B1515),
      high: Color(0xFF2A2121),
      text: Color(0xFFF5EEEB),
      muted: Color(0xFFB5A7A3),
      line: Color(0xFF4C4240),
      support: Color(0xFFFFB020),
    ),
    'retro80': SkinPalette(
      Finish.neon,
      bg: Color(0xFF150926),
      low: Color(0xFF1A0D30),
      card: Color(0xFF22123D),
      high: Color(0xFF321C56),
      text: Color(0xFFFBEBFF),
      muted: Color(0xFFC2A7D8),
      line: Color(0xFF5B2F7E),
      support: Color(0xFF00F0FF),
    ),
    'galaxia': SkinPalette(
      Finish.liso,
      bg: Color(0xFF05030F),
      low: Color(0xFF0B0820),
      card: Color(0xFF130F2C),
      high: Color(0xFF201A45),
      text: Color(0xFFEEEBFF),
      muted: Color(0xFFA9A3CE),
      line: Color(0xFF2E2759),
      support: Color(0xFF4DD0E1),
    ),
    'oceano': SkinPalette(
      Finish.vidrio,
      bg: Color(0xFF01223F),
      low: Color(0xFF022A4A),
      card: Color(0xFF06345A),
      high: Color(0xFF0E4974),
      text: Color(0xFFE8F7FF),
      muted: Color(0xFF9FC6DD),
      line: Color(0xFF1F6A94),
      support: Color(0xFFB2FFF0),
    ),
    'minimal': SkinPalette(
      Finish.filo,
      light: true,
      bg: Color(0xFFF4F1EA),
      low: Color(0xFFF9F7F2),
      card: Color(0xFFFDFCF9),
      high: Color(0xFFEAE6DC),
      text: Color(0xFF111111),
      muted: Color(0xFF5F5B53),
      line: Color(0xFFDFDACE),
      support: Color(0xFF7A7367),
    ),
    'pixel': SkinPalette(
      Finish.tinta,
      bg: Color(0xFF0E0B1E),
      low: Color(0xFF141029),
      card: Color(0xFF1D183A),
      high: Color(0xFF2C2556),
      text: Color(0xFFF2F0FF),
      muted: Color(0xFFADA6D2),
      line: Color(0xFF52468F),
      support: Color(0xFFFFC928),
    ),
    'cyberpunk': SkinPalette(
      Finish.neon,
      bg: Color(0xFF0A0614),
      low: Color(0xFF0F0A1D),
      card: Color(0xFF150E28),
      high: Color(0xFF23173F),
      text: Color(0xFFF3ECFF),
      muted: Color(0xFFAC9ECB),
      line: Color(0xFF4B2B66),
      support: Color(0xFF00F5FF),
    ),
    'aurora': SkinPalette(
      Finish.vidrio,
      bg: Color(0xFF031018),
      low: Color(0xFF061722),
      card: Color(0xFF0A212D),
      high: Color(0xFF12333F),
      text: Color(0xFFE6FAF5),
      muted: Color(0xFF96BBBB),
      line: Color(0xFF1D4B57),
      support: Color(0xFF9B7BFF),
    ),
    'lava': SkinPalette(
      Finish.liso,
      bg: Color(0xFF1A0807),
      low: Color(0xFF220C0A),
      card: Color(0xFF2F120D),
      high: Color(0xFF451D14),
      text: Color(0xFFFFEFE6),
      muted: Color(0xFFD4AA9C),
      line: Color(0xFF5E2A1C),
      support: Color(0xFFFFB300),
    ),
    'matrix': SkinPalette(
      Finish.filo,
      bg: Color(0xFF000A02),
      low: Color(0xFF020F05),
      card: Color(0xFF04160A),
      high: Color(0xFF0A2715),
      text: Color(0xFFD6FFE0),
      muted: Color(0xFF80B98F),
      line: Color(0xFF14502A),
      support: Color(0xFF5BD98A),
    ),
    'vaporwave': SkinPalette(
      Finish.vidrio,
      bg: Color(0xFF1B0F2E),
      low: Color(0xFF221338),
      card: Color(0xFF2B1A46),
      high: Color(0xFF3E2661),
      text: Color(0xFFFFF0FB),
      muted: Color(0xFFC9ADD9),
      line: Color(0xFF5D3B80),
      support: Color(0xFF01CDFE),
    ),
    'vinilo': SkinPalette(
      Finish.papel,
      light: true,
      bg: Color(0xFFF7F1E3),
      low: Color(0xFFFAF6EB),
      card: Color(0xFFFFFBF1),
      high: Color(0xFFEFE4CB),
      text: Color(0xFF2F2013),
      muted: Color(0xFF6E5A3B),
      line: Color(0xFFDCC592),
      support: Color(0xFF9A7B1E),
    ),
    'grunge': SkinPalette(
      Finish.tinta,
      light: true,
      bg: Color(0xFFE9E4D6),
      low: Color(0xFFEFEBDF),
      card: Color(0xFFF7F4EA),
      high: Color(0xFFDAD3C0),
      text: Color(0xFF1A1A1A),
      muted: Color(0xFF565146),
      line: Color(0xFF1F1E1B),
      support: Color(0xFF9A6414),
    ),
    'y2k': SkinPalette(
      Finish.relieve,
      light: true,
      bg: Color(0xFFDDEBF7),
      low: Color(0xFFE8F2FA),
      card: Color(0xFFF1F7FC),
      high: Color(0xFFD0E0EF),
      text: Color(0xFF12283E),
      muted: Color(0xFF48617B),
      line: Color(0xFFA5BDD4),
      support: Color(0xFF6F5FC4),
    ),
    'zen': SkinPalette(
      Finish.liso,
      light: true,
      bg: Color(0xFFF6F5F0),
      low: Color(0xFFF9F8F5),
      card: Color(0xFFFFFFFF),
      high: Color(0xFFE8EAE1),
      text: Color(0xFF252A26),
      muted: Color(0xFF5C675D),
      line: Color(0xFFDCDED3),
      support: Color(0xFF7D8F75),
    ),
    'solar': SkinPalette(
      Finish.liso,
      bg: Color(0xFF150D24),
      low: Color(0xFF1D122F),
      card: Color(0xFF29183C),
      high: Color(0xFF3D2453),
      text: Color(0xFFFFF3E6),
      muted: Color(0xFFD0B1C0),
      line: Color(0xFF5E3658),
      support: Color(0xFFFF7A72),
    ),
    'sinfonia': SkinPalette(
      Finish.doble,
      bg: Color(0xFF0A1A33),
      low: Color(0xFF0C1E3B),
      card: Color(0xFF102647),
      high: Color(0xFF1A365F),
      text: Color(0xFFF6EFDC),
      muted: Color(0xFFB1BBCE),
      line: Color(0xFF8A7234),
      support: Color(0xFFF3E3AE),
    ),
    'sinfonia:1': SkinPalette(
      Finish.doble,
      bg: Color(0xFF250A10),
      low: Color(0xFF2C0D14),
      card: Color(0xFF39121B),
      high: Color(0xFF521C28),
      text: Color(0xFFF9EEDD),
      muted: Color(0xFFD2B2AB),
      line: Color(0xFF8F7034),
      support: Color(0xFFF3E3AE),
    ),
    'sinfonia:2': SkinPalette(
      Finish.doble,
      bg: Color(0xFF0C0C0E),
      low: Color(0xFF121214),
      card: Color(0xFF19191C),
      high: Color(0xFF27272B),
      text: Color(0xFFF5F0E4),
      muted: Color(0xFFB2AEA3),
      line: Color(0xFF7D6930),
      support: Color(0xFFF3E3AE),
    ),
    'club': SkinPalette(
      Finish.filo,
      bg: Color(0xFF000000),
      low: Color(0xFF000000),
      card: Color(0xFF0D0D0D),
      high: Color(0xFF1F1F1F),
      text: Color(0xFFFFFFFF),
      muted: Color(0xFFA3A3A3),
      line: Color(0xFF3D3D3D),
      support: Color(0xFFFFFFFF),
    ),
    'espacial': SkinPalette(
      Finish.filo,
      bg: Color(0xFF07040F),
      low: Color(0xFF0D0919),
      card: Color(0xFF140F26),
      high: Color(0xFF211A3D),
      text: Color(0xFFEFEAFE),
      muted: Color(0xFFAAA0C9),
      line: Color(0xFF3A2F63),
      support: Color(0xFFCCFF00),
    ),
    'animeneon': SkinPalette(
      Finish.filo,
      bg: Color(0xFF080B1A),
      low: Color(0xFF0C1124),
      card: Color(0xFF121932),
      high: Color(0xFF1F2A4F),
      text: Color(0xFFEFF4FF),
      muted: Color(0xFFA1B0D2),
      line: Color(0xFF2F4684),
      support: Color(0xFFFF8A1F),
    ),
    'gremio': SkinPalette(
      Finish.relieve,
      bg: Color(0xFF060B18),
      low: Color(0xFF0A1122),
      card: Color(0xFF10192E),
      high: Color(0xFF1B2945),
      text: Color(0xFFE9F0FF),
      muted: Color(0xFF9DADCD),
      line: Color(0xFF34507F),
      support: Color(0xFF9D7BFF),
    ),
    'aero': SkinPalette(
      Finish.vidrio,
      light: true,
      bg: Color(0xFFDFF3FB),
      low: Color(0xFFE9F7FD),
      card: Color(0xFFF2FBFF),
      high: Color(0xFFCBE9F6),
      text: Color(0xFF0B2C3A),
      muted: Color(0xFF3C6172),
      line: Color(0xFF9AD0E6),
      support: Color(0xFF3E8A2E),
    ),
    'bosque': SkinPalette(
      Finish.papel,
      light: true,
      bg: Color(0xFFF1EAD8),
      low: Color(0xFFF5F0E1),
      card: Color(0xFFFBF7EC),
      high: Color(0xFFE3DBC1),
      text: Color(0xFF2E2A1A),
      muted: Color(0xFF625A40),
      line: Color(0xFFCDC09A),
      support: Color(0xFF7A8F3E),
    ),
    'bauhaus': SkinPalette(
      Finish.filo,
      light: true,
      bg: Color(0xFFF3EEE1),
      low: Color(0xFFF8F5EC),
      card: Color(0xFFFFFDF6),
      high: Color(0xFFE6DDC8),
      text: Color(0xFF1B1B1B),
      muted: Color(0xFF57524A),
      line: Color(0xFF1B1B1B),
      support: Color(0xFF1F4E9E),
    ),
    'terrario': SkinPalette(
      Finish.vidrio,
      bg: Color(0xFF0D1F17),
      low: Color(0xFF11261C),
      card: Color(0xFF162F24),
      high: Color(0xFF224535),
      text: Color(0xFFECF6EC),
      muted: Color(0xFFA6C2B0),
      line: Color(0xFF2F5A45),
      support: Color(0xFFC9A26B),
    ),
    'steampunk': SkinPalette(
      Finish.relieve,
      bg: Color(0xFF1A120B),
      low: Color(0xFF21170E),
      card: Color(0xFF2D2014),
      high: Color(0xFF422F1D),
      text: Color(0xFFF6E8CF),
      muted: Color(0xFFC6AD84),
      line: Color(0xFF7E5B2C),
      support: Color(0xFFD07B4A),
    ),
    'noir': SkinPalette(
      Finish.filo,
      bg: Color(0xFF0C0C0C),
      low: Color(0xFF111111),
      card: Color(0xFF181818),
      high: Color(0xFF272727),
      text: Color(0xFFF1EFEA),
      muted: Color(0xFFABA8A2),
      line: Color(0xFF3C3B39),
      support: Color(0xFFA8A49A),
    ),
    'gatsby': SkinPalette(
      Finish.doble,
      bg: Color(0xFF0B0F14),
      low: Color(0xFF0E1319),
      card: Color(0xFF121921),
      high: Color(0xFF1E2832),
      text: Color(0xFFF6EFDD),
      muted: Color(0xFFB7AF9B),
      line: Color(0xFF866B2B),
      support: Color(0xFFF1DFA6),
    ),
    'sistema': SkinPalette(
      Finish.neon,
      bg: Color(0xFF040711),
      low: Color(0xFF080F1E),
      card: Color(0xFF0B1628),
      high: Color(0xFF142742),
      text: Color(0xFFE6F4FF),
      muted: Color(0xFF92B1CD),
      line: Color(0xFF1D4F78),
      support: Color(0xFFA66BFF),
    ),
    'shonen': SkinPalette(
      Finish.tinta,
      light: true,
      bg: Color(0xFFFBF7EC),
      low: Color(0xFFFFFDF7),
      card: Color(0xFFFFFFFF),
      high: Color(0xFFEFE8D6),
      text: Color(0xFF141414),
      muted: Color(0xFF54504A),
      line: Color(0xFF141414),
      support: Color(0xFF0E7F9A),
    ),
  };
}

/// Superficies del estilo activo: `context.surface`.
@immutable
class SonoraSurface extends ThemeExtension<SonoraSurface> {
  const SonoraSurface(this.palette, this.fx, this.accent, {this.black = false});

  final SkinPalette palette;
  final SkinFx fx;

  /// Acento ya ajustado para leerse sobre las tarjetas.
  final Color accent;

  /// Negro puro (AMOLED): fondo y barras apagados.
  final bool black;

  bool get light => palette.light;
  Color get bg => black ? Colors.black : palette.bg;
  Color get low => black ? Colors.black : palette.low;
  Color get cardColor => palette.card;
  Color get high => palette.high;
  Color get text => palette.text;
  Color get muted => palette.muted;
  Color get line => palette.line;

  /// Separadores y cantos de las barras.
  Color get hairline => line.withValues(alpha: 0.6);

  Color get onAccent =>
      contrastRatio(Colors.white, accent) >= 4.5 ||
          contrastRatio(Colors.white, accent) >=
              contrastRatio(Colors.black, accent)
      ? Colors.white
      : Colors.black;

  /// Relleno de lo elegido (chip activo, pestaña, botón suave).
  Color get tonal => Color.alphaBlend(
    accent.withValues(alpha: light ? 0.16 : 0.24),
    palette.card,
  );

  /// Tonos de momentos y mezclas: solo colores del estilo.
  List<Color> get tones => fx == const SkinFx()
      ? (light ? _tonesLight : _tonesDark)
      : [accent, readable(palette.support, palette)];

  // El estilo Original sí lleva varios colores, todos con el mismo peso.
  static const _tonesDark = [
    Color(0xFFE88A7D),
    Color(0xFF7FC7B5),
    Color(0xFFE3B565),
    Color(0xFF8FB2EC),
    Color(0xFFE492B4),
    Color(0xFFA79BEA),
    Color(0xFFA9C47B),
    Color(0xFF79C0DB),
  ];
  static const _tonesLight = [
    Color(0xFFB4483A),
    Color(0xFF257A66),
    Color(0xFF8D6312),
    Color(0xFF335FA8),
    Color(0xFFA83C6C),
    Color(0xFF5B4CB0),
    Color(0xFF53732A),
    Color(0xFF22708E),
  ];

  // ── Formas ──────────────────────────────────────────────────────────

  double get radius => fx.radius;

  /// Piezas chicas: casillas, accesos, filas.
  double get tileRadius => switch (fx.shape) {
    SkinShape.redonda || SkinShape.capsula => math.min(fx.radius, 12),
    _ => math.min(fx.radius, 8),
  };

  double get coverRadius => switch (fx.shape) {
    SkinShape.redonda || SkinShape.capsula => math.min(fx.radius, 14),
    _ => math.min(fx.radius, 10),
  };

  double get lineWidth => switch (palette.finish) {
    Finish.liso => 0,
    Finish.tinta => math.max(1.5, math.min(fx.border, 2)),
    _ => fx.border > 0 ? math.min(fx.border, 2) : 1,
  };

  OutlinedBorder shape([double? r, BorderSide side = BorderSide.none]) =>
      SkinLook.shapeOf(fx, radius: r ?? radius, side: side);

  /// Botones y chips: cápsula en los estilos redondeados; en el resto, la
  /// misma esquina que las tarjetas.
  OutlinedBorder get button => switch (fx.shape) {
    SkinShape.redonda ||
    SkinShape.capsula when fx.radius >= 14 => const StadiumBorder(),
    _ => shape(math.min(fx.radius, 8)),
  };

  /// Botón de reproducir y otros de ícono con relleno.
  OutlinedBorder get round => switch (fx.shape) {
    SkinShape.redonda ||
    SkinShape.capsula when fx.radius >= 10 => const CircleBorder(),
    SkinShape.papel => const CircleBorder(),
    _ => shape(math.min(fx.radius, 10)),
  };

  OutlinedBorder get cover => shape(coverRadius);

  // ── Decoraciones ────────────────────────────────────────────────────

  BorderSide get _side => switch (palette.finish) {
    Finish.liso => BorderSide.none,
    Finish.vidrio => BorderSide(
      color: Color.lerp(
        line,
        light ? Colors.white : text,
        light ? 0.35 : 0.12,
      )!.withValues(alpha: 0.9),
      width: lineWidth,
    ),
    _ => BorderSide(color: line, width: lineWidth),
  };

  Gradient? _fill(Color c) {
    final (top, bottom) = switch (palette.finish) {
      Finish.vidrio => light ? (0.7, 0.0) : (0.09, 0.0),
      Finish.relieve => light ? (0.8, 0.10) : (0.07, 0.16),
      _ => (0.0, 0.0),
    };
    if (top == 0) return null;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color.lerp(c, Colors.white, top)!,
        Color.lerp(c, light ? line : Colors.black, bottom)!,
      ],
    );
  }

  /// Tarjeta del estilo. [raised] flota sobre el contenido (mini
  /// reproductor); [selected] marca lo activo; [color] cambia el relleno.
  ShapeDecoration card({
    bool raised = false,
    bool selected = false,
    Color? color,
    double? r,
  }) {
    final f = palette.finish;
    final fill =
        color ?? (selected ? tonal : (raised && !light ? high : cardColor));
    var side = _side;
    if (selected) {
      side = BorderSide(color: accent, width: math.max(1.2, lineWidth));
    } else if (r != null && r < radius + 0.1 && r <= tileRadius) {
      // Piezas chicas: el mismo borde, más callado, para que muchas juntas
      // no compitan con las tarjetas.
      if (f != Finish.tinta && side.style != BorderStyle.none && !light) {
        side = BorderSide(color: line.withValues(alpha: 0.55));
      }
    } else if (raised && f == Finish.neon) {
      side = BorderSide(color: accent.withValues(alpha: 0.6), width: lineWidth);
    }
    final base = shape(r, side);
    final gradient = _fill(fill);
    return ShapeDecoration(
      color: gradient == null ? fill : null,
      gradient: gradient,
      shape: f == Finish.doble && r == null
          ? DoubleBorder(base, inner: line.withValues(alpha: 0.45))
          : base,
      shadows: _shadows(raised),
    );
  }

  List<BoxShadow> _shadows(bool raised) => switch (palette.finish) {
    Finish.tinta => [
      BoxShadow(
        color: light ? line : const Color(0xFF05030C),
        offset: const Offset(2.5, 2.5),
      ),
    ],
    Finish.neon when raised => [
      BoxShadow(color: accent.withValues(alpha: 0.28), blurRadius: 16),
    ],
    Finish.papel when !raised => [
      BoxShadow(
        color: text.withValues(alpha: 0.07),
        blurRadius: 8,
        offset: const Offset(0, 2),
      ),
    ],
    _ when raised => [
      BoxShadow(
        color: light
            ? text.withValues(alpha: 0.18)
            : Colors.black.withValues(alpha: 0.55),
        blurRadius: 18,
        offset: const Offset(0, 6),
      ),
    ],
    _ => const [],
  };

  /// Color que se lee sobre las tarjetas de [p] (4.5:1), corrido lo justo.
  static Color readable(Color c, SkinPalette p) {
    final hsl = HSLColor.fromColor(c);
    bool ok(Color x) =>
        contrastRatio(x, p.card) >= 4.5 &&
        contrastRatio(x, p.bg) >= 4.5 &&
        contrastRatio(x, p.high) >= (p.light ? 4 : 4.2);
    var l = hsl.lightness;
    var out = c;
    while (!ok(out) && l > 0.02 && l < 0.98) {
      l += p.light ? -0.02 : 0.02;
      // Al oscurecer un pastel se baja la saturación: si no, chilla.
      out = hsl
          .withSaturation(hsl.saturation * (p.light ? 0.78 : 1))
          .withLightness(l.clamp(0, 1))
          .toColor();
    }
    return out;
  }

  ColorScheme get scheme {
    final p = palette;
    final support = readable(p.support, p);
    Color over(Color c, double a) =>
        Color.alphaBlend(c.withValues(alpha: a), p.card);
    return ColorScheme(
      brightness: light ? Brightness.light : Brightness.dark,
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: over(accent, light ? 0.18 : 0.26),
      onPrimaryContainer: text,
      secondary: support,
      onSecondary: contrastRatio(Colors.white, support) >= 4.5
          ? Colors.white
          : Colors.black,
      secondaryContainer: tonal,
      onSecondaryContainer: text,
      tertiary: support,
      onTertiary: contrastRatio(Colors.white, support) >= 4.5
          ? Colors.white
          : Colors.black,
      tertiaryContainer: over(support, light ? 0.16 : 0.2),
      onTertiaryContainer: text,
      error: light ? const Color(0xFFB3261E) : const Color(0xFFFF8A80),
      onError: light ? Colors.white : Colors.black,
      errorContainer: light ? const Color(0xFFF9DEDC) : const Color(0xFF5C1A1B),
      onErrorContainer: light
          ? const Color(0xFF410E0B)
          : const Color(0xFFFFDAD6),
      surface: low,
      onSurface: text,
      onSurfaceVariant: muted,
      surfaceDim: bg,
      surfaceBright: p.high,
      surfaceContainerLowest: bg,
      surfaceContainerLow: low,
      surfaceContainer: p.card,
      surfaceContainerHigh: Color.lerp(p.card, p.high, 0.5)!,
      surfaceContainerHighest: p.high,
      outline: Color.lerp(line, muted, 0.45)!,
      outlineVariant: line,
      inverseSurface: text,
      onInverseSurface: p.card,
      inversePrimary: accent,
      surfaceTint: Colors.transparent,
      shadow: Colors.black,
      scrim: Colors.black,
    );
  }

  @override
  SonoraSurface copyWith() => this;

  @override
  SonoraSurface lerp(covariant SonoraSurface? other, double t) =>
      t < 0.5 ? this : other ?? this;

  @override
  bool operator ==(Object other) =>
      other is SonoraSurface &&
      other.palette == palette &&
      other.fx == fx &&
      other.accent == accent &&
      other.black == black;

  @override
  int get hashCode => Object.hash(palette, fx, accent, black);
}

extension SonoraSurfaceX on BuildContext {
  SonoraSurface get surface {
    final t = Theme.of(this);
    return t.extension<SonoraSurface>() ??
        SonoraSurface(
          t.brightness == Brightness.light
              ? SkinPalette.originalLight
              : SkinPalette.originalDark,
          const SkinFx(),
          t.colorScheme.primary,
        );
  }
}

/// Borde del estilo más un filete fino por dentro.
class DoubleBorder extends OutlinedBorder {
  DoubleBorder(this.base, {required this.inner, this.gap = 3.5})
    : super(side: base.side);
  final OutlinedBorder base;
  final Color inner;
  final double gap;

  @override
  EdgeInsetsGeometry get dimensions => base.dimensions;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      base.getInnerPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      base.getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    base.paint(canvas, rect, textDirection: textDirection);
    if (rect.shortestSide < 40) return;
    canvas.drawPath(
      base.getOuterPath(rect.deflate(gap), textDirection: textDirection),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = inner,
    );
  }

  @override
  DoubleBorder scale(double t) =>
      DoubleBorder(base.scale(t) as OutlinedBorder, inner: inner, gap: gap * t);

  @override
  DoubleBorder copyWith({BorderSide? side}) => DoubleBorder(
    base.copyWith(side: side),
    inner: inner,
    gap: gap,
  );

  @override
  bool operator ==(Object other) =>
      other is DoubleBorder &&
      other.base == base &&
      other.inner == inner &&
      other.gap == gap;

  @override
  int get hashCode => Object.hash(base, inner, gap);
}

/// Tarjeta del estilo activo, tocable si se da [onTap].
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.autofocus = false,
    this.raised = false,
    this.selected = false,
    this.color,
    this.radius,
    this.padding,
    this.blur = false,
  });
  final Widget child;
  final VoidCallback? onTap, onLongPress;
  final bool autofocus, raised, selected;

  /// Deja ver, desenfocado, lo que hay detrás.
  final bool blur;
  final Color? color;
  final double? radius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final s = context.surface;
    final d = s.card(
      raised: raised,
      selected: selected,
      color: blur
          ? (color ?? (s.light ? s.cardColor : s.high)).withValues(alpha: 0.8)
          : color,
      r: radius,
    );
    Widget w = padding == null
        ? child
        : Padding(padding: padding!, child: child);
    if (onTap != null || onLongPress != null) {
      w = InkWell(
        autofocus: autofocus,
        onTap: onTap,
        onLongPress: onLongPress,
        child: w,
      );
    }
    // El relleno va recortado y el borde encima, para que una portada
    // pegada al canto no lo tape.
    Widget behind(Widget child) => !blur
        ? child
        : ClipPath(
            clipper: ShapeBorderClipper(shape: s.shape(radius)),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: child,
            ),
          );
    return DecoratedBox(
      decoration: ShapeDecoration(shape: s.shape(radius), shadows: d.shadows),
      child: behind(
        DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(shape: d.shape),
          child: Material(
            type: MaterialType.transparency,
            shape: s.shape(radius),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: BoxDecoration(color: d.color, gradient: d.gradient),
              child: w,
            ),
          ),
        ),
      ),
    );
  }
}

/// Recorte con la esquina del estilo (portadas e imágenes).
class SurfaceClip extends StatelessWidget {
  const SurfaceClip({super.key, required this.child, this.radius});
  final Widget child;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final s = context.surface;
    final shape = s.shape(radius ?? s.coverRadius);
    // Con esquinas redondas, el recorte barato.
    return shape is RoundedRectangleBorder
        ? ClipRRect(borderRadius: shape.borderRadius, child: child)
        : ClipPath(
            clipper: ShapeBorderClipper(shape: shape),
            child: child,
          );
  }
}

/// Botón de reproducir de tarjetas y listas: igual en toda la app.
class PlayBadge extends StatelessWidget {
  const PlayBadge({
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.playing = false,
    this.size = 48,
    this.tonal = false,
  });
  final String tooltip;
  final VoidCallback? onPressed;
  final bool playing, tonal;
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = context.surface;
    final style = ButtonStyle(
      fixedSize: WidgetStatePropertyAll(Size.square(size)),
      minimumSize: WidgetStatePropertyAll(Size.square(size)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      iconSize: WidgetStatePropertyAll(size * 0.56),
      visualDensity: VisualDensity.standard,
      shape: WidgetStatePropertyAll(s.round),
    );
    final icon = Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded);
    return tonal
        ? IconButton.filledTonal(
            tooltip: tooltip,
            style: style,
            onPressed: onPressed,
            icon: icon,
          )
        : IconButton.filled(
            tooltip: tooltip,
            style: style,
            onPressed: onPressed,
            icon: icon,
          );
  }
}

/// Círculo o placa con un ícono, para encabezar filas.
class IconPlate extends StatelessWidget {
  const IconPlate(this.icon, {super.key, this.tone, this.size = 40});
  final IconData icon;
  final Color? tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = context.surface;
    final c = tone ?? s.accent;
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: c.withValues(alpha: s.light ? 0.13 : 0.17),
          shape: s.shape(s.tileRadius),
        ),
        child: Icon(icon, color: c, size: size * 0.55),
      ),
    );
  }
}

/// Título que siempre entra: baja un poco de tamaño y, si no alcanza, pasa
/// a dos líneas antes de cortarse.
class FitTitle extends StatelessWidget {
  const FitTitle(
    this.text, {
    super.key,
    this.style,
    this.minScale = 0.8,
    this.maxLines = 2,
    this.semanticsLabel,
  });
  final String text;
  final String? semanticsLabel;
  final TextStyle? style;
  final double minScale;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final st = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        // [w]: ninguna palabra puede partirse al medio.
        bool fits(double k, int lines) {
          final p = TextPainter(
            text: TextSpan(
              text: text,
              style: st.copyWith(fontSize: st.fontSize! * k),
            ),
            maxLines: lines,
            textScaler: scaler,
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: box.maxWidth);
          final ok =
              !p.didExceedMaxLines && p.minIntrinsicWidth <= box.maxWidth;
          p.dispose();
          return ok;
        }

        var scale = minScale;
        search:
        for (var lines = 1; lines <= maxLines; lines++) {
          for (var k = 1.0; k >= minScale - 0.001; k -= 0.05) {
            if (fits(k, lines)) {
              scale = k;
              break search;
            }
          }
        }
        return Text(
          text,
          semanticsLabel: semanticsLabel,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: st.copyWith(fontSize: st.fontSize! * scale),
        );
      },
    );
  }
}

/// En la TV lo elegido se marca más fuerte.
bool get tvFocusStrong => DeviceInfo.form == DeviceForm.tv;
