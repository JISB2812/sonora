part of '../player_skins.dart';

// Reloj de animación y fondos animados de cada estilo.
/// Reloj de animación compartido por fondo, portada y barras.
class SkinClock extends StatefulWidget {
  const SkinClock({
    super.key,
    required this.builder,
    this.speed = 1,
    this.fps = 0,
  });
  final Widget Function(BuildContext context, double t) builder;
  final double speed;

  /// Cuadros por segundo; 0 = todos los que dé la pantalla.
  final int fps;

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
      builder: (context, _) {
        var sec = _c.value * 3600;
        if (widget.fps > 0) sec = (sec * widget.fps).floor() / widget.fps;
        return widget.builder(context, sec * widget.speed);
      },
    );
  }
}

double _speed(SkinOpts o) => switch (o.motion) {
  0 => 0,
  2 => 1.8,
  _ => 1,
};

/// Cuadros por segundo: 12 en «Cuadro a cuadro» y 30 para fondos en la TV,
/// que suele tener poca potencia.
int _fps(SkinOpts o, {bool background = false}) => o.motion == 3
    ? 12
    : background && DeviceInfo.form == DeviceForm.tv
    ? 30
    : 0;

/// Fondo animado del estilo.
class SkinBackground extends StatelessWidget {
  const SkinBackground(this.opts, {super.key});
  final SkinOpts opts;

  @override
  Widget build(BuildContext context) {
    final scene = _scenes.contains(opts.skin.id);
    final moving = SkinClock(
      speed: _speed(opts),
      fps: _fps(opts, background: true),
      builder: (context, t) => CustomPaint(
        painter: scene ? _SceneMotion(opts, t) : _BgPainter(opts, t),
        child: const SizedBox.expand(),
      ),
    );
    if (!scene) return moving;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: _SceneStill(opts),
            child: const SizedBox.expand(),
          ),
        ),
        moving,
      ],
    );
  }
}

class _BgPainter extends CustomPainter {
  _BgPainter(this.o, this.t);
  final SkinOpts o;
  final double t;

  @override
  void paint(Canvas c, Size s) {
    final r = Offset.zero & s;
    final a = o.color;
    if (_scenes.contains(o.skin.id)) {
      _paintStill(c, s, o);
      _paintMotion(c, s, o, t);
      return;
    }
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
        final sr = math.min(s.width * 0.32, s.height * 0.3);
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
        _scanlines(c, s, o.amount);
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
        for (var i = 0; i < 24 * o.amount; i++) {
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
          for (var i = 0; i < 70 * o.amount; i++) {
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
                  cols[k].withValues(alpha: (0.42 * o.amount).clamp(0, 0.85)),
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
        // Más fluida = más rápida; cerca de 0 queda espesa.
        final f = t * o.amount;
        for (var i = 0; i < 7; i++) {
          final col = blobs[i % blobs.length];
          final bx =
              s.width * (0.15 + 0.7 * ((i * 0.37) % 1)) +
              20 * math.sin(f * 0.4 + i);
          final by =
              s.height *
              (0.5 + 0.42 * math.sin(f * (0.18 + i * 0.03) + i * 1.7));
          final rad = s.width * (0.12 + 0.05 * math.sin(f * 0.5 + i));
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
        final speed = (o.variant == 1 ? 2.0 : 1.0) * o.amount;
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
        final sr = math.min(s.width * 0.26, s.height * 0.26);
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
        _scanlines(c, s, o.amount);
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
