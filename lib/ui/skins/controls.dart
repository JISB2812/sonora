part of '../player_skins.dart';

// Controles con la forma de cada estilo: barra de progreso, botón de
// reproducir, corazón de favoritos y visualizador.

// ── Barra de progreso ──

/// Dibujo de la barra de progreso. Va debajo de un Slider transparente, que
/// sigue atendiendo toques, teclado, control remoto y lector de pantalla.
class SkinSeekTrack extends StatelessWidget {
  const SkinSeekTrack({
    super.key,
    required this.look,
    required this.value,
    required this.seconds,
    this.seed = 0,
    this.loaded = 0,
  });
  final SkinLook look;

  /// Avance de 0 a 1.
  final double value;

  /// Parte ya cargada, de 0 a 1.
  final double loaded;

  /// Segundo actual: hace girar monedas y engranajes sin otro reloj.
  final double seconds;

  /// Identifica a la canción: cada una tiene su propia onda (decorativa).
  final int seed;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _SeekPainter(
      look.opts,
      Theme.of(context).colorScheme,
      value.clamp(0, 1),
      context.reduceMotionOrStill(look.opts) ? 0 : seconds,
      seed,
      loaded.clamp(0, 1),
    ),
    child: const SizedBox.expand(),
  );
}

extension on BuildContext {
  bool reduceMotionOrStill(SkinOpts o) =>
      o.motion == 0 || (MediaQuery.maybeDisableAnimationsOf(this) ?? false);
}

class _SeekPainter extends CustomPainter {
  _SeekPainter(this.o, this.cs, this.v, this.t, this.seed, this.loaded);
  final double loaded;
  final SkinOpts o;
  final ColorScheme cs;
  final double v, t;
  final int seed;

  /// Margen que deja el Slider a cada lado del riel.
  static const pad = 24.0;

  @override
  void paint(Canvas c, Size s) {
    final a = cs.primary;
    final b = o.skin.fx.second ?? a;
    final rest = cs.onSurface.withValues(alpha: 0.26);
    final ink = o.light ? cs.onSurface : (o.skin.fx.ink ?? cs.onSurface);
    const x0 = pad;
    final x1 = s.width - pad, w = x1 - x0;
    if (w <= 0) return;
    final y = s.height / 2, x = x0 + w * v;
    final at = Offset(x, y);

    void rail(double h, Color color, [double from = x0, double? to]) =>
        c.drawRRect(
          RRect.fromLTRBR(
            from,
            y - h / 2,
            math.max(from, to ?? x1),
            y + h / 2,
            Radius.circular(h / 2),
          ),
          _fill(color),
        );

    Path curve(double from, double to, double Function(double) f) {
      final p = Path()..moveTo(from, y + f(from));
      for (var i = from; i < to; i += 3) {
        p.lineTo(i, y + f(i));
      }
      return p..lineTo(to, y + f(to));
    }

    // Zona ya cargada: una banda gris detrás del riel del estilo.
    if (loaded > v) {
      rail(6, cs.onSurface.withValues(alpha: 0.2), x, x0 + w * loaded);
    }

    switch (o.skin.fx.seek) {
      case SeekStyle.linea:
        rail(4, rest);
        rail(4, a, x0, x);
        c.drawCircle(at, 7, _fill(a));
      case SeekStyle.hilo:
        rail(1.2, rest);
        rail(1.6, a, x0, x);
        c.drawCircle(at, 4.5, _fill(a));
      case SeekStyle.surco:
        // Tres surcos y una perilla de bronce.
        for (final d in [-4.0, 0.0, 4.0]) {
          c.drawLine(Offset(x0, y + d), Offset(x1, y + d), _line(rest, 1));
          c.drawLine(Offset(x0, y + d), Offset(x, y + d), _line(a, 1.6));
        }
        final knob = Rect.fromCircle(center: at, radius: 10);
        c.drawCircle(
          at,
          10,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment(-0.4, -0.5),
              colors: [Color(0xFFFBE8B5), Color(0xFFC5A059), Color(0xFF7D5B22)],
            ).createShader(knob),
        );
        c.drawLine(
          at,
          _polar(at, 8, v * 5 - 2.2),
          _line(const Color(0xFF3B2814), 2),
        );
      case SeekStyle.neon:
        c.drawLine(Offset(x0, y), Offset(x1, y), _line(b, 1.4, 0.45));
        for (final (sw, al) in [(11.0, 0.18), (6.0, 0.4), (2.4, 1.0)]) {
          c.drawLine(Offset(x0, y), at, _line(a, sw, al));
        }
        c.drawCircle(at, 9, _line(b, 2.4));
        c.drawCircle(at, 4, _fill(Colors.white));
      case SeekStyle.recorte:
        // Tira cortada con trincheta: los bordes no son parejos.
        final rnd = math.Random(seed);
        final up = <Offset>[], down = <Offset>[];
        for (var i = 0; i <= 40; i++) {
          final px = x0 + w * i / 40;
          up.add(Offset(px, y - 3 - rnd.nextDouble() * 8));
          down.add(Offset(px, y + 3 + rnd.nextDouble() * 8));
        }
        final strip = Path()..addPolygon([...up, ...down.reversed], true);
        c.drawPath(strip, _line(ink, 1.2, 0.6));
        c
          ..save()
          ..clipRect(Rect.fromLTRB(x0, 0, x, s.height))
          ..drawPath(strip, _fill(a))
          ..restore();
        c.drawRect(
          Rect.fromCenter(center: at, width: 3.5, height: 30),
          _fill(b),
        );
      case SeekStyle.cromo:
        final r = RRect.fromLTRBR(
          x0,
          y - 8,
          x1,
          y + 8,
          const Radius.circular(8),
        );
        c.drawRRect(
          r,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFB6C6D6), Color(0xFFF6FAFF)],
            ).createShader(r.outerRect),
        );
        c.drawRRect(r, _line(const Color(0xFF8FA9C2), 1));
        final on = RRect.fromLTRBR(
          x0 + 1,
          y - 7,
          math.max(x, x0 + 14),
          y + 7,
          const Radius.circular(7),
        );
        c.drawRRect(
          on,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(b, Colors.white, 0.45)!, a],
            ).createShader(on.outerRect),
        );
        c.drawLine(
          Offset(x0 + 6, y - 4),
          Offset(math.max(x - 6, x0 + 7), y - 4),
          _line(Colors.white, 2, 0.75),
        );
        _bubble(c, at, 11, a);
      case SeekStyle.sol:
        rail(4, rest);
        final on = Rect.fromLTRB(x0, y - 3, math.max(x, x0 + 1), y + 3);
        c.drawRRect(
          RRect.fromRectAndRadius(on, const Radius.circular(3)),
          Paint()..shader = LinearGradient(colors: [b, a]).createShader(on),
        );
        for (var i = 0; i < 8; i++) {
          final ang = i * math.pi / 4 + t * 0.3;
          c.drawLine(_polar(at, 9, ang), _polar(at, 14, ang), _line(a, 2.4));
        }
        c.drawCircle(at, 7.5, _fill(a));
      case SeekStyle.pentagrama:
        // La canción escrita como melodía sobre cinco líneas.
        for (var i = -2; i <= 2; i++) {
          c.drawLine(
            Offset(x0, y + i * 6),
            Offset(x1, y + i * 6),
            _line(ink, 0.8, 0.7),
          );
        }
        final rnd = math.Random(seed);
        final n = (w / 15).floor();
        for (var i = 0; i < n; i++) {
          final nx = x0 + 10 + (w - 16) * i / n;
          final ny = y + (rnd.nextInt(9) - 4) * 3.0;
          final p = _fill(nx <= x ? a : cs.onSurface, nx <= x ? 1 : 0.42);
          c
            ..save()
            ..translate(nx, ny)
            ..rotate(-0.35)
            ..drawOval(const Rect.fromLTWH(-3.8, -2.7, 7.6, 5.4), p)
            ..restore();
          final up = ny > y;
          c.drawLine(
            Offset(nx + (up ? 3.4 : -3.4), ny),
            Offset(nx + (up ? 3.4 : -3.4), ny + (up ? -14 : 14)),
            Paint()
              ..color = p.color
              ..strokeWidth = 1.2,
          );
        }
        c.drawLine(Offset(x, y - 19), Offset(x, y + 19), _line(b, 2.4));
      case SeekStyle.onda:
        _wave(c, x0, w, y, 17, x, a, rest);
        c.drawRect(
          Rect.fromCenter(center: at, width: 2.5, height: 38),
          _fill(cs.onSurface),
        );
      case SeekStyle.escala:
        // Regla graduada como un instrumento de nave.
        final n = (w / 7).floor();
        for (var i = 0; i <= n; i++) {
          final px = x0 + w * i / n;
          final big = i % 5 == 0;
          c.drawLine(
            Offset(px, y - (big ? 8 : 4)),
            Offset(px, y + (big ? 8 : 4)),
            _line(
              px <= x ? a : cs.onSurface,
              px <= x ? 2 : 1,
              px <= x ? 1 : 0.35,
            ),
          );
        }
        c.drawPath(_diamond(at, 13), _fill(cs.surface));
        c.drawPath(_diamond(at, 13), _line(b, 2.4));
        c.drawCircle(at, 2.6, _fill(b));
      case SeekStyle.brasa:
        rail(3, rest);
        final on = Rect.fromLTRB(x0, y - 3, math.max(x, x0 + 1), y + 3);
        c.drawRRect(
          RRect.fromRectAndRadius(on, const Radius.circular(3)),
          Paint()
            ..shader = LinearGradient(colors: [a.withValues(alpha: 0.35), a, b])
                .createShader(on),
        );
        final rnd = math.Random((t * 4).floor());
        for (var i = 0; i < 9; i++) {
          c.drawCircle(
            at + Offset(-rnd.nextDouble() * 26, (rnd.nextDouble() - 0.6) * 24),
            0.8 + rnd.nextDouble() * 1.6,
            _fill(b, 0.9 - i * 0.06),
          );
        }
        _BgPainter._glow(c, at, 18, b, 0.9);
        c.drawCircle(at, 5, _fill(const Color(0xFFFFF3D0)));
      case SeekStyle.moneda:
        const px = 6.0;
        for (var i = x0; i < x1 - 2; i += px + 2) {
          c.drawRect(Rect.fromLTWH(i, y - 5, px, 10), _fill(i < x ? a : rest));
        }
        // La moneda gira: se angosta y se ensancha en cuatro cuadros.
        final cw = [18.0, 12.0, 4.0, 12.0][(t * 2).floor() % 4];
        final coin = Rect.fromCenter(center: at, width: cw, height: 20);
        c.drawRect(coin.inflate(2), _fill(const Color(0xFF5A3A00)));
        c.drawRect(coin, _fill(b));
        if (cw > 8) {
          c.drawRect(
            Rect.fromCenter(center: at, width: 3, height: 10),
            _fill(const Color(0xFF8A5A00)),
          );
        }
      case SeekStyle.glitch:
        // Barra con el canal cian corrido y dos cortes, siempre iguales para
        // la misma canción.
        rail(2, rest);
        final rnd = math.Random(seed);
        final cuts = [for (var i = 0; i < 3; i++) 0.08 + rnd.nextDouble() * 0.8]
          ..sort();
        c.drawRect(
          Rect.fromLTRB(x0, y - 5, math.max(x0, x - 5), y - 3),
          _fill(b),
        );
        c.drawRect(Rect.fromLTRB(x0, y - 2, x, y + 3), _fill(a));
        for (final k in cuts) {
          final at = x0 + w * k;
          if (at > x - 14) break;
          c.drawRect(
            Rect.fromLTRB(at, y - 6, at + 3, y + 4),
            _fill(cs.surface),
          );
          c.drawRect(Rect.fromLTRB(at + 3, y + 4, at + 14, y + 6), _fill(b));
        }
        c.drawPath(
          Path()..addPolygon([
            Offset(x - 3, y - 13),
            Offset(x + 9, y - 13),
            Offset(x + 3, y + 13),
            Offset(x - 9, y + 13),
          ], true),
          _fill(a),
        );
      case SeekStyle.gota:
        double f(double q) => 4 * math.sin(q / 13 - t * 1.4);
        c.drawPath(curve(x0, x1, f), _line(cs.onSurface, 2, 0.28));
        c.drawPath(curve(x0, math.max(x, x0 + .1), f), _line(a, 8, 0.25));
        c.drawPath(curve(x0, math.max(x, x0 + .1), f), _line(a, 3.4));
        final d = Offset(x, y + f(x));
        c.drawPath(
          Path()
            ..moveTo(d.dx, d.dy - 15)
            ..cubicTo(
              d.dx + 3,
              d.dy - 7,
              d.dx + 9,
              d.dy - 3,
              d.dx + 9,
              d.dy + 3,
            )
            ..arcToPoint(
              Offset(d.dx - 9, d.dy + 3),
              radius: const Radius.circular(9),
            )
            ..cubicTo(d.dx - 9, d.dy - 3, d.dx - 3, d.dy - 7, d.dx, d.dy - 15),
          _fill(a),
        );
        c.drawCircle(d + const Offset(-3, 2), 2.2, _fill(Colors.white, 0.85));
      case SeekStyle.fluido:
        rail(12, rest);
        double f(double q) => 1.6 * math.sin(q / 11 + t * 1.2);
        final p = curve(x0, math.max(x, x0 + 1), (q) => -6 + f(q));
        for (var q = math.max(x, x0 + 1); q > x0; q -= 3) {
          p.lineTo(q, y + 6 + f(q + 20));
        }
        final box = Rect.fromLTRB(x0, y - 8, x1, y + 8);
        c.drawPath(
          p..close(),
          Paint()..shader = LinearGradient(colors: [a, b]).createShader(box),
        );
        c.drawCircle(at, 11 + math.sin(t * 1.6), _fill(b));
        c.drawCircle(at + const Offset(-3, -3), 3, _fill(Colors.white, 0.6));
      case SeekStyle.triangulo:
        rail(3, rest);
        final on = Rect.fromLTRB(x0, y - 2, math.max(x, x0 + 1), y + 2);
        c.drawRect(
          on,
          Paint()..shader = LinearGradient(colors: [b, a]).createShader(on),
        );
        final tri = Path()
          ..addPolygon([
            Offset(x, y - 13),
            Offset(x + 12, y + 8),
            Offset(x - 12, y + 8),
          ], true);
        c.drawPath(tri, _fill(cs.surface));
        c.drawPath(tri.shift(const Offset(2, 0)), _line(b, 2, 0.8));
        c.drawPath(tri, _line(a, 2.6));
      case SeekStyle.ascii:
        // [=====>------]
        const fs = 14.0;
        final n = (w / (fs * 0.56)).floor() - 2;
        final k = (n * v).round().clamp(0, n);
        final tp = TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
            style: TextStyle(
              fontFamily: 'ShareTechMono',
              fontSize: fs,
              letterSpacing: 0,
              color: cs.onSurface.withValues(alpha: 0.45),
            ),
            children: [
              TextSpan(
                text: '[${'=' * math.max(0, k - 1)}${k > 0 ? '>' : ''}',
                style: TextStyle(color: a, fontWeight: FontWeight.bold),
              ),
              TextSpan(text: '${'-' * (n - k)}]'),
            ],
          ),
        )..layout();
        c
          ..save()
          ..translate(x0, y - tp.height / 2)
          ..scale(w / tp.width, 1);
        tp.paint(c, Offset.zero);
        c.restore();
        tp.dispose();
      case SeekStyle.mana:
        final box = Rect.fromLTRB(x0, y - 9, x1, y + 9);
        final shape = BeveledRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        );
        final path = shape.getOuterPath(box);
        c.drawPath(path, _fill(cs.surface));
        c
          ..save()
          ..clipPath(path);
        c.drawRect(
          Rect.fromLTRB(x0, y - 9, x, y + 9),
          Paint()..shader = LinearGradient(colors: [b, a]).createShader(box),
        );
        c.drawRect(
          Rect.fromLTRB(x0, y - 9, x, y - 4),
          _fill(Colors.white, 0.25),
        );
        for (var i = 1; i < 10; i++) {
          final px = x0 + w * i / 10;
          c.drawLine(
            Offset(px - 3, y + 9),
            Offset(px + 3, y - 9),
            _line(cs.surface, 2),
          );
        }
        c.restore();
        c.drawPath(path, _line(a, 1.6));
        _BgPainter._glow(c, at, 20, a, 0.6);
        c.drawPath(_diamond(at, 14), _fill(Colors.white));
        c.drawPath(_diamond(at, 14), _line(a, 2));
      case SeekStyle.rama:
        // Una rama que va echando hojas a medida que suena.
        double f(double q) => 3 * math.sin((q - x0) / 26 + seed % 6);
        c.drawPath(curve(x0, x1, f), _line(cs.onSurface, 2, 0.35));
        c.drawPath(
          curve(x0, math.max(x, x0 + .1), f),
          _line(o.light ? const Color(0xFF7A5230) : b, 3.4),
        );
        var i = 0;
        for (var q = x0 + 6; q < x; q += 13, i++) {
          final grow = ((x - q) / 40).clamp(0.25, 1.0);
          _leaf(
            c,
            Offset(q, y + f(q)),
            13 * grow,
            i.isEven ? -0.95 : 0.95,
            _fill(i % 3 == 0 ? b : a),
          );
        }
        for (final an in [-1.9, -1.25]) {
          _leaf(c, Offset(x, y + f(x)), 17, an, _fill(a));
        }
        c.drawCircle(Offset(x, y + f(x)), 5, _fill(const Color(0xFFD9A62E)));
      case SeekStyle.figuras:
        c.drawRect(Rect.fromLTRB(x0, y - 2, x1, y + 2), _fill(cs.onSurface));
        c.drawRect(Rect.fromLTRB(x0, y - 7, x, y + 7), _fill(a));
        for (var i = 0; i <= 4; i++) {
          final px = x0 + w * i / 4;
          c.drawRect(
            Rect.fromCenter(center: Offset(px, y), width: 3, height: 20),
            _fill(cs.onSurface),
          );
        }
        c.drawCircle(at, 12, _fill(b));
        c.drawCircle(at, 12, _line(cs.onSurface, 2.5));
      case SeekStyle.engranaje:
        c.drawRect(Rect.fromLTRB(x0, y + 5, x1, y + 8), _fill(ink, 0.7));
        for (var i = 0; i <= 40; i++) {
          final px = x0 + w * i / 40;
          c.drawLine(
            Offset(px, y + 5),
            Offset(px, y + (i % 5 == 0 ? -4 : 1)),
            _line(px <= x ? a : cs.onSurface, 1.6, px <= x ? 1 : 0.4),
          );
        }
        c.drawRect(Rect.fromLTRB(x0, y + 5, x, y + 8), _fill(b));
        // Avanza rodando sobre la cremallera.
        _gear(c, at - const Offset(0, 3), 14, 10, w * v / 14, _fill(a));
      case SeekStyle.pelicula:
        c.drawRect(
          Rect.fromLTRB(x0, y - 11, x1, y + 11),
          _fill(const Color(0xFF050505)),
        );
        for (var i = x0 + 3; i < x1 - 5; i += 10) {
          final p = _fill(i < x ? a : cs.onSurface, i < x ? 0.9 : 0.35);
          c.drawRect(Rect.fromLTWH(i, y - 9, 5, 3.5), p);
          c.drawRect(Rect.fromLTWH(i, y + 5.5, 5, 3.5), p);
        }
        c.drawRect(Rect.fromLTRB(x0, y - 2.5, x1, y + 2.5), _fill(rest));
        c.drawRect(Rect.fromLTRB(x0, y - 2.5, x, y + 2.5), _fill(a));
        c.drawRect(Rect.fromCenter(center: at, width: 5, height: 30), _fill(a));
      case SeekStyle.deco:
        for (final d in [-4.0, 4.0]) {
          c.drawLine(Offset(x0, y + d), Offset(x1, y + d), _line(ink, 1, 0.7));
        }
        c.drawRect(Rect.fromLTRB(x0, y - 2, x, y + 2), _fill(a));
        for (final px in [x0, x1]) {
          c.drawPath(_diamond(Offset(px, y), 9), _fill(ink));
        }
        for (var i = 1; i < 4; i++) {
          final q = Offset(x0 + w * i / 4, y);
          c.drawPath(_diamond(q, 6), _fill(q.dx <= x ? a : ink));
        }
        c.drawPath(_diamond(at, 16), _fill(cs.surface));
        c.drawPath(_diamond(at, 16), _line(b, 2));
        c.drawPath(_diamond(at, 8), _fill(b));
      case SeekStyle.rayo:
        // Relámpago dentado con contorno de tinta.
        final rnd = math.Random(seed);
        final pts = [
          for (var i = 0; i <= 26; i++)
            Offset(
              x0 + w * i / 26,
              y + (i.isEven ? -1 : 1) * (4 + rnd.nextDouble() * 8),
            ),
        ];
        final bolt = Path()..addPolygon(pts, false);
        c.drawPath(bolt, _line(cs.onSurface, 1.6, 0.4));
        c
          ..save()
          ..clipRect(Rect.fromLTRB(0, 0, x, s.height));
        c.drawPath(bolt, _line(o.light ? cs.onSurface : b, 8.5));
        c.drawPath(bolt, _line(a, 4.5));
        c.restore();
        final star = const StarBorder(
          points: 8,
          innerRadiusRatio: 0.55,
        ).getOuterPath(Rect.fromCircle(center: at, radius: 14));
        c.drawPath(star, _fill(b));
        c.drawPath(star, _line(o.light ? cs.onSurface : Colors.white, 2));
    }
  }

  /// Onda propia de cada canción. Es decorativa: sale de su identificador.
  void _wave(
    Canvas c,
    double x0,
    double w,
    double y,
    double h,
    double x,
    Color on,
    Color off,
  ) {
    final rnd = math.Random(seed);
    final n = (w / 4).floor();
    var k = 0.5;
    for (var i = 0; i < n; i++) {
      k = (k + (rnd.nextDouble() - 0.5) * 0.7).clamp(0.12, 1.0);
      final px = x0 + w * i / n;
      c.drawRect(
        Rect.fromLTRB(px, y - h * k, px + 2.6, y + h * k * 0.8),
        _fill(px <= x ? on : off),
      );
    }
  }

  static void _bubble(Canvas c, Offset at, double r, Color a) {
    final box = Rect.fromCircle(center: at, radius: r);
    c.drawCircle(
      at,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.5),
          colors: [Colors.white, Color.lerp(a, Colors.white, 0.35)!, a],
          stops: const [0, 0.55, 1],
        ).createShader(box),
    );
    c.drawCircle(at, r, _line(Colors.white, 1.6));
  }

  @override
  bool shouldRepaint(_SeekPainter old) =>
      old.v != v ||
      old.t != t ||
      old.seed != seed ||
      old.o != o ||
      old.cs != cs;
}

// ── Botón de reproducir ──

/// Forma del botón según el estilo (hexágono, púa, sol, engranaje…).
OutlinedBorder skinPlayShape(PlayStyle p) => switch (p) {
  PlayStyle.cuadrado => const RoundedRectangleBorder(),
  PlayStyle.hexagono => const StarBorder.polygon(sides: 6, pointRounding: 0.12),
  PlayStyle.pua => const StarBorder.polygon(
    sides: 3,
    pointRounding: 0.55,
    rotation: 180,
  ),
  PlayStyle.madera => const RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(26)),
  ),
  PlayStyle.estallido => const StarBorder(points: 12, innerRadiusRatio: 0.82),
  PlayStyle.rombo => const StarBorder.polygon(sides: 4),
  _ => const CircleBorder(),
};

/// Cuerpo del botón grande dibujado con el material del estilo. El IconButton
/// que va encima solo pone el ícono, el toque y el foco.
class SkinPlayFrame extends StatelessWidget {
  const SkinPlayFrame({super.key, required this.look, required this.child});
  final SkinLook look;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    isComplex: true,
    painter: _PlayPainter(look.opts, Theme.of(context).colorScheme),
    child: child,
  );
}

class _PlayPainter extends CustomPainter {
  _PlayPainter(this.o, this.cs);
  final SkinOpts o;
  final ColorScheme cs;

  /// Estilos planos: sin degradado ni sombra.
  static const _flat = {'minimal', 'zen', 'club', 'matrix', 'bauhaus'};

  @override
  void paint(Canvas c, Size s) {
    final m = s.center(Offset.zero), r = s.shortestSide / 2;
    final a = cs.primary, b = o.second;
    final kind = o.skin.fx.play;
    final whole = Rect.fromCircle(center: m, radius: r);
    final hi = Color.lerp(a, Colors.white, 0.24)!;
    final lo = Color.lerp(a, Colors.black, 0.2)!;
    Path shape(double k) =>
        skinPlayShape(kind)
            .getOuterPath(Rect.fromCircle(center: m, radius: r * k));

    /// Cuerpo con sombra, dos tonos vecinos y filo de luz.
    void body(Path p, {double shadow = 0.36}) {
      _objShadow(c, p, r * 1.2, a: shadow);
      c.drawPath(p, _objTone(whole, hi, lo));
      _objBevel(c, p, 1.6, light: 0.5);
    }

    if (_flat.contains(o.skin.id)) {
      c.drawPath(shape(1), _fill(a));
      if (o.skin.fx.border >= 2) {
        c.drawPath(shape(0.97), _line(o.skin.fx.ink ?? cs.onSurface, 2.5));
      }
      return;
    }
    switch (kind) {
      case PlayStyle.circulo:
        body(shape(1));
      case PlayStyle.cuadrado:
        // Tecla de arcade: luz y sombra en escalones.
        const u = 4.0;
        final q = whole.deflate(2);
        Path step(Rect r) => Path()
          ..addRect(Rect.fromLTRB(r.left + u, r.top, r.right - u, r.bottom))
          ..addRect(Rect.fromLTRB(r.left, r.top + u, r.right, r.bottom - u));
        c.drawPath(step(q.translate(0, 5)), _fill(Colors.black, 0.55));
        c.drawPath(step(q), _fill(Color.lerp(a, Colors.black, 0.45)!));
        c.drawPath(
          step(Rect.fromLTRB(q.left, q.top, q.right, q.bottom - u * 1.5)),
          _fill(a),
        );
        c.drawRect(
          Rect.fromLTRB(
            q.left + u * 2,
            q.top + u,
            q.right - u * 2,
            q.top + u * 2,
          ),
          _fill(Color.lerp(a, Colors.white, 0.55)!),
        );
      case PlayStyle.hexagono:
        c.drawPath(shape(1.1), _line(b, 1.6, 0.9));
        body(shape(0.98));
      case PlayStyle.pua:
        body(shape(1.06), shadow: 0.42);
        // Grabado que sigue el contorno de la púa.
        c.drawPath(shape(0.84), _line(cs.onPrimary, 1.2, 0.28));
      case PlayStyle.sol:
        for (var i = 0; i < 16; i++) {
          final ang = i * math.pi / 8;
          final tip = _polar(m, r * (i.isEven ? 1.2 : 1.1), ang);
          final p = _polar(m, r * 0.9, ang - 0.15);
          final q = _polar(m, r * 0.9, ang + 0.15);
          c.drawPath(
            Path()..addPolygon([p, tip, q], true),
            _fill(i.isEven ? a : b),
          );
        }
        body(shape(0.92), shadow: 0.2);
      case PlayStyle.laurel:
        for (final dir in [-1.0, 1.0]) {
          for (var i = 0; i < 9; i++) {
            final ang = math.pi / 2 - dir * (0.22 + i * 0.27);
            final along = ang - dir * math.pi / 2;
            for (final d in [-0.55, 0.5]) {
              _objLeaf(
                c,
                _polar(m, r * 1.02, ang),
                r * (0.32 - i * 0.012),
                along + dir * d,
                a,
              );
            }
          }
        }
        final p = shape(0.86);
        _objShadow(c, p, r, a: 0.4);
        c.drawPath(p, _objMetal(whole, a, contrast: 0.7));
        c.drawPath(shape(0.76), _line(Colors.black, 1.2, 0.28));
        _objBevel(c, p, 1.6);
      case PlayStyle.vidrio:
        final p = shape(1);
        _objShadow(
          c,
          p,
          r * 1.1,
          a: 0.34,
          tint: Color.lerp(a, Colors.black, 0.5),
        );
        c.drawPath(
          p,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(0, 0.75),
              radius: 1.05,
              colors: [
                Color.lerp(a, Colors.white, 0.42)!,
                a,
                Color.lerp(a, Colors.black, 0.28)!,
              ],
              stops: const [0, 0.55, 1],
            ).createShader(whole),
        );
        final gloss = Path.combine(
          PathOperation.intersect,
          _objCircle(m, r * 0.9),
          Path()..addOval(
            Rect.fromCenter(
              center: m - Offset(0, r * 0.72),
              width: r * 2.1,
              height: r * 1.36,
            ),
          ),
        );
        c.drawPath(
          gloss,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: 0.72),
                Colors.white.withValues(alpha: 0.1),
              ],
            ).createShader(gloss.getBounds()),
        );
        c.drawCircle(m, r * 0.97, _line(Colors.white, 2.2, 0.85));
        c.drawCircle(m, r, _line(Color.lerp(a, Colors.black, 0.3)!, 1, 0.6));
      case PlayStyle.madera:
        final p = shape(0.98);
        body(p);
        // Vetas dentro del contorno.
        c
          ..save()
          ..clipPath(p);
        for (var i = 0; i < 7; i++) {
          final y = whole.top + r * (0.18 + i * 0.29);
          c.drawPath(
            Path()
              ..moveTo(whole.left, y)
              ..cubicTo(
                m.dx - r * 0.3,
                y + r * (i.isEven ? 0.16 : -0.1),
                m.dx + r * 0.3,
                y - r * (i.isEven ? 0.12 : -0.14),
                whole.right,
                y + r * 0.05,
              ),
            _line(Colors.black, i.isEven ? 1.3 : 0.8, 0.13),
          );
        }
        c.restore();
      case PlayStyle.estallido:
        const ink = Color(0xFF141414);
        final p = shape(1.08);
        c.drawPath(p.shift(const Offset(3, 4)), _fill(o.light ? b : ink));
        c.drawPath(p, _fill(a));
        c.drawPath(p, _line(ink, 2.6)..strokeJoin = StrokeJoin.miter);
      case PlayStyle.engranaje:
        final gear = _CorePainter._teeth(m, r * 1.12, r * 0.96, 18);
        _objShadow(c, gear, r, a: 0.5);
        c.drawPath(gear, _objMetal(whole, Color.lerp(a, Colors.black, 0.18)!));
        c.drawCircle(m, r * 0.84, _line(Colors.black, 2, 0.35));
        final cap = _objCircle(m, r * 0.8);
        c.drawPath(cap, _objTone(whole, hi, a));
        _objBevel(c, cap, 1.6);
      case PlayStyle.rombo:
        c.drawPath(shape(1.16), _line(b, 1.4));
        _objShadow(c, shape(1.04), r, a: 0.4);
        // Gema tallada: cada faceta recibe distinta luz.
        final k = r * 1.04;
        final pts = [
          m - Offset(0, k),
          m + Offset(k, 0),
          m + Offset(0, k),
          m - Offset(k, 0),
        ];
        for (final (i, t) in const [0.02, -0.24, -0.12, 0.26].indexed) {
          c.drawPath(
            Path()..addPolygon([m, pts[i], pts[(i + 1) % 4]], true),
            _fill(Color.lerp(a, t < 0 ? Colors.black : Colors.white, t.abs())!),
          );
        }
        c.drawPath(shape(0.8), _objTone(whole, hi, a));
      case PlayStyle.perilla:
        final ring = _objCircle(m, r * 1.06);
        final metal = o.skin.fx.ink ?? b;
        _objShadow(c, ring, r, a: 0.45);
        c.drawPath(ring, _objMetal(whole, metal));
        // Moleteado del canto.
        for (var i = 0; i < 60; i++) {
          final ang = i * math.pi / 30;
          c.drawLine(
            _polar(m, r * 0.95, ang),
            _polar(m, r * 1.05, ang),
            _line(Colors.black, 1, 0.3),
          );
        }
        final cap = _objCircle(m, r * 0.88);
        c.drawPath(cap, _objTone(whole, hi, lo));
        _objBevel(c, cap, 2, light: 0.6);
    }
  }

  @override
  bool shouldRepaint(_PlayPainter old) => old.o != o || old.cs != cs;
}

// ── Corazón de favoritos ──

/// Corazón dibujado al estilo del tema. Siempre es un corazón: cambia el
/// material, no el significado.
class SkinHeart extends StatelessWidget {
  const SkinHeart({
    super.key,
    required this.look,
    required this.filled,
    this.size = 24,
    this.color,
  });
  final SkinLook look;
  final bool filled;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final kind = look.fx.heart;
    final tint = color ?? (filled ? cs.primary : cs.onSurfaceVariant);
    if (kind == HeartStyle.clasico) {
      return Icon(
        filled ? Icons.favorite : Icons.favorite_border,
        size: size,
        color: tint,
      );
    }
    return CustomPaint(
      size: Size.square(size),
      painter: _HeartPainter(
        kind,
        filled,
        tint,
        look.fx.second ?? tint,
        look.opts.light,
      ),
    );
  }
}

class _HeartPainter extends CustomPainter {
  _HeartPainter(this.kind, this.on, this.a, this.b, this.light);
  final HeartStyle kind;
  final bool on, light;
  final Color a, b;

  static Path _heart(Offset m, double r) => Path()
    ..moveTo(m.dx, m.dy + r * 0.9)
    ..cubicTo(
      m.dx - r * 1.5,
      m.dy,
      m.dx - r * 0.95,
      m.dy - r * 1.05,
      m.dx,
      m.dy - r * 0.35,
    )
    ..cubicTo(
      m.dx + r * 0.95,
      m.dy - r * 1.05,
      m.dx + r * 1.5,
      m.dy,
      m.dx,
      m.dy + r * 0.9,
    )
    ..close();

  @override
  void paint(Canvas c, Size s) {
    final m = s.center(Offset.zero), r = s.width * 0.42;
    final h = _heart(m, r);
    final edge = _line(a, 1.8);
    switch (kind) {
      case HeartStyle.pixel:
        const rows = [
          '.##.##.',
          '#######',
          '#######',
          '.#####.',
          '..###..',
          '...#...',
        ];
        final u = s.width / 8;
        for (var y = 0; y < rows.length; y++) {
          for (var x = 0; x < 7; x++) {
            bool at(int yy, int xx) =>
                yy >= 0 &&
                yy < rows.length &&
                xx >= 0 &&
                xx < 7 &&
                rows[yy][xx] == '#';
            if (!at(y, x)) continue;
            final border =
                !at(y - 1, x) ||
                !at(y + 1, x) ||
                !at(y, x - 1) ||
                !at(y, x + 1);
            if (!on && !border) continue;
            c.drawRect(
              Rect.fromLTWH(u * (x + 0.5), u * (y + 1), u + 0.3, u + 0.3),
              _fill(on && y == 1 && x == 1 ? Colors.white : a),
            );
          }
        }
      case HeartStyle.cristal:
        final gem = Path()
          ..addPolygon([
            Offset(m.dx, m.dy + r),
            Offset(m.dx - r, m.dy - r * 0.1),
            Offset(m.dx - r * 0.55, m.dy - r * 0.8),
            Offset(m.dx, m.dy - r * 0.35),
            Offset(m.dx + r * 0.55, m.dy - r * 0.8),
            Offset(m.dx + r, m.dy - r * 0.1),
          ], true);
        if (on) {
          c.drawPath(gem, _fill(a));
          c.drawPath(
            Path()..addPolygon([
              Offset(m.dx, m.dy - r * 0.35),
              Offset(m.dx + r * 0.55, m.dy - r * 0.8),
              Offset(m.dx + r, m.dy - r * 0.1),
              Offset(m.dx, m.dy + r),
            ], true),
            _fill(b, 0.55),
          );
          c.drawPath(
            Path()..addPolygon([
              Offset(m.dx - r, m.dy - r * 0.1),
              Offset(m.dx - r * 0.55, m.dy - r * 0.8),
              Offset(m.dx, m.dy - r * 0.35),
            ], true),
            _fill(Colors.white, 0.45),
          );
        }
        c.drawPath(gem, edge..strokeWidth = 1.5);
        c.drawLine(
          Offset(m.dx - r, m.dy - r * 0.1),
          Offset(m.dx + r, m.dy - r * 0.1),
          _line(on ? Colors.white : a, 0.9, 0.7),
        );
      case HeartStyle.fuego:
        final flame = Path()
          ..moveTo(m.dx, m.dy + r)
          ..cubicTo(
            m.dx - r * 1.5,
            m.dy + r * 0.2,
            m.dx - r * 0.9,
            m.dy - r * 0.6,
            m.dx - r * 0.6,
            m.dy - r * 1.05,
          )
          ..quadraticBezierTo(
            m.dx - r * 0.35,
            m.dy - r * 0.6,
            m.dx - r * 0.12,
            m.dy - r * 0.45,
          )
          ..quadraticBezierTo(
            m.dx,
            m.dy - r * 0.9,
            m.dx + r * 0.3,
            m.dy - r * 1.15,
          )
          ..quadraticBezierTo(
            m.dx + r * 0.4,
            m.dy - r * 0.7,
            m.dx + r * 0.7,
            m.dy - r * 0.75,
          )
          ..cubicTo(
            m.dx + r * 1.2,
            m.dy - r * 0.1,
            m.dx + r * 1.2,
            m.dy + r * 0.3,
            m.dx,
            m.dy + r,
          )
          ..close();
        if (on) {
          c.drawPath(flame, _fill(a));
          c.drawPath(_heart(m + Offset(0, r * 0.28), r * 0.5), _fill(b));
        }
        c.drawPath(
          flame,
          _line(on && light ? const Color(0xFF141414) : a, 1.6),
        );
      case HeartStyle.vidrio:
        if (on) c.drawPath(h, _fill(a));
        c.drawPath(h, edge);
        c.drawArc(
          Rect.fromCenter(
            center: m - Offset(r * 0.45, r * 0.35),
            width: r * 0.7,
            height: r * 0.55,
          ),
          math.pi,
          1.7,
          false,
          _line(on ? Colors.white : a, 1.8, 0.85),
        );
      case HeartStyle.hoja:
        // Dos hojas que juntas forman el corazón.
        for (final d in [-1.0, 1.0]) {
          final leaf = Path()
            ..moveTo(m.dx, m.dy + r * 0.95)
            ..cubicTo(
              m.dx + d * r * 1.5,
              m.dy + r * 0.1,
              m.dx + d * r * 1.05,
              m.dy - r * 0.95,
              m.dx + d * r * 0.45,
              m.dy - r * 0.9,
            )
            ..quadraticBezierTo(m.dx, m.dy - r * 0.5, m.dx, m.dy + r * 0.95);
          if (on) c.drawPath(leaf, _fill(d < 0 ? a : Color.lerp(a, b, 0.55)!));
          c.drawPath(leaf, _line(a, 1.4));
        }
      case HeartStyle.tinta:
        // Trazo doble, como repasado a mano.
        if (on) c.drawPath(h, _fill(a));
        c.drawPath(h, edge);
        c.drawPath(h.shift(const Offset(0.9, -0.7)), _line(a, 0.9, 0.7));
      case HeartStyle.contorno:
        if (on) c.drawPath(h, _fill(a));
        c.drawPath(h, edge);
      case HeartStyle.clasico:
        break;
    }
  }

  @override
  bool shouldRepaint(_HeartPainter old) =>
      old.on != on || old.a != a || old.b != b || old.kind != kind;
}

// ── Visualizador ──

class _VizPainter extends CustomPainter {
  _VizPainter(this.o, this.cs, this.t, this.playing);
  final SkinOpts o;
  final ColorScheme cs;
  final double t;
  final bool playing;

  /// Nivel simulado de 0 a 1 de la banda [i].
  double _lvl(int i) => playing
      ? (0.25 +
                0.75 *
                    ((math.sin(t * (3 + i % 5) + i * 1.3) +
                            math.sin(t * 1.7 + i * 0.4) +
                            2) /
                        4))
            .clamp(0.08, 1.0)
      : 0.08;

  @override
  void paint(Canvas c, Size s) {
    final a = cs.primary, b = o.skin.fx.second ?? a;
    final box = Offset.zero & s;
    final mix = Paint()
      ..shader = LinearGradient(colors: [a, b]).createShader(box);
    // Las barras no crecen sin límite en pantallas anchas.
    final n = (s.width / 11).round().clamp(16, 56);
    final w = s.width / n;
    final mid = s.height / 2;
    switch (o.skin.fx.viz) {
      case VizStyle.barras:
        final p = Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [a, a.withValues(alpha: 0.35)],
          ).createShader(box);
        for (var i = 0; i < n; i++) {
          final h = s.height * _lvl(i);
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(i * w + w * 0.2, s.height - h, w * 0.6, h),
              Radius.circular(w * 0.3),
            ),
            p,
          );
        }
      case VizStyle.bloques:
        // Escalones que cambian de color hacia el pico.
        for (var i = 0; i < n; i++) {
          final h = s.height * _lvl(i);
          for (var y = 0.0; y < h; y += 6) {
            c.drawRect(
              Rect.fromLTWH(i * w + 1, s.height - y - 5, w - 2, 4),
              _fill(Color.lerp(a, b, (y / s.height * 1.3).clamp(0, 1))!),
            );
          }
        }
      case VizStyle.espejo:
        for (var i = 0; i < n; i++) {
          final h = mid * _lvl(i);
          c.drawRect(
            Rect.fromLTRB(
              i * w + w * 0.18,
              mid - h,
              (i + 1) * w - w * 0.18,
              mid + h,
            ),
            mix,
          );
        }
      case VizStyle.onda:
        for (final (k, al, sw) in [(1.0, 1.0, 2.4), (0.6, 0.45, 1.6)]) {
          final p = Path()..moveTo(0, mid);
          for (var x = 0.0; x <= s.width; x += 4) {
            final f = math.sin(math.pi * x / s.width);
            p.lineTo(
              x,
              mid +
                  (playing ? mid * 0.85 : 1.5) *
                      k *
                      f *
                      math.sin(x / (18 + 10 * k) - t * 2.6 * k) *
                      (0.6 + 0.4 * math.sin(t * 1.3 + x / 90)),
            );
          }
          c.drawPath(p, _line(k == 1 ? a : b, sw, al));
        }
      case VizStyle.vu:
        // Dos medidores de aguja, izquierda y derecha.
        final vw = (s.width - 10) / 2;
        for (final d in [0, 1]) {
          final r = Rect.fromLTWH(d * (vw + 10), 0, vw, s.height);
          final face = RRect.fromRectAndRadius(r, const Radius.circular(6));
          c.drawRRect(
            face,
            _objTone(r, const Color(0xFFFBE9BC), const Color(0xFFE8C67C)),
          );
          const wide = 0.62;
          final len = math.min(vw * 0.72, s.height * 3.2);
          final pivot = Offset(r.center.dx, s.height * 0.24 + len);
          double at(double k) => -math.pi / 2 - wide + 2 * wide * k;
          c
            ..save()
            ..clipRRect(face);
          final arc = Rect.fromCircle(center: pivot, radius: len);
          c.drawArc(arc, at(0), 2 * wide * 0.72, false, _line(_vuInk, 1.4));
          c.drawArc(
            arc,
            at(0.72),
            2 * wide * 0.28,
            false,
            _line(const Color(0xFFB3261E), 2.6),
          );
          for (var i = 0; i <= 20; i++) {
            final k = i / 20;
            c.drawLine(
              _polar(pivot, len, at(k)),
              _polar(pivot, len + (i % 5 == 0 ? 6 : 3.5), at(k)),
              _line(k > 0.72 ? const Color(0xFFB3261E) : _vuInk, 1.1),
            );
          }
          final lv = playing ? _lvl(2 + d * 5) : 0.0;
          c
            ..drawLine(
              pivot + const Offset(1.5, 2),
              _polar(pivot, len + 3, at(lv)) + const Offset(1.5, 2),
              _line(Colors.black, 1.6, 0.18),
            )
            ..drawLine(
              pivot,
              _polar(pivot, len + 3, at(lv)),
              _line(const Color(0xFF1B120A), 1.6),
            );
          // Vidrio.
          c.drawRect(
            Rect.fromLTWH(r.left, 0, vw, s.height * 0.42),
            _fill(Colors.white, 0.16),
          );
          c.restore();
          c.drawRRect(
            face.deflate(1),
            _objMetal(r, o.skin.fx.ink ?? a)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        }
      case VizStyle.rayo:
        final step = playing ? (t * 12).floor() : 0;
        for (final (col, sw, sd) in [
          (o.light ? cs.onSurface : b, 5.5, 1),
          (a, 2.6, 1),
          (b, 1.6, 2),
        ]) {
          final rnd = math.Random(step * 7 + sd);
          final p = Path()..moveTo(0, mid);
          for (var i = 1; i <= 34; i++) {
            final f = math.sin(math.pi * i / 34);
            p.lineTo(
              s.width * i / 34,
              mid +
                  (rnd.nextDouble() - 0.5) * s.height * f * (playing ? 1 : 0.1),
            );
          }
          c.drawPath(p, _line(col, sw));
        }
      case VizStyle.tramas:
        // Bloques de fotocopia cortados a mano.
        for (var i = 0; i < n; i++) {
          final h = s.height * _lvl(i);
          c.drawPath(
            Path()..addPolygon([
              Offset(i * w, s.height),
              Offset(i * w + 1, s.height - h),
              Offset((i + 1) * w - 1, s.height - h + (i % 3) * 2 - 2),
              Offset((i + 1) * w - 0.5, s.height),
            ], true),
            _fill(i % 5 == 3 ? b : cs.onSurface, i.isEven ? 0.9 : 0.65),
          );
        }
      case VizStyle.notas:
        // Teclado de piano: se encienden las teclas que suenan.
        final keys = (s.width / 13).round();
        final kw = s.width / keys;
        final ink = o.skin.fx.ink ?? a;
        for (var i = 0; i < keys; i++) {
          final lv = playing ? _lvl(i * 3) : 0.0;
          final r = Rect.fromLTWH(i * kw + 0.6, 0, kw - 1.2, s.height);
          c.drawRRect(
            RRect.fromRectAndCorners(
              r,
              bottomLeft: const Radius.circular(2.5),
              bottomRight: const Radius.circular(2.5),
            ),
            _fill(
              Color.lerp(
                const Color(0xFF2A3A5C),
                a,
                ((lv - 0.62) * 4).clamp(0, 1),
              )!,
            ),
          );
        }
        for (var i = 0; i < keys - 1; i++) {
          // Grupos de dos y tres teclas negras, como en un piano.
          if (const {2, 6}.contains(i % 7)) continue;
          final lv = playing ? _lvl(i * 5 + 1) : 0.0;
          c.drawRect(
            Rect.fromLTWH((i + 1) * kw - kw * 0.3, 0, kw * 0.6, s.height * 0.6),
            _fill(lv > 0.86 ? b : const Color(0xFF060D1B)),
          );
        }
        c.drawRect(Rect.fromLTWH(0, 0, s.width, 1.6), _fill(ink));
    }
  }

  static const _vuInk = Color(0xFF3B2814);

  @override
  bool shouldRepaint(_VizPainter old) =>
      old.t != t || old.playing != playing || old.o != o || old.cs != cs;
}
