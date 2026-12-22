part of '../player_skins.dart';

// Portadas por estilo: vinilo, casete, planeta, holograma…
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
      fps: _fps(o),
      builder: (context, t) {
        switch (o.core) {
          case SkinCore.vinilo:
            return _Turntable(o, image(), size, playing, t);
          case SkinCore.casete:
            return _Cassette(o, image(), size, playing, t);
          case SkinCore.planeta:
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
          case SkinCore.holograma:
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
          case SkinCore.sakura:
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
          case SkinCore.poster:
            // Grunge: la misma lámina, pero fotocopiada en blanco y negro.
            final xerox = o.skin.id == 'grunge';
            return Transform.rotate(
              angle:
                  -0.05 +
                  (playing && o.motion != 0 && !xerox
                      ? 0.01 * math.sin(t * 8)
                      : 0),
              child: Container(
                width: size * 0.84,
                height: size * 0.84,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2EFE6),
                  boxShadow: [
                    BoxShadow(
                      color: o.color.withValues(alpha: xerox ? 0.3 : 0.6),
                      blurRadius: xerox ? 12 : 36,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: ColorFiltered(
                  colorFilter: xerox
                      ? const ColorFilter.matrix([
                          0.55, 1.05, 0.2, 0, -95, //
                          0.55, 1.05, 0.2, 0, -95,
                          0.55, 1.05, 0.2, 0, -100,
                          0, 0, 0, 1, 0,
                        ])
                      : const ColorFilter.matrix([
                          1.25, 0, 0, 0, -20, //
                          0, 1.1, 0, 0, -20,
                          0, 0, 1.1, 0, -20,
                          0, 0, 0, 1, 0,
                        ]),
                  child: image(),
                ),
              ),
            );
          case SkinCore.boya:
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
          case SkinCore.limpia:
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
          case SkinCore.pixel:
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
          case SkinCore.portada:
            return ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox.square(dimension: size * 0.84, child: image()),
            );
          default:
            return _CoreCover(o, image(), size, playing, t);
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
