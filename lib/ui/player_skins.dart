import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import '../core/settings.dart';

/// Estilos de la pantalla de reproducción. Cada uno cambia el fondo, la
/// portada, la letra y los colores, y tiene su propia personalización.
class PlayerSkin {
  const PlayerSkin({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.colors,
    this.variants = const [],
    this.variantLabel = 'Variante',
    this.light = false,
    this.font,
    this.upper = false,
    this.bg = const Color(0xFF0B0B0D),
  });

  final String id;
  final String name;
  final String description;
  final IconData icon;

  /// Colores de acento para elegir (el primero es el de fábrica).
  final List<Color> colors;

  /// Opciones propias del estilo (p. ej. tipo de madera del tocadiscos).
  final List<String> variants;
  final String variantLabel;
  final bool light;
  final String? font;
  final bool upper;

  /// Color de fondo de las pantallas cuando el estilo se usa en toda la app.
  final Color bg;

  static const all = [
    PlayerSkin(
      id: 'original',
      name: 'Original',
      description: 'Fondo con el color de la portada',
      icon: Icons.album,
      colors: [Color(0xFFFF5A5F)],
    ),
    PlayerSkin(
      id: 'futurista',
      bg: Color(0xFF04060C),
      name: 'Futurista',
      description: 'Interfaz holográfica con rejilla y anillos que giran',
      icon: Icons.memory,
      colors: [
        Color(0xFF00E5FF),
        Color(0xFF39FF14),
        Color(0xFFFF2BD6),
        Color(0xFFFFD400),
      ],
      variants: ['Rejilla', 'Circuito', 'Radar'],
      variantLabel: 'Fondo',
      font: 'monospace',
      upper: true,
    ),
    PlayerSkin(
      id: 'tocadiscos',
      bg: Color(0xFF1E140C),
      name: 'Tocadiscos',
      description: 'Vinilo que gira con brazo y madera clásica',
      icon: Icons.album_outlined,
      colors: [
        Color(0xFFD4A15A),
        Color(0xFFB0413E),
        Color(0xFF6D8B74),
        Color(0xFFEDE0C8),
      ],
      variants: ['Nogal', 'Roble claro', 'Negro piano'],
      variantLabel: 'Madera',
      font: 'serif',
    ),
    PlayerSkin(
      id: 'anime',
      bg: Color(0xFF241A44),
      name: 'Anime',
      description: 'Cielo pastel, pétalos de sakura y destellos',
      icon: Icons.local_florist,
      colors: [
        Color(0xFFFF7EB6),
        Color(0xFF7EC8FF),
        Color(0xFFB69CFF),
        Color(0xFFFFC46B),
      ],
      variants: ['Sakura', 'Atardecer', 'Noche estrellada'],
      variantLabel: 'Escena',
    ),
    PlayerSkin(
      id: 'rock',
      bg: Color(0xFF120606),
      name: 'Rock',
      description: 'Negro y rojo, llamas y portada tipo póster',
      icon: Icons.whatshot,
      colors: [
        Color(0xFFFF2A2A),
        Color(0xFFFF8A00),
        Color(0xFFE0E0E0),
        Color(0xFF9D4EDD),
      ],
      variants: ['Llamas', 'Escenario', 'Grunge'],
      variantLabel: 'Fondo',
      upper: true,
    ),
    PlayerSkin(
      id: 'retro80',
      bg: Color(0xFF1A0B2E),
      name: 'Retro 80',
      description: 'Casete que gira sobre un atardecer synthwave',
      icon: Icons.radio,
      colors: [
        Color(0xFFFF3CAC),
        Color(0xFF00F0FF),
        Color(0xFFFFB000),
        Color(0xFF8A2BE2),
      ],
      variants: ['Casete', 'Portada'],
      variantLabel: 'Centro',
    ),
    PlayerSkin(
      id: 'galaxia',
      bg: Color(0xFF05030F),
      name: 'Galaxia',
      description: 'Estrellas, nebulosa y la portada como un planeta',
      icon: Icons.auto_awesome,
      colors: [
        Color(0xFF9B8CFF),
        Color(0xFF4DD0E1),
        Color(0xFFFF8A80),
        Color(0xFFFFFFFF),
      ],
      variants: ['Pocas estrellas', 'Muchas estrellas'],
      variantLabel: 'Cielo',
    ),
    PlayerSkin(
      id: 'oceano',
      bg: Color(0xFF01223F),
      name: 'Océano',
      description: 'Olas que se mueven y burbujas que suben',
      icon: Icons.waves,
      colors: [
        Color(0xFF4FC3F7),
        Color(0xFF26A69A),
        Color(0xFF80DEEA),
        Color(0xFFFFAB91),
      ],
      variants: ['Mar abierto', 'Laguna', 'Noche'],
      variantLabel: 'Agua',
    ),
    PlayerSkin(
      id: 'minimal',
      bg: Color(0xFFF4F1EA),
      name: 'Minimal',
      description: 'Claro, limpio y con letra grande',
      icon: Icons.crop_square,
      colors: [
        Color(0xFF111111),
        Color(0xFFE4572E),
        Color(0xFF2E86AB),
        Color(0xFF3BB273),
      ],
      variants: ['Papel', 'Blanco puro'],
      variantLabel: 'Fondo',
      light: true,
    ),
    PlayerSkin(
      id: 'pixel',
      bg: Color(0xFF0E0B1E),
      name: 'Pixel arcade',
      description: 'Videojuego de 8 bits con portada pixelada',
      icon: Icons.videogame_asset,
      colors: [
        Color(0xFF7CFF4F),
        Color(0xFFFF4F9A),
        Color(0xFF4FC3FF),
        Color(0xFFFFE74F),
      ],
      variants: ['Pixelada', 'Nítida'],
      variantLabel: 'Portada',
      font: 'monospace',
      upper: true,
    ),
    PlayerSkin(
      id: 'cyberpunk',
      bg: Color(0xFF0A0614),
      name: 'Cyberpunk',
      description: 'Ciudad de neón bajo la lluvia, de noche',
      icon: Icons.location_city,
      colors: [
        Color(0xFFFF2E97),
        Color(0xFF00F5D4),
        Color(0xFFFEE440),
        Color(0xFF9B5DE5),
      ],
      variants: ['Lluvia', 'Sin lluvia'],
      variantLabel: 'Clima',
      upper: true,
    ),
    PlayerSkin(
      id: 'aurora',
      bg: Color(0xFF031018),
      name: 'Aurora boreal',
      description: 'Cortinas de luz que ondulan sobre un cielo polar',
      icon: Icons.nights_stay,
      colors: [
        Color(0xFF3DFFB0),
        Color(0xFF7C4DFF),
        Color(0xFF40C4FF),
        Color(0xFFFF6E9C),
      ],
      variants: ['Verde', 'Multicolor'],
      variantLabel: 'Luces',
    ),
    PlayerSkin(
      id: 'lava',
      bg: Color(0xFF1A0505),
      name: 'Lámpara de lava',
      description: 'Burbujas de colores que suben y bajan sin parar',
      icon: Icons.bubble_chart,
      colors: [
        Color(0xFFFF6B35),
        Color(0xFFFF3D7F),
        Color(0xFFB388FF),
        Color(0xFF00E5A0),
      ],
      variants: ['Clásica', 'Psicodélica'],
      variantLabel: 'Mezcla',
    ),
    PlayerSkin(
      id: 'matrix',
      bg: Color(0xFF000A02),
      name: 'Matrix',
      description: 'Lluvia de código verde, como dentro de la máquina',
      icon: Icons.terminal,
      colors: [
        Color(0xFF00FF41),
        Color(0xFF00E5FF),
        Color(0xFFFF1744),
        Color(0xFFFFD600),
      ],
      variants: ['Lenta', 'Rápida'],
      variantLabel: 'Lluvia',
      font: 'monospace',
    ),
    PlayerSkin(
      id: 'vaporwave',
      bg: Color(0xFF1B0F2E),
      name: 'Vaporwave',
      description: 'Sol a rayas, pastel rosa y turquesa, figuras flotando',
      icon: Icons.wb_twilight,
      colors: [
        Color(0xFFFF71CE),
        Color(0xFF01CDFE),
        Color(0xFF05FFA1),
        Color(0xFFB967FF),
      ],
      variants: ['Atardecer', 'Medianoche'],
      variantLabel: 'Cielo',
    ),
  ];

  static PlayerSkin byId(String id) =>
      all.firstWhere((s) => s.id == id, orElse: () => all.first);
}

/// Opciones elegidas para un estilo.
class SkinOpts {
  SkinOpts(this.skin, Map<String, dynamic>? m)
    : color = Color((m?['color'] as int?) ?? skin.colors.first.toARGB32()),
      motion = (m?['motion'] as int?) ?? 1,
      viz = (m?['viz'] as bool?) ?? true,
      variant = ((m?['variant'] as int?) ?? 0).clamp(
        0,
        math.max(0, skin.variants.length - 1),
      );

  factory SkinOpts.of(Settings s) {
    final skin = PlayerSkin.byId(s.playerSkin);
    return SkinOpts(skin, s.skinOpts[skin.id]);
  }

  final PlayerSkin skin;
  final Color color;

  /// 0 quieto, 1 suave, 2 mucho movimiento.
  final int motion;
  final bool viz;
  final int variant;

  /// Igual pero con movimiento suave (para el fondo de toda la app).
  SkinOpts get calm => SkinOpts(skin, {
    'color': color.toARGB32(),
    'motion': math.min(motion, 1),
    'viz': viz,
    'variant': variant,
  });

  @override
  bool operator ==(Object other) =>
      other is SkinOpts &&
      other.skin.id == skin.id &&
      other.color == color &&
      other.motion == motion &&
      other.viz == viz &&
      other.variant == variant;

  @override
  int get hashCode => Object.hash(skin.id, color, motion, viz, variant);

  /// Fondo claro (texto oscuro): minimal y la variante Sakura del anime.
  bool get light => skin.light || (skin.id == 'anime' && variant == 0);
}

/// Reloj de animación compartido por fondo, portada y barras.
class SkinClock extends StatefulWidget {
  const SkinClock({super.key, required this.builder, this.speed = 1});
  final Widget Function(BuildContext context, double t) builder;
  final double speed;

  @override
  State<SkinClock> createState() => _SkinClockState();
}

class _SkinClockState extends State<SkinClock>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(hours: 1),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        widget.speed == 0;
    if (still) {
      _c.stop();
      return widget.builder(context, 0);
    }
    if (!_c.isAnimating) _c.repeat();
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) =>
          widget.builder(context, _c.value * 3600 * widget.speed),
    );
  }
}

double _speed(SkinOpts o) => switch (o.motion) {
  0 => 0,
  2 => 1.8,
  _ => 1,
};

/// Fondo animado del estilo.
class SkinBackground extends StatelessWidget {
  const SkinBackground(this.opts, {super.key});
  final SkinOpts opts;

  @override
  Widget build(BuildContext context) => SkinClock(
    speed: _speed(opts),
    builder: (context, t) => CustomPaint(
      painter: _BgPainter(opts, t),
      child: const SizedBox.expand(),
    ),
  );
}

class _BgPainter extends CustomPainter {
  _BgPainter(this.o, this.t);
  final SkinOpts o;
  final double t;

  @override
  void paint(Canvas c, Size s) {
    final r = Offset.zero & s;
    final a = o.color;
    switch (o.skin.id) {
      case 'futurista':
        c.drawRect(r, Paint()..color = const Color(0xFF04060C));
        _glow(c, Offset(s.width * 0.5, s.height * 0.3), s.width, a, 0.18);
        final line = Paint()
          ..color = a.withValues(alpha: 0.22)
          ..strokeWidth = 1;
        if (o.variant == 1) {
          // Circuito: pistas en L con nodos.
          final rnd = math.Random(7);
          for (var i = 0; i < 28; i++) {
            final x = rnd.nextDouble() * s.width;
            final y = rnd.nextDouble() * s.height;
            final w = 30 + rnd.nextDouble() * 80;
            final p = Path()
              ..moveTo(x, y)
              ..lineTo(x + w, y)
              ..lineTo(x + w, y + w * 0.6);
            c.drawPath(p, line..style = PaintingStyle.stroke);
            final pulse = (math.sin(t * 2 + i) + 1) / 2;
            c.drawCircle(
              Offset(x + w, y + w * 0.6),
              2.5,
              Paint()..color = a.withValues(alpha: 0.3 + 0.6 * pulse),
            );
          }
        } else if (o.variant == 2) {
          // Radar: círculos y barrido.
          final ctr = Offset(s.width / 2, s.height * 0.32);
          for (var i = 1; i <= 6; i++) {
            c.drawCircle(
              ctr,
              i * s.width * 0.12,
              line..style = PaintingStyle.stroke,
            );
          }
          final ang = t * 1.2;
          c.drawArc(
            Rect.fromCircle(center: ctr, radius: s.width * 0.72),
            ang,
            0.5,
            true,
            Paint()
              ..shader = SweepGradient(
                startAngle: ang,
                endAngle: ang + 0.5,
                colors: [a.withValues(alpha: 0), a.withValues(alpha: 0.25)],
                transform: GradientRotation(ang),
              ).createShader(Rect.fromCircle(center: ctr, radius: s.width)),
          );
        } else {
          // Rejilla en perspectiva que avanza.
          final hy = s.height * 0.55;
          for (var i = -12; i <= 12; i++) {
            c.drawLine(
              Offset(s.width / 2 + i * 8, hy),
              Offset(s.width / 2 + i * s.width * 0.18, s.height),
              line,
            );
          }
          final off = (t * 0.6) % 1;
          for (var i = 0; i < 14; i++) {
            final k = (i + off) / 14;
            final y = hy + (s.height - hy) * k * k;
            c.drawLine(Offset(0, y), Offset(s.width, y), line);
          }
        }
        // Línea de escaneo.
        final sy = (t * 60) % (s.height + 80) - 40;
        c.drawRect(
          Rect.fromLTWH(0, sy, s.width, 40),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                a.withValues(alpha: 0),
                a.withValues(alpha: 0.10),
                a.withValues(alpha: 0),
              ],
            ).createShader(Rect.fromLTWH(0, sy, s.width, 40)),
        );
        _corners(c, s, a);
      case 'tocadiscos':
        final wood = [
          [const Color(0xFF4A2C17), const Color(0xFF2B180B)],
          [const Color(0xFFB8875A), const Color(0xFF8A603A)],
          [const Color(0xFF1A1A1A), const Color(0xFF050505)],
        ][o.variant];
        c.drawRect(
          r,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: wood,
            ).createShader(r),
        );
        if (o.variant != 2) {
          // Vetas de la madera.
          final g = Paint()
            ..color = Colors.black.withValues(alpha: 0.10)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2;
          for (var y = 0.0; y < s.height; y += 14) {
            final p = Path()..moveTo(0, y);
            for (var x = 0.0; x <= s.width; x += 20) {
              p.lineTo(x, y + 4 * math.sin(x / 60 + y / 37));
            }
            c.drawPath(p, g);
          }
        }
        c.drawRect(
          r,
          Paint()
            ..shader = RadialGradient(
              colors: [
                Colors.transparent,
                Colors.black.withValues(alpha: 0.55),
              ],
              radius: 1.1,
            ).createShader(r),
        );
      case 'anime':
        final sky = [
          [const Color(0xFFFFD6E8), const Color(0xFFBEE3FF)],
          [const Color(0xFFFFB38A), const Color(0xFF8E6CC9)],
          [const Color(0xFF1B1446), const Color(0xFF3C2A7A)],
        ][o.variant];
        c.drawRect(
          r,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: sky,
            ).createShader(r),
        );
        if (o.variant == 2) _stars(c, s, 60, t, Colors.white);
        // Pétalos que caen.
        final rnd = math.Random(3);
        for (var i = 0; i < 26; i++) {
          final sp = 18 + rnd.nextDouble() * 30;
          final x0 = rnd.nextDouble() * s.width;
          final y =
              (rnd.nextDouble() * s.height + t * sp) % (s.height + 40) - 20;
          final x = x0 + 20 * math.sin(t * 0.8 + i);
          c.save();
          c.translate(x, y);
          c.rotate(t * 0.9 + i);
          c.drawOval(
            const Rect.fromLTWH(-6, -3.5, 12, 7),
            Paint()
              ..color = Color.lerp(
                const Color(0xFFFFB7D5),
                a,
                0.3,
              )!.withValues(alpha: 0.85),
          );
          c.restore();
        }
      case 'rock':
        c.drawRect(r, Paint()..color = const Color(0xFF070505));
        if (o.variant == 1) {
          // Escenario: focos que barren.
          for (var i = 0; i < 3; i++) {
            final ang = math.sin(t * 0.7 + i * 2) * 0.5;
            final top = Offset(s.width * (0.2 + 0.3 * i), 0);
            final p = Path()
              ..moveTo(top.dx, 0)
              ..lineTo(top.dx + s.height * math.tan(ang - 0.18), s.height)
              ..lineTo(top.dx + s.height * math.tan(ang + 0.18), s.height)
              ..close();
            c.drawPath(
              p,
              Paint()
                ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [a.withValues(alpha: 0.35), a.withValues(alpha: 0)],
                ).createShader(r),
            );
          }
        } else if (o.variant == 2) {
          // Grunge: rayones.
          final rnd = math.Random(11);
          final p = Paint()
            ..color = Colors.white.withValues(alpha: 0.05)
            ..strokeWidth = 1;
          for (var i = 0; i < 90; i++) {
            final x = rnd.nextDouble() * s.width;
            final y = rnd.nextDouble() * s.height;
            c.drawLine(Offset(x, y), Offset(x + 40, y + 70), p);
          }
          _glow(c, Offset(s.width / 2, s.height * 0.35), s.width, a, 0.16);
        } else {
          // Llamas: lenguas de fuego que suben desde abajo.
          for (var layer = 0; layer < 3; layer++) {
            final p = Path()..moveTo(0, s.height);
            for (var x = 0.0; x <= s.width; x += 8) {
              final h =
                  s.height *
                  (0.18 + 0.07 * layer) *
                  (0.6 +
                      0.4 *
                          math.sin(x / (30 + layer * 10) + t * (3 + layer)) *
                          math.cos(x / 53 - t * 2));
              p.lineTo(x, s.height - h.abs());
            }
            p
              ..lineTo(s.width, s.height)
              ..close();
            c.drawPath(
              p,
              Paint()
                ..color = Color.lerp(
                  a,
                  const Color(0xFFFFC400),
                  layer / 3,
                )!.withValues(alpha: 0.35 - layer * 0.08),
            );
          }
          _glow(c, Offset(s.width / 2, s.height), s.width * 1.2, a, 0.25);
        }
      case 'retro80':
        final hy = s.height * 0.52;
        c.drawRect(
          r,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF12002B), Color(0xFF4A0E5C), Color(0xFFFF6A3D)],
              stops: [0, 0.4, 0.52],
            ).createShader(r),
        );
        // Sol con franjas.
        final sun = Offset(s.width / 2, hy);
        final sr = s.width * 0.32;
        c.save();
        c.clipRect(Rect.fromLTRB(0, 0, s.width, hy));
        c.drawCircle(
          sun,
          sr,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFE259), Color(0xFFFF3CAC)],
            ).createShader(Rect.fromCircle(center: sun, radius: sr)),
        );
        for (var i = 0; i < 6; i++) {
          final y = hy - sr * 0.08 - i * sr * 0.12;
          c.drawRect(
            Rect.fromLTWH(0, y, s.width, 3.0 + (6 - i)),
            Paint()..color = const Color(0xFF4A0E5C),
          );
        }
        c.restore();
        c.drawRect(
          Rect.fromLTRB(0, hy, s.width, s.height),
          Paint()..color = const Color(0xFF0B0016),
        );
        final g = Paint()
          ..color = a.withValues(alpha: 0.7)
          ..strokeWidth = 1.2;
        for (var i = -14; i <= 14; i++) {
          c.drawLine(
            Offset(s.width / 2 + i * 10, hy),
            Offset(s.width / 2 + i * s.width * 0.2, s.height),
            g,
          );
        }
        final off = (t * 0.5) % 1;
        for (var i = 0; i < 12; i++) {
          final k = (i + off) / 12;
          c.drawLine(
            Offset(0, hy + (s.height - hy) * k * k),
            Offset(s.width, hy + (s.height - hy) * k * k),
            g,
          );
        }
      case 'galaxia':
        c.drawRect(r, Paint()..color = const Color(0xFF02010A));
        _glow(c, Offset(s.width * 0.2, s.height * 0.25), s.width, a, 0.22);
        _glow(
          c,
          Offset(s.width * 0.85, s.height * 0.7),
          s.width,
          const Color(0xFFFF4FA3),
          0.14,
        );
        _stars(c, s, o.variant == 1 ? 220 : 90, t, Colors.white);
      case 'oceano':
        final water = [
          [const Color(0xFF0277BD), const Color(0xFF01223F)],
          [const Color(0xFF26A69A), const Color(0xFF00363A)],
          [const Color(0xFF0B1B3A), const Color(0xFF000814)],
        ][o.variant];
        c.drawRect(
          r,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: water,
            ).createShader(r),
        );
        // Burbujas.
        final rnd = math.Random(5);
        for (var i = 0; i < 24; i++) {
          final sp = 15 + rnd.nextDouble() * 25;
          final x = rnd.nextDouble() * s.width + 6 * math.sin(t + i);
          final y =
              s.height - (rnd.nextDouble() * s.height + t * sp) % s.height;
          c.drawCircle(
            Offset(x, y),
            2 + rnd.nextDouble() * 4,
            Paint()
              ..color = Colors.white.withValues(alpha: 0.18)
              ..style = PaintingStyle.stroke,
          );
        }
        // Olas.
        for (var layer = 0; layer < 3; layer++) {
          final base = s.height * (0.78 + layer * 0.07);
          final p = Path()..moveTo(0, s.height);
          for (var x = 0.0; x <= s.width; x += 6) {
            p.lineTo(
              x,
              base +
                  10 * math.sin(x / (50 + layer * 15) + t * (1 + layer * 0.4)),
            );
          }
          p
            ..lineTo(s.width, s.height)
            ..close();
          c.drawPath(
            p,
            Paint()..color = a.withValues(alpha: 0.18 + layer * 0.08),
          );
        }
      case 'minimal':
        c.drawRect(
          r,
          Paint()
            ..color = o.variant == 1 ? Colors.white : const Color(0xFFF4F1EA),
        );
      case 'cyberpunk':
        c.drawRect(
          r,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF12052B), Color(0xFF0A0614), Color(0xFF1A0420)],
            ).createShader(r),
        );
        _glow(c, Offset(s.width * 0.7, s.height * 0.3), s.width * 0.8, a, 0.18);
        // Edificios con ventanas encendidas.
        final rnd = math.Random(21);
        var x = 0.0;
        while (x < s.width) {
          final w = 26 + rnd.nextDouble() * 50;
          final h = s.height * (0.25 + rnd.nextDouble() * 0.4);
          final top = s.height - h;
          c.drawRect(
            Rect.fromLTWH(x, top, w - 3, h),
            Paint()..color = const Color(0xFF07030F),
          );
          for (var wy = top + 8; wy < s.height - 6; wy += 12) {
            for (var wx = x + 5; wx < x + w - 9; wx += 9) {
              final on = rnd.nextDouble();
              if (on < 0.35) {
                final blink = on < 0.05 ? (math.sin(t * 3 + wx) + 1) / 2 : 1.0;
                c.drawRect(
                  Rect.fromLTWH(wx, wy, 4, 5),
                  Paint()
                    ..color = (on < 0.18 ? a : const Color(0xFF00F5D4))
                        .withValues(alpha: 0.75 * blink),
                );
              }
            }
          }
          x += w;
        }
        // Lluvia de neón.
        if (o.variant == 0) {
          final rain = Paint()
            ..strokeWidth = 1.2
            ..color = a.withValues(alpha: 0.35);
          final rr = math.Random(4);
          for (var i = 0; i < 70; i++) {
            final rx = rr.nextDouble() * s.width;
            final sp = 300 + rr.nextDouble() * 300;
            final ry =
                (rr.nextDouble() * s.height + t * sp) % (s.height + 40) - 20;
            c.drawLine(Offset(rx, ry), Offset(rx - 4, ry + 16), rain);
          }
        }
      case 'aurora':
        c.drawRect(
          r,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF020814), Color(0xFF06222E), Color(0xFF031018)],
            ).createShader(r),
        );
        _stars(c, s, 70, t, Colors.white);
        final cols = o.variant == 0
            ? [a, a, const Color(0xFF00BFA5)]
            : [a, const Color(0xFF7C4DFF), const Color(0xFFFF6E9C)];
        for (var k = 0; k < 3; k++) {
          final base = s.height * (0.22 + k * 0.12);
          final p = Path()..moveTo(0, base);
          for (var px = 0.0; px <= s.width; px += 8) {
            p.lineTo(
              px,
              base +
                  28 * math.sin(px / (90 + k * 30) + t * (0.6 + k * 0.2)) +
                  14 * math.sin(px / 37 - t * 0.9),
            );
          }
          p
            ..lineTo(s.width, base + s.height * 0.28)
            ..lineTo(0, base + s.height * 0.28)
            ..close();
          final rect = Rect.fromLTWH(0, base - 40, s.width, s.height * 0.32);
          c.drawPath(
            p,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  cols[k].withValues(alpha: 0.42),
                  cols[k].withValues(alpha: 0),
                ],
              ).createShader(rect),
          );
        }
        // Montañas nevadas.
        final m = Path()..moveTo(0, s.height);
        for (var px = 0.0; px <= s.width; px += 10) {
          m.lineTo(
            px,
            s.height * 0.82 -
                40 * (math.sin(px / 60).abs() + math.sin(px / 23) * 0.3),
          );
        }
        m
          ..lineTo(s.width, s.height)
          ..close();
        c.drawPath(m, Paint()..color = const Color(0xFF010509));
      case 'lava':
        c.drawRect(
          r,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF2B0808), Color(0xFF120202)],
            ).createShader(r),
        );
        final blobs = o.variant == 0
            ? [a, a, const Color(0xFFFFB300), a, const Color(0xFFFF3D00)]
            : [
                a,
                const Color(0xFF00E5A0),
                const Color(0xFFB388FF),
                const Color(0xFFFF3D7F),
                const Color(0xFF40C4FF),
              ];
        for (var i = 0; i < 7; i++) {
          final col = blobs[i % blobs.length];
          final bx =
              s.width * (0.15 + 0.7 * ((i * 0.37) % 1)) +
              20 * math.sin(t * 0.4 + i);
          final by =
              s.height *
              (0.5 + 0.42 * math.sin(t * (0.18 + i * 0.03) + i * 1.7));
          final rad = s.width * (0.12 + 0.05 * math.sin(t * 0.5 + i));
          _glow(c, Offset(bx, by), rad * 1.9, col, 0.35);
          c.drawCircle(
            Offset(bx, by),
            rad,
            Paint()..color = col.withValues(alpha: 0.55),
          );
        }
      case 'matrix':
        c.drawRect(r, Paint()..color = const Color(0xFF000A02));
        const cw = 14.0;
        final rnd = math.Random(13);
        final speed = o.variant == 1 ? 2.0 : 1.0;
        for (var col = 0.0; col < s.width; col += cw) {
          final sp = (60 + rnd.nextDouble() * 120) * speed;
          final len = 8 + rnd.nextInt(18);
          final head =
              (rnd.nextDouble() * s.height + t * sp) % (s.height + len * cw);
          for (var k = 0; k < len; k++) {
            final y = head - k * cw;
            if (y < -cw || y > s.height) continue;
            final fade = 1 - k / len;
            final glyph = ((col * 7 + y ~/ cw * 13 + (t * 4).floor()) % 5)
                .toInt();
            final paint = Paint()
              ..color = (k == 0 ? Colors.white : a).withValues(
                alpha: 0.85 * fade,
              );
            // Signos sencillos hechos con barras (rápidos de dibujar).
            final gx = col + 3, gy = y;
            switch (glyph) {
              case 0:
                c.drawRect(Rect.fromLTWH(gx, gy, 7, 2), paint);
                c.drawRect(Rect.fromLTWH(gx + 3, gy, 2, 10), paint);
              case 1:
                c.drawRect(Rect.fromLTWH(gx, gy, 2, 10), paint);
                c.drawRect(Rect.fromLTWH(gx, gy + 4, 7, 2), paint);
              case 2:
                c.drawRect(Rect.fromLTWH(gx, gy + 8, 7, 2), paint);
                c.drawRect(Rect.fromLTWH(gx + 5, gy, 2, 10), paint);
              case 3:
                c.drawRect(Rect.fromLTWH(gx, gy, 7, 2), paint);
                c.drawRect(Rect.fromLTWH(gx, gy + 8, 7, 2), paint);
              default:
                c.drawRect(Rect.fromLTWH(gx + 2, gy + 2, 4, 6), paint);
            }
          }
        }
      case 'vaporwave':
        final sky = o.variant == 0
            ? [
                const Color(0xFFFF71CE),
                const Color(0xFFB967FF),
                const Color(0xFF1B0F2E),
              ]
            : [
                const Color(0xFF2B1055),
                const Color(0xFF1B0F2E),
                const Color(0xFF05010F),
              ];
        final hy = s.height * 0.58;
        c.drawRect(
          Rect.fromLTWH(0, 0, s.width, hy),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: sky,
            ).createShader(Rect.fromLTWH(0, 0, s.width, hy)),
        );
        // Sol a rayas.
        final sc = Offset(s.width / 2, hy - s.width * 0.08);
        final sr = s.width * 0.26;
        c.save();
        c.clipRect(Rect.fromLTWH(0, 0, s.width, hy));
        final sun = Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFF36B), Color(0xFFFF71CE)],
          ).createShader(Rect.fromCircle(center: sc, radius: sr));
        c.drawCircle(sc, sr, sun);
        final gap = Paint()..color = sky.last;
        for (var i = 0; i < 6; i++) {
          final gy = sc.dy + sr * (0.1 + i * 0.16);
          c.drawRect(Rect.fromLTWH(0, gy, s.width, 2.0 + i * 1.5), gap);
        }
        c.restore();
        // Suelo con rejilla turquesa.
        c.drawRect(
          Rect.fromLTWH(0, hy, s.width, s.height - hy),
          Paint()..color = const Color(0xFF12082A),
        );
        final g = Paint()
          ..color = const Color(0xFF01CDFE).withValues(alpha: 0.6)
          ..strokeWidth = 1.2;
        for (var i = -10; i <= 10; i++) {
          c.drawLine(
            Offset(s.width / 2 + i * 14, hy),
            Offset(s.width / 2 + i * 90, s.height),
            g,
          );
        }
        final off = (t * 0.4) % 1;
        for (var i = 0; i < 10; i++) {
          final k = (i + off) / 10;
          final y = hy + (s.height - hy) * k * k;
          c.drawLine(Offset(0, y), Offset(s.width, y), g);
        }
        // Figuras que flotan.
        for (var i = 0; i < 3; i++) {
          final fc = Offset(
            s.width * (0.18 + i * 0.32),
            s.height * (0.2 + 0.08 * math.sin(t * 0.7 + i * 2)),
          );
          final ang = t * (0.4 + i * 0.15);
          final tri = Path();
          for (var v = 0; v < 3; v++) {
            final aa = ang + v * 2 * math.pi / 3;
            final pt = fc + Offset(math.cos(aa), math.sin(aa)) * 16;
            v == 0 ? tri.moveTo(pt.dx, pt.dy) : tri.lineTo(pt.dx, pt.dy);
          }
          tri.close();
          c.drawPath(
            tri,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = [
                const Color(0xFF05FFA1),
                Colors.white,
                a,
              ][i].withValues(alpha: 0.8),
          );
        }
      case 'pixel':
        c.drawRect(r, Paint()..color = const Color(0xFF0E0B1E));
        const px = 8.0;
        final rnd = math.Random(9);
        for (var i = 0; i < 70; i++) {
          final x = (rnd.nextDouble() * s.width / px).floor() * px;
          final y =
              ((rnd.nextDouble() * s.height + t * 20 * (1 + i % 3)) %
                      s.height /
                      px)
                  .floor() *
              px;
          c.drawRect(
            Rect.fromLTWH(x, y, px / 2, px / 2),
            Paint()..color = Colors.white.withValues(alpha: 0.5),
          );
        }
        // Montañas en bloques.
        final m = Paint()..color = a.withValues(alpha: 0.35);
        for (var x = 0.0; x < s.width; x += px) {
          final h =
              ((math.sin(x / 70) + 1.4) * 40 + (math.sin(x / 23) + 1) * 12) ~/
              px *
              px;
          c.drawRect(Rect.fromLTWH(x, s.height - h - 60, px, h + 60), m);
        }
        // Líneas de TV vieja.
        final sl = Paint()..color = Colors.black.withValues(alpha: 0.18);
        for (var y = 0.0; y < s.height; y += 4) {
          c.drawRect(Rect.fromLTWH(0, y, s.width, 1.5), sl);
        }
    }
  }

  static void _glow(
    Canvas c,
    Offset at,
    double radius,
    Color color,
    double a,
  ) => c.drawCircle(
    at,
    radius,
    Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: a),
          color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: at, radius: radius)),
  );

  static void _stars(Canvas c, Size s, int n, double t, Color color) {
    final rnd = math.Random(1);
    for (var i = 0; i < n; i++) {
      final x = (rnd.nextDouble() * s.width + t * 2 * (i % 3)) % s.width;
      final y = rnd.nextDouble() * s.height;
      final tw = (math.sin(t * (1 + i % 5) + i) + 1) / 2;
      c.drawCircle(
        Offset(x, y),
        0.6 + rnd.nextDouble() * 1.4,
        Paint()..color = color.withValues(alpha: 0.25 + 0.75 * tw),
      );
    }
  }

  static void _corners(Canvas c, Size s, Color a) {
    final p = Paint()
      ..color = a.withValues(alpha: 0.7)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const m = 14.0, l = 26.0;
    for (final (x, y, dx, dy) in [
      (m, m, 1.0, 1.0),
      (s.width - m, m, -1.0, 1.0),
      (m, s.height - m, 1.0, -1.0),
      (s.width - m, s.height - m, -1.0, -1.0),
    ]) {
      c.drawPath(
        Path()
          ..moveTo(x, y + dy * l)
          ..lineTo(x, y)
          ..lineTo(x + dx * l, y),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_BgPainter old) => old.t != t || old.o != o;
}

/// Portada según el estilo (vinilo, casete, planeta, holograma…).
class SkinCover extends StatelessWidget {
  const SkinCover(this.opts, this.track, this.size, {super.key});
  final SkinOpts opts;
  final Track track;
  final double size;

  @override
  Widget build(BuildContext context) {
    final playing = context.select<PlayerController, bool>((p) => p.playing);
    final o = opts;
    final img = CachedNetImage.of(track.thumbHigh);
    Widget image({FilterQuality q = FilterQuality.medium, int? pixel}) => Image(
      image: pixel == null ? img : ResizeImage(img, width: pixel),
      fit: BoxFit.cover,
      filterQuality: q,
      width: size,
      height: size,
      errorBuilder: (_, _, _) => Image(
        image: CachedNetImage.of(track.thumb),
        fit: BoxFit.cover,
        filterQuality: q,
        width: size,
        height: size,
        // Sin portada: color con una nota (como en el resto de la app).
        errorBuilder: (_, _, _) => Container(
          width: size,
          height: size,
          color: o.color.withValues(alpha: 0.35),
          alignment: Alignment.center,
          child: Icon(
            Icons.music_note,
            size: size * 0.3,
            color: Colors.white70,
          ),
        ),
      ),
    );
    return SkinClock(
      speed: _speed(o),
      builder: (context, t) {
        switch (o.skin.id) {
          case 'tocadiscos':
            return _Turntable(o, image(), size, playing, t);
          case 'retro80' when o.variant == 0:
            return _Cassette(o, image(), size, playing, t);
          case 'galaxia':
            return SizedBox.square(
              dimension: size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: Size.square(size),
                    painter: _OrbitPainter(o.color, t, playing),
                  ),
                  Transform.rotate(
                    angle: playing ? t * 0.15 : 0,
                    child: Container(
                      width: size * 0.66,
                      height: size * 0.66,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: o.color.withValues(alpha: 0.55),
                            blurRadius: 40,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: ClipOval(child: image()),
                    ),
                  ),
                ],
              ),
            );
          case 'futurista':
            return SizedBox.square(
              dimension: size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: Size.square(size),
                    painter: _HudPainter(o.color, t, playing),
                  ),
                  ClipPath(
                    clipper: _Chamfer(size * 0.06),
                    child: SizedBox.square(
                      dimension: size * 0.74,
                      child: image(),
                    ),
                  ),
                ],
              ),
            );
          case 'anime':
            return SizedBox.square(
              dimension: size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: size * 0.86,
                    height: size * 0.86,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(32),
                      boxShadow: [
                        BoxShadow(
                          color: o.color.withValues(alpha: 0.5),
                          blurRadius: 30,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: image(),
                    ),
                  ),
                  CustomPaint(
                    size: Size.square(size),
                    painter: _SparklePainter(o.color, t),
                  ),
                ],
              ),
            );
          case 'rock':
            return Transform.rotate(
              angle: -0.05 + (playing ? 0.01 * math.sin(t * 8) : 0),
              child: Container(
                width: size * 0.84,
                height: size * 0.84,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2EFE6),
                  boxShadow: [
                    BoxShadow(
                      color: o.color.withValues(alpha: 0.6),
                      blurRadius: 36,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: ColorFiltered(
                  colorFilter: const ColorFilter.matrix([
                    1.25, 0, 0, 0, -20, //
                    0, 1.1, 0, 0, -20,
                    0, 0, 1.1, 0, -20,
                    0, 0, 0, 1, 0,
                  ]),
                  child: image(),
                ),
              ),
            );
          case 'oceano':
            return SizedBox(
              width: size * 0.84,
              height: size * 0.84,
              child: Transform.translate(
                offset: Offset(0, playing ? 6 * math.sin(t * 1.3) : 0),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: o.color.withValues(alpha: 0.45),
                        blurRadius: 30,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: image(),
                  ),
                ),
              ),
            );
          case 'minimal':
            return Container(
              width: size * 0.84,
              height: size * 0.84,
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: image(),
            );
          case 'pixel':
            return Container(
              width: size * 0.8,
              height: size * 0.8,
              decoration: BoxDecoration(
                border: Border.all(color: o.color, width: 6),
                boxShadow: [
                  BoxShadow(color: o.color, offset: const Offset(8, 8)),
                ],
              ),
              child: o.variant == 0
                  ? image(q: FilterQuality.none, pixel: 40)
                  : image(),
            );
          default:
            return ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox.square(dimension: size * 0.84, child: image()),
            );
        }
      },
    );
  }
}

class _Turntable extends StatelessWidget {
  const _Turntable(this.o, this.cover, this.size, this.playing, this.t);
  final SkinOpts o;
  final Widget cover;
  final double size;
  final bool playing;
  final double t;

  @override
  Widget build(BuildContext context) {
    // 33⅓ rpm ≈ 0.55 vueltas por segundo.
    final rot = playing ? t * 0.55 * 2 * math.pi : 0.0;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Plato.
          Container(
            width: size * 0.96,
            height: size * 0.96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF222222),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.6),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
          ),
          Transform.rotate(
            angle: rot,
            child: SizedBox.square(
              dimension: size * 0.9,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: Size.square(size * 0.9),
                    painter: _VinylPainter(),
                  ),
                  ClipOval(
                    child: SizedBox.square(
                      dimension: size * 0.36,
                      child: cover,
                    ),
                  ),
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: Color(0xFF111111),
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Brazo: se apoya en el disco cuando suena.
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: playing ? 1 : 0),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeInOut,
              builder: (_, v, _) =>
                  CustomPaint(painter: _ArmPainter(v, o.color)),
            ),
          ),
        ],
      ),
    );
  }
}

class _VinylPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero);
    final r = s.width / 2;
    c.drawCircle(ctr, r, Paint()..color = const Color(0xFF0A0A0A));
    final g = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.white.withValues(alpha: 0.06);
    for (var k = r * 0.42; k < r * 0.98; k += 3.2) {
      c.drawCircle(ctr, k, g);
    }
    // Brillo del vinilo.
    c.drawArc(
      Rect.fromCircle(center: ctr, radius: r * 0.9),
      -0.9,
      0.7,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.4
        ..color = Colors.white.withValues(alpha: 0.05),
    );
  }

  @override
  bool shouldRepaint(_VinylPainter old) => false;
}

class _ArmPainter extends CustomPainter {
  _ArmPainter(this.v, this.color);
  final double v;
  final Color color;

  @override
  void paint(Canvas c, Size s) {
    final pivot = Offset(s.width * 0.94, s.height * 0.06);
    // Fuera del disco (a la derecha) → púa en los surcos de afuera.
    final ang = 1.52 + v * 0.28;
    final len = s.width * 0.66;
    final end = pivot + Offset(math.cos(ang), math.sin(ang)) * len;
    c.drawCircle(pivot, 14, Paint()..color = const Color(0xFF9E9E9E));
    c.drawCircle(pivot, 7, Paint()..color = const Color(0xFF424242));
    c.drawLine(
      pivot,
      end,
      Paint()
        ..color = const Color(0xFFCFCFCF)
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    c.save();
    c.translate(end.dx, end.dy);
    c.rotate(ang);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-4, -9, 26, 18),
        const Radius.circular(3),
      ),
      Paint()..color = color,
    );
    c.restore();
  }

  @override
  bool shouldRepaint(_ArmPainter old) => old.v != v || old.color != color;
}

class _Cassette extends StatelessWidget {
  const _Cassette(this.o, this.cover, this.size, this.playing, this.t);
  final SkinOpts o;
  final Widget cover;
  final double size;
  final bool playing;
  final double t;

  @override
  Widget build(BuildContext context) {
    final w = size * 0.96, h = w * 0.64;
    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1C1C24),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: o.color, width: 2),
              boxShadow: [
                BoxShadow(
                  color: o.color.withValues(alpha: 0.5),
                  blurRadius: 30,
                ),
              ],
            ),
          ),
          // Etiqueta con la portada.
          Positioned(
            left: w * 0.06,
            right: w * 0.06,
            top: h * 0.07,
            height: h * 0.5,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: cover,
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: _ReelsPainter(playing ? t * 3 : 0, o.color),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReelsPainter extends CustomPainter {
  _ReelsPainter(this.a, this.color);
  final double a;
  final Color color;

  @override
  void paint(Canvas c, Size s) {
    final win = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        s.width * 0.22,
        s.height * 0.6,
        s.width * 0.56,
        s.height * 0.28,
      ),
      Radius.circular(s.height * 0.14),
    );
    c.drawRRect(win, Paint()..color = const Color(0xFF0B0B10));
    for (final x in [0.33, 0.67]) {
      final ctr = Offset(s.width * x, s.height * 0.74);
      final r = s.height * 0.1;
      c.drawCircle(ctr, r, Paint()..color = const Color(0xFFEDEDED));
      final teeth = Paint()..color = const Color(0xFF333333);
      for (var i = 0; i < 6; i++) {
        final ang = a + i * math.pi / 3;
        c.drawCircle(
          ctr + Offset(math.cos(ang), math.sin(ang)) * r * 0.55,
          r * 0.16,
          teeth,
        );
      }
    }
    c.drawLine(
      Offset(s.width * 0.33, s.height * 0.64),
      Offset(s.width * 0.67, s.height * 0.64),
      Paint()
        ..color = const Color(0xFF6D4C41)
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_ReelsPainter old) => old.a != a || old.color != color;
}

class _OrbitPainter extends CustomPainter {
  _OrbitPainter(this.color, this.t, this.playing);
  final Color color;
  final double t;
  final bool playing;

  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero);
    final rect = Rect.fromCenter(
      center: ctr,
      width: s.width * 0.98,
      height: s.height * 0.34,
    );
    c.save();
    c.translate(ctr.dx, ctr.dy);
    c.rotate(-0.35);
    c.translate(-ctr.dx, -ctr.dy);
    c.drawOval(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color.withValues(alpha: 0.6),
    );
    final ang = playing ? t * 0.8 : 0.6;
    final moon = Offset(
      ctr.dx + rect.width / 2 * math.cos(ang),
      ctr.dy + rect.height / 2 * math.sin(ang),
    );
    c.drawCircle(moon, 7, Paint()..color = color);
    c.restore();
  }

  @override
  bool shouldRepaint(_OrbitPainter old) => old.t != t || old.color != color;
}

class _HudPainter extends CustomPainter {
  _HudPainter(this.color, this.t, this.playing);
  final Color color;
  final double t;
  final bool playing;

  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero);
    final r = s.width / 2;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..color = color.withValues(alpha: 0.8)
      ..strokeWidth = 2;
    final sp = playing ? 1.0 : 0.15;
    for (final (k, len, dir) in [
      (0.96, 1.2, 1.0),
      (0.9, 0.7, -1.4),
      (0.84, 2.2, 0.6),
    ]) {
      for (var i = 0; i < 3; i++) {
        c.drawArc(
          Rect.fromCircle(center: ctr, radius: r * k),
          t * dir * sp + i * 2 * math.pi / 3,
          len,
          false,
          p..strokeWidth = k == 0.9 ? 4 : 2,
        );
      }
    }
    // Marcas de reloj.
    for (var i = 0; i < 60; i++) {
      final a = i * math.pi / 30;
      final l = i % 5 == 0 ? 8.0 : 3.0;
      c.drawLine(
        ctr + Offset(math.cos(a), math.sin(a)) * (r - 2),
        ctr + Offset(math.cos(a), math.sin(a)) * (r - 2 - l),
        Paint()
          ..color = color.withValues(alpha: 0.35)
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_HudPainter old) => old.t != t || old.color != color;
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.color, this.t);
  final Color color;
  final double t;

  @override
  void paint(Canvas c, Size s) {
    final rnd = math.Random(4);
    for (var i = 0; i < 9; i++) {
      final ang = rnd.nextDouble() * 2 * math.pi;
      final d = s.width * (0.4 + rnd.nextDouble() * 0.1);
      final at = s.center(Offset(math.cos(ang) * d, math.sin(ang) * d));
      final k = (math.sin(t * 2.5 + i * 1.7) + 1) / 2;
      final r = 3 + 7 * k;
      final path = Path()
        ..moveTo(at.dx, at.dy - r)
        ..quadraticBezierTo(at.dx, at.dy, at.dx + r, at.dy)
        ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy + r)
        ..quadraticBezierTo(at.dx, at.dy, at.dx - r, at.dy)
        ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy - r);
      c.drawPath(
        path,
        Paint()
          ..color = Color.lerp(
            Colors.white,
            color,
            0.4,
          )!.withValues(alpha: 0.4 + 0.6 * k),
      );
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.t != t;
}

class _Chamfer extends CustomClipper<Path> {
  _Chamfer(this.k);
  final double k;

  @override
  Path getClip(Size s) => Path()
    ..moveTo(k, 0)
    ..lineTo(s.width - k, 0)
    ..lineTo(s.width, k)
    ..lineTo(s.width, s.height - k)
    ..lineTo(s.width - k, s.height)
    ..lineTo(k, s.height)
    ..lineTo(0, s.height - k)
    ..lineTo(0, k)
    ..close();

  @override
  bool shouldReclip(_Chamfer old) => old.k != k;
}

/// Barras que bailan con la música (simuladas: el audio no se analiza).
class SkinBars extends StatelessWidget {
  const SkinBars(this.opts, {super.key, this.height = 36});
  final SkinOpts opts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final playing = context.select<PlayerController, bool>((p) => p.playing);
    return SkinClock(
      speed: _speed(opts) == 0 ? 0 : 1,
      builder: (context, t) => CustomPaint(
        size: Size(double.infinity, height),
        painter: _BarsPainter(opts, playing ? t : 0, playing),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.o, this.t, this.playing);
  final SkinOpts o;
  final double t;
  final bool playing;

  @override
  void paint(Canvas c, Size s) {
    const n = 28;
    final w = s.width / n;
    final blocks = o.skin.id == 'pixel' || o.skin.id == 'retro80';
    for (var i = 0; i < n; i++) {
      final v = playing
          ? (0.25 +
                    0.75 *
                        ((math.sin(t * (3 + i % 5) + i * 1.3) +
                                math.sin(t * 1.7 + i * 0.4) +
                                2) /
                            4))
                .clamp(0.08, 1.0)
          : 0.08;
      final h = s.height * v;
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [o.color, o.color.withValues(alpha: 0.35)],
        ).createShader(Rect.fromLTWH(0, 0, s.width, s.height));
      if (blocks) {
        for (var y = 0.0; y < h; y += 6) {
          c.drawRect(
            Rect.fromLTWH(i * w + 1, s.height - y - 5, w - 2, 4),
            paint,
          );
        }
      } else {
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(i * w + w * 0.2, s.height - h, w * 0.6, h),
            Radius.circular(w * 0.3),
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.t != t || old.playing != playing;
}

/// Galería para elegir el estilo del reproductor y personalizarlo.
Future<void> showSkinSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (ctx) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.8,
    maxChildSize: 0.95,
    builder: (ctx, scroll) => Consumer<Settings>(
      builder: (ctx, s, _) {
        final o = SkinOpts.of(s);
        final skin = o.skin;
        return ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(
              'Estilo de la app y del reproductor',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.format_paint_outlined),
              title: const Text('Usar el estilo en toda la app'),
              subtitle: const Text('No solo en la pantalla de reproducción'),
              value: s.appSkin,
              onChanged: s.setAppSkin,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.blur_on),
              title: const Text('Modo inmersivo'),
              subtitle: const Text(
                'Fondo en movimiento con los colores de la portada',
              ),
              value: s.immersive,
              onChanged: s.setImmersive,
            ),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.78,
              children: [
                for (final k in PlayerSkin.all)
                  SkinTile(
                    k,
                    SkinOpts(k, s.skinOpts[k.id]),
                    selected: k.id == skin.id,
                    onTap: () => s.setPlayerSkin(k.id),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(skin.name, style: Theme.of(ctx).textTheme.titleMedium),
            Text(skin.description),
            if (skin.id != 'original') ...[
              const SizedBox(height: 12),
              const Text('Color'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 10,
                children: [
                  for (final c in skin.colors)
                    GestureDetector(
                      onTap: () => s.setSkinOpt(skin.id, 'color', c.toARGB32()),
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: c,
                        child: o.color == c
                            ? Icon(
                                Icons.check,
                                color: c.computeLuminance() > 0.5
                                    ? Colors.black
                                    : Colors.white,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
              if (skin.variants.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(skin.variantLabel),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var i = 0; i < skin.variants.length; i++)
                      ChoiceChip(
                        label: Text(skin.variants[i]),
                        selected: o.variant == i,
                        onSelected: (_) => s.setSkinOpt(skin.id, 'variant', i),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              const Text('Movimiento'),
              const SizedBox(height: 6),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Quieto')),
                  ButtonSegment(value: 1, label: Text('Suave')),
                  ButtonSegment(value: 2, label: Text('Mucho')),
                ],
                selected: {o.motion},
                onSelectionChanged: (v) =>
                    s.setSkinOpt(skin.id, 'motion', v.first),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Barras que bailan con la música'),
                value: o.viz,
                onChanged: (v) => s.setSkinOpt(skin.id, 'viz', v),
              ),
            ],
          ],
        );
      },
    ),
  ),
);

class SkinTile extends StatelessWidget {
  const SkinTile(
    this.skin,
    this.opts, {
    required this.selected,
    required this.onTap,
    super.key,
  });
  final PlayerSkin skin;
  final SkinOpts opts;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Column(
        children: [
          Expanded(
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                  width: selected ? 3 : 1,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (skin.id == 'original')
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [scheme.primary, Colors.black],
                        ),
                      ),
                    )
                  else
                    CustomPaint(
                      painter: _BgPainter(
                        SkinOpts(skin, {
                          ...?context.read<Settings>().skinOpts[skin.id],
                        }),
                        12,
                      ),
                    ),
                  Center(
                    child: Icon(
                      skin.icon,
                      size: 30,
                      color: skin.light ? Colors.black87 : Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            skin.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: selected ? FontWeight.bold : null),
          ),
        ],
      ),
    );
  }
}
