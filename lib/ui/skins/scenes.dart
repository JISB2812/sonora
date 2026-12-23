part of '../player_skins.dart';

// Escenarios de los estilos sumados en v1.42. Cada uno tiene una parte
// quieta (papel, tramas, paisaje), que se dibuja una sola vez, y otra que se
// mueve. Así los fondos con mucho detalle no cuestan más en la TV.

const _scenes = {
  'vinilo',
  'grunge',
  'y2k',
  'zen',
  'solar',
  'sinfonia',
  'club',
  'espacial',
  'animeneon',
  'gremio',
  'aero',
  'bosque',
  'bauhaus',
  'terrario',
  'steampunk',
  'noir',
  'gatsby',
  'sistema',
  'shonen',
};

class _SceneStill extends CustomPainter {
  _SceneStill(this.o);
  final SkinOpts o;

  @override
  void paint(Canvas c, Size s) => _paintStill(c, s, o);

  @override
  bool shouldRepaint(_SceneStill old) => old.o != o;
}

class _SceneMotion extends CustomPainter {
  _SceneMotion(this.o, this.t);
  final SkinOpts o;
  final double t;

  @override
  void paint(Canvas c, Size s) => _paintMotion(c, s, o, t);

  @override
  bool shouldRepaint(_SceneMotion old) => old.t != t || old.o != o;
}

// ── Ayudas de dibujo ──

Paint _fill(Color c, [double a = 1]) =>
    Paint()..color = a == 1 ? c : c.withValues(alpha: a.clamp(0, 1));

Paint _line(Color c, double w, [double a = 1]) => Paint()
  ..color = a == 1 ? c : c.withValues(alpha: a.clamp(0, 1))
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..style = PaintingStyle.stroke;

Offset _polar(Offset o, double r, double a) =>
    o + Offset(math.cos(a), math.sin(a)) * r;

void _sky(Canvas c, Size s, List<Color> colors, [List<double>? stops]) {
  final r = Offset.zero & s;
  c.drawRect(
    r,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
        stops: stops,
      ).createShader(r),
  );
}

/// Cantidad de elementos según la pantalla: igual densidad en celular y TV.
int _count(Size s, double per100k, [double amount = 1]) =>
    (s.width * s.height / 100000 * per100k * amount).round().clamp(0, 400);

/// Manchitas de papel o grano de película.
void _grain(Canvas c, Size s, Color color, int n, double alpha, int seed) {
  final rnd = math.Random(seed);
  final p = _fill(color, alpha);
  for (var i = 0; i < n; i++) {
    c.drawRect(
      Rect.fromLTWH(
        rnd.nextDouble() * s.width,
        rnd.nextDouble() * s.height,
        0.8 + rnd.nextDouble() * 1.6,
        0.8 + rnd.nextDouble() * 1.2,
      ),
      p,
    );
  }
}

/// Trama de puntos que se achican hacia el centro.
void _halftone(
  Canvas c,
  Size s,
  Color color,
  double alpha, {
  double step = 12,
}) {
  final p = _fill(color, alpha);
  final ctr = Offset(s.width / 2, s.height * 0.4);
  final far = math.sqrt(s.width * s.width + s.height * s.height) / 2;
  var odd = false;
  for (var y = 0.0; y < s.height + step; y += step * 0.86) {
    for (var x = odd ? step / 2 : 0.0; x < s.width + step; x += step) {
      final k = (Offset(x, y) - ctr).distance / far;
      final r = (k - 0.35) * step * 0.55;
      if (r > 0.6) c.drawCircle(Offset(x, y), math.min(r, step * 0.42), p);
    }
    odd = !odd;
  }
}

/// Líneas de velocidad que apuntan al centro (cambian de lugar por cuadro).
void _speedLines(Canvas c, Size s, Color color, double alpha, int n, int seed) {
  final rnd = math.Random(seed);
  final ctr = Offset(s.width / 2, s.height * 0.36);
  final far = s.width + s.height;
  final p = _fill(color, alpha);
  for (var i = 0; i < n; i++) {
    final a = rnd.nextDouble() * 2 * math.pi;
    final from = math.max(s.width, s.height) * (0.38 + rnd.nextDouble() * 0.25);
    final w = 0.004 + rnd.nextDouble() * 0.014;
    final tip = _polar(ctr, from, a);
    final l = _polar(ctr, far, a - w), r = _polar(ctr, far, a + w);
    c.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(l.dx, l.dy)
        ..lineTo(r.dx, r.dy)
        ..close(),
      p,
    );
  }
}

/// Partículas que caen o suben: hojas, polen, brasas, burbujas, lluvia.
void _drift(
  Canvas c,
  Size s,
  double t,
  int n,
  void Function(Offset at, double k, int i) draw, {
  double speed = 20,
  double sway = 14,
  int seed = 5,
}) {
  final rnd = math.Random(seed);
  final h = s.height + 60;
  for (var i = 0; i < n; i++) {
    final x = rnd.nextDouble() * s.width;
    final k = rnd.nextDouble();
    final y = (rnd.nextDouble() * h + t * speed * (0.6 + k)) % h - 30;
    draw(Offset(x + sway * math.sin(t * 0.8 + i), y), k, i);
  }
}

void _rain(Canvas c, Size s, double t, int n, Color color, double alpha) =>
    _drift(
      c,
      s,
      t,
      n,
      (at, k, _) =>
          c.drawLine(at, at + Offset(-3, 12 + 8 * k), _line(color, 1.1, alpha)),
      speed: 420,
      sway: 0,
    );

void _leaf(Canvas c, Offset at, double size, double angle, Paint p) {
  c
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(angle);
  c.drawPath(
    Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(size * 0.5, -size * 0.45, size, 0)
      ..quadraticBezierTo(size * 0.5, size * 0.45, 0, 0),
    p,
  );
  c.restore();
}

void _gear(Canvas c, Offset at, double r, int teeth, double a, Paint p) {
  final path = Path();
  for (var i = 0; i < teeth; i++) {
    final b = a + i * 2 * math.pi / teeth;
    final w = math.pi / teeth;
    for (final (k, d) in [
      (0.84, 0.0),
      (1.0, w * 0.25),
      (1.0, w * 0.85),
      (0.84, w * 1.1),
    ]) {
      final q = _polar(at, r * k, b + d);
      i == 0 && d == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
    }
  }
  path
    ..close()
    ..addOval(Rect.fromCircle(center: at, radius: r * 0.3))
    ..fillType = PathFillType.evenOdd;
  for (var i = 0; i < 5; i++) {
    path.addOval(
      Rect.fromCircle(
        center: _polar(at, r * 0.57, a + i * 2 * math.pi / 5),
        radius: r * 0.13,
      ),
    );
  }
  c.drawPath(path, p);
}

/// Abanico art déco con el vértice en [at].
void _fan(Canvas c, Offset at, double r, Paint p, {int rays = 7}) {
  for (final k in [1.0, 0.78, 0.5]) {
    c.drawArc(
      Rect.fromCircle(center: at, radius: r * k),
      math.pi,
      math.pi,
      false,
      p,
    );
  }
  if (rays == 0) return; // solo los arcos
  for (var i = 0; i <= rays; i++) {
    final a = math.pi + i * math.pi / rays;
    c.drawLine(_polar(at, r * 0.5, a), _polar(at, r, a), p);
  }
}

void _hills(Canvas c, Size s, double base, double amp, double wave, Color col) {
  final p = Path()..moveTo(0, s.height);
  for (var x = 0.0; x <= s.width + 8; x += 8) {
    p.lineTo(
      x,
      s.height * base +
          amp * math.sin(x / wave) +
          amp * 0.4 * math.sin(x / wave * 2.3 + 1),
    );
  }
  c.drawPath(
    p
      ..lineTo(s.width + 8, s.height)
      ..close(),
    _fill(col),
  );
}

void _grid(Canvas c, Size s, double step, Paint p) {
  for (var x = 0.0; x <= s.width; x += step) {
    c.drawLine(Offset(x, 0), Offset(x, s.height), p);
  }
  for (var y = 0.0; y <= s.height; y += step) {
    c.drawLine(Offset(0, y), Offset(s.width, y), p);
  }
}

/// Llamas que suben desde el borde de abajo.
void _flames(Canvas c, Size s, double t, Color color, double k) {
  if (k <= 0) return;
  for (var l = 0; l < 3; l++) {
    final p = Path()..moveTo(0, s.height);
    for (var x = 0.0; x <= s.width + 8; x += 8) {
      final h =
          s.height *
          (0.10 + 0.05 * l) *
          k *
          (1 +
              // Lenguas finas: el pico es angosto y el valle, ancho.
              1.5 *
                  math.pow(
                    math.sin(
                      x / (15 + l * 6) + 0.6 * math.sin(t * 1.7 + x / 40),
                    ),
                    6,
                  ) *
                  (0.55 + 0.45 * math.sin(x / 61 - t * (1.4 + l * 0.4))));
      p.lineTo(x, s.height - h);
    }
    c.drawPath(
      p
        ..lineTo(s.width + 8, s.height)
        ..close(),
      _fill(color, 0.20 - l * 0.045),
    );
  }
}

/// Líneas de televisor, para los estilos retro.
void _scanlines(Canvas c, Size s, double amount) {
  if (amount <= 0) return;
  final p = _fill(Colors.black, 0.13 * amount);
  for (var y = 0.0; y < s.height; y += 4) {
    c.drawRect(Rect.fromLTWH(0, y, s.width, 1.5), p);
  }
}

// ── Parte quieta ──

void _paintStill(Canvas c, Size s, SkinOpts o) {
  final a = o.color, b = o.second, v = o.variant;
  final r = Offset.zero & s;
  final w = s.width, h = s.height;
  switch (o.skin.id) {
    case 'vinilo':
      c.drawRect(r, _fill(const Color(0xFFF7F1E3)));
      // Franjas setentosas que cruzan en diagonal.
      final bands = [
        const Color(0xFFE5A93B),
        const Color(0xFFD27A3A),
        const Color(0xFF9C4A2A),
      ];
      for (var i = 0; i < 3; i++) {
        c.drawCircle(
          Offset(w, h * 0.12),
          math.min(w, h) * (0.62 + i * 0.09),
          _line(bands[i], math.min(w, h) * 0.07, 0.22),
        );
      }
      // Mueble de madera abajo, con filete de bronce.
      final wood = [
        [const Color(0xFF6B4527), const Color(0xFF4A2E1B)],
        [const Color(0xFFC49A66), const Color(0xFFA3794A)],
        [const Color(0xFF2B2B2B), const Color(0xFF111111)],
      ][v];
      final shelf = Rect.fromLTWH(0, h * 0.965, w, h * 0.035);
      c.drawRect(
        shelf,
        Paint()..shader = LinearGradient(colors: wood).createShader(shelf),
      );
      c.drawRect(
        Rect.fromLTWH(0, h * 0.965 - 2, w, 2),
        _fill(const Color(0xFFC5A059)),
      );
      _grain(c, s, const Color(0xFF8A6A3A), _count(s, 90), 0.10, 3);
    case 'grunge':
      final paper = [
        const Color(0xFFE9E4D6),
        const Color(0xFFD9C39C),
        const Color(0xFFF1EFE6),
      ][v];
      c.drawRect(r, _fill(paper));
      if (v == 2) {
        for (var y = 34.0; y < h; y += 26) {
          c.drawLine(
            Offset(0, y),
            Offset(w, y),
            _line(const Color(0xFF7FA3C7), 1, 0.35),
          );
        }
        c.drawLine(
          const Offset(38, 0),
          Offset(38, h),
          _line(const Color(0xFFC75B5B), 1.2, 0.5),
        );
      }
      // Manchones de fotocopiadora en los bordes.
      final rnd = math.Random(8);
      for (var i = 0; i < 12; i++) {
        final left = i.isEven;
        final y = rnd.nextDouble() * h;
        final d = 10 + rnd.nextDouble() * 34;
        final path = Path()..moveTo(left ? 0 : w, y);
        for (var k = 1; k <= 5; k++) {
          path.lineTo(
            left ? d * rnd.nextDouble() : w - d * rnd.nextDouble(),
            y + k * 12,
          );
        }
        c.drawPath(
          path
            ..lineTo(left ? 0 : w, y + 70)
            ..close(),
          _fill(const Color(0xFF1A1A1A), 0.16),
        );
      }
      // Cintas de papel pegadas.
      for (final (x, y, ang) in [(0.9, 0.05, 0.5), (0.06, 0.93, 0.6)]) {
        c
          ..save()
          ..translate(w * x, h * y)
          ..rotate(ang)
          ..drawRect(const Rect.fromLTWH(-55, -13, 110, 26), _fill(b, 0.45))
          ..restore();
      }
      final g = o.amount;
      _grain(c, s, const Color(0xFF1A1A1A), _count(s, 170, g), 0.16, 4);
      for (var i = 0; i < 14 * g; i++) {
        final x = rnd.nextDouble() * w;
        c.drawLine(
          Offset(x, 0),
          Offset(x + 3, h),
          _line(Colors.black, 0.6, 0.05),
        );
      }
    case 'y2k':
      _sky(
        c,
        s,
        [
          [const Color(0xFFF2F8FF), const Color(0xFFC3D9EC)],
          [const Color(0xFFF4F5F7), const Color(0xFFB9C2CC)],
          [const Color(0xFFE6F6FF), const Color(0xFFEBDDFB)],
        ][v],
      );
      // Anillos de metal pulido.
      for (var i = 0; i < 5; i++) {
        final rr = math.min(w, h) * (0.3 + i * 0.17);
        final at = Offset(w * 0.85, h * 0.12);
        c.drawCircle(at, rr, _line(Colors.white, 9, 0.7));
        c.drawCircle(at, rr + 5, _line(const Color(0xFF7D95AD), 1.2, 0.45));
      }
      _grid(c, s, 44, _line(a, 0.6, 0.07));
    case 'zen':
      c.drawRect(
        r,
        _fill(
          [
            const Color(0xFFF6F5F0),
            const Color(0xFFE6ECE1),
            const Color(0xFFF0E8DA),
          ][v],
        ),
      );
      _grain(c, s, const Color(0xFF6B6257), _count(s, 60), 0.05, 6);
      // Surcos de rastrillo alrededor de una piedra.
      final at = Offset(w * 0.82, h * 0.88);
      for (var i = 0; i < 9; i++) {
        c.drawCircle(at, 34.0 + i * 15, _line(a, 1, 0.16 - i * 0.012));
      }
      c.drawOval(
        Rect.fromCenter(center: at, width: 46, height: 32),
        _fill(const Color(0xFF8C8A80), 0.55),
      );
    case 'solar':
      _sky(
        c,
        s,
        [
          [
            const Color(0xFF2A123F),
            const Color(0xFF7A2A4C),
            const Color(0xFFC2563A),
          ],
          [
            const Color(0xFF0B3C49),
            const Color(0xFF14696B),
            const Color(0xFFB9772F),
          ],
          [
            const Color(0xFF0B0719),
            const Color(0xFF1E1240),
            const Color(0xFF3B1C52),
          ],
        ][v],
      );
      // Mar y palmeras.
      c.drawRect(
        Rect.fromLTWH(0, h * 0.86, w, h * 0.14),
        _fill(const Color(0xFF150D24), 0.85),
      );
      for (final (x, sz, lean) in [(0.05, 0.2, 0.10), (0.96, 0.27, -0.12)]) {
        final base = Offset(w * x, h);
        final top = base + Offset(h * sz * lean, -h * sz);
        const dark = Color(0xFF0D0717);
        c.drawPath(
          Path()
            ..moveTo(base.dx, base.dy)
            ..quadraticBezierTo(base.dx, h - h * sz * 0.5, top.dx, top.dy),
          _line(dark, 6),
        );
        for (var i = 0; i < 7; i++) {
          final ang = math.pi + i * math.pi / 6;
          final tip = _polar(top, h * 0.09, ang) + Offset(0, h * 0.03);
          c.drawPath(
            Path()
              ..moveTo(top.dx, top.dy)
              ..quadraticBezierTo(
                (top.dx + tip.dx) / 2,
                top.dy - h * 0.035,
                tip.dx,
                tip.dy,
              )
              ..quadraticBezierTo(
                (top.dx + tip.dx) / 2,
                top.dy - h * 0.01,
                top.dx,
                top.dy,
              ),
            _fill(dark),
          );
        }
      }
    case 'sinfonia':
      final velvet = [
        [const Color(0xFF122B55), const Color(0xFF081328)],
        [const Color(0xFF4A1020), const Color(0xFF1C060D)],
        [const Color(0xFF26262B), const Color(0xFF09090B)],
      ][v];
      c.drawRect(
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, -0.4),
            radius: 1.1,
            colors: velvet,
          ).createShader(r),
      );
      // Pliegues del telón a los costados.
      final fold = math.min(w * 0.13, 90.0);
      for (var i = 0; i < 4; i++) {
        final fw = fold / 4;
        for (final x in [i * fw, w - (i + 1) * fw]) {
          final f = Rect.fromLTWH(x, 0, fw, h);
          c.drawRect(
            f,
            Paint()
              ..shader = LinearGradient(
                colors: [
                  Colors.black.withValues(alpha: 0.35),
                  Colors.white.withValues(alpha: 0.05),
                  Colors.black.withValues(alpha: 0.35),
                ],
              ).createShader(f),
          );
        }
      }
      // Marco dorado doble con esquinas.
      final gold = o.skin.fx.ink!;
      for (final m in [10.0, 15.0]) {
        c.drawRect(r.deflate(m), _line(gold, m == 10 ? 1.6 : 0.7, 0.8));
      }
      for (final q in [
        const Offset(10, 10),
        Offset(w - 10, 10),
        Offset(10, h - 10),
        Offset(w - 10, h - 10),
      ]) {
        c.drawCircle(q, 9, _fill(velvet.last));
        c.drawCircle(q, 9, _line(gold, 1.4));
        c.drawCircle(q, 3, _fill(gold));
      }
    case 'club':
      c.drawRect(r, _fill(Colors.black));
      if (v == 0) {
        _grid(c, s, 32, _line(a, 0.6, 0.10));
        for (var x = 32.0; x < w; x += 128) {
          for (var y = 32.0; y < h; y += 128) {
            c.drawLine(Offset(x - 5, y), Offset(x + 5, y), _line(a, 1.4, 0.6));
            c.drawLine(Offset(x, y - 5), Offset(x, y + 5), _line(a, 1.4, 0.6));
          }
        }
      }
    case 'espacial':
      c.drawRect(r, _fill(const Color(0xFF07040F)));
      _BgPainter._glow(
        c,
        Offset(w * 0.15, h * 0.2),
        math.max(w, h) * 0.6,
        const Color(0xFF6D3BE0),
        v == 1 ? 0.45 : 0.22,
      );
      _BgPainter._glow(
        c,
        Offset(w * 0.95, h * 0.8),
        math.max(w, h) * 0.55,
        v == 1 ? const Color(0xFFE0488B) : a,
        v == 1 ? 0.3 : 0.14,
      );
      if (v == 0) {
        // Constelaciones unidas por líneas finas.
        final rnd = math.Random(17);
        for (var k = 0; k < 5; k++) {
          var at = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
          for (var i = 0; i < 5; i++) {
            final to =
                at +
                Offset(
                  (rnd.nextDouble() - 0.4) * 110,
                  (rnd.nextDouble() - 0.5) * 110,
                );
            c.drawLine(at, to, _line(a, 0.8, 0.35));
            c.drawCircle(at, 2.2, _fill(i == 2 ? b : Colors.white, 0.85));
            at = to;
          }
        }
      }
    case 'animeneon':
      c.drawRect(r, _fill(const Color(0xFF080B1A)));
      // Dos paneles cortados en diagonal, como una viñeta partida.
      c.drawPath(
        Path()
          ..moveTo(0, h * 0.62)
          ..lineTo(w, h * 0.42)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close(),
        _fill(const Color(0xFF10183A)),
      );
      c.drawLine(Offset(0, h * 0.62), Offset(w, h * 0.42), _line(a, 3));
      c.drawLine(Offset(0, h * 0.635), Offset(w, h * 0.435), _line(b, 1.5));
      if (v == 1) {
        final rnd = math.Random(12);
        for (var x = 0.0; x < w;) {
          final bw = 24 + rnd.nextDouble() * 44;
          final bh = h * (0.12 + rnd.nextDouble() * 0.24);
          c.drawRect(
            Rect.fromLTWH(x, h - bh, bw - 3, bh),
            _fill(const Color(0xFF050713)),
          );
          for (var y = h - bh + 8; y < h - 6; y += 13) {
            if (rnd.nextDouble() < 0.5) {
              c.drawRect(
                Rect.fromLTWH(x + 5, y, bw - 14, 3),
                _fill(rnd.nextBool() ? a : b, 0.6),
              );
            }
          }
          x += bw;
        }
      }
      _halftone(c, s, a, 0.10);
    case 'gremio':
      final dusk = [
        const Color(0xFF12305E),
        const Color(0xFF263A55),
        const Color(0xFF4A1E22),
      ][v];
      _sky(
        c,
        s,
        [const Color(0xFF060B18), dusk, const Color(0xFF04060D)],
        [0, 0.6, 1],
      );
      // Portal lejano y montañas.
      final gate = Offset(w * 0.5, h * 0.66);
      _BgPainter._glow(c, gate, math.min(w, h) * 0.5, a, 0.35);
      final mid = Color.lerp(const Color(0xFF04060D), dusk, 0.45)!;
      _hills(c, s, 0.74, 26, 58, mid);
      _hills(c, s, 0.84, 20, 41, const Color(0xFF050912));
    case 'aero':
      _sky(
        c,
        s,
        [
          [const Color(0xFF8FD3F4), const Color(0xFFE9F9FF)],
          [const Color(0xFF7FE0E6), const Color(0xFFDDF7F5)],
          [const Color(0xFFFFD9B8), const Color(0xFFEAF6FF)],
        ][v],
      );
      for (final (x, y, k) in [
        (0.2, 0.12, 1.0),
        (0.75, 0.2, 1.3),
        (0.5, 0.42, 0.8),
      ]) {
        for (final (dx, dy, cr) in [(-28, 4, 20), (0, -6, 28), (30, 3, 22)]) {
          c.drawCircle(
            Offset(w * x + dx * k, h * y + dy * k),
            cr * k,
            _fill(Colors.white, 0.55),
          );
        }
      }
      if (v == 1) {
        for (var i = 0; i < 9; i++) {
          final x = w * (0.05 + i * 0.12);
          final p = Path()..moveTo(x, h);
          for (var y = 0.0; y < h * 0.24; y += 8) {
            p.lineTo(x + 7 * math.sin(y / 18 + i), h - y);
          }
          c.drawPath(p, _line(const Color(0xFF39A96B), 6, 0.55));
        }
      } else {
        _hills(c, s, 0.86, 16, 90, const Color(0xFFB5E48C));
        _hills(c, s, 0.92, 14, 70, const Color(0xFF7ED957));
      }
    case 'bosque':
      final night = v == 2;
      _sky(
        c,
        s,
        [
          [const Color(0xFFF6EFD9), const Color(0xFFE6E7C4)],
          [const Color(0xFFE4E8E0), const Color(0xFFD3DDCB)],
          [const Color(0xFFD9DCEB), const Color(0xFFE9E3D2)],
        ][v],
      );
      // Manchas de acuarela superpuestas.
      final rnd = math.Random(14);
      final wash = [
        const Color(0xFF8DAE5A),
        const Color(0xFFD9B65C),
        const Color(0xFF6FA3A0),
      ];
      for (var i = 0; i < 16; i++) {
        final at = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
        final rr = 40 + rnd.nextDouble() * 90;
        for (var k = 0; k < 3; k++) {
          c.drawOval(
            Rect.fromCenter(
              center: at + Offset(k * 7.0, k * 4.0),
              width: rr * (2 - k * 0.3),
              height: rr * (1.5 - k * 0.2),
            ),
            _fill(wash[i % 3], 0.045),
          );
        }
      }
      if (night) {
        c.drawCircle(
          Offset(w * 0.8, h * 0.12),
          34,
          _fill(const Color(0xFFFFF7D6), 0.95),
        );
      }
      // Copas de árboles en capas.
      for (var l = 0; l < 3; l++) {
        final col = Color.lerp(
          const Color(0xFFBFD0A0),
          const Color(0xFF6E8F4E),
          l / 2,
        )!;
        final tr = math.Random(30 + l);
        for (var x = -10.0; x < w + 30; x += 34) {
          c.drawCircle(
            Offset(x, h * (0.88 + l * 0.05) + tr.nextDouble() * 16),
            24 + tr.nextDouble() * 18,
            _fill(col, 0.75),
          );
        }
      }
      _grain(c, s, const Color(0xFF6B5A30), _count(s, 70), 0.08, 2);
    case 'bauhaus':
      c.drawRect(r, _fill(const Color(0xFFF3EEE1)));
      const red = Color(0xFFD62828), blue = Color(0xFF1F4E9E);
      const yellow = Color(0xFFF2B705), ink = Color(0xFF1B1B1B);
      final u = math.min(w, h);
      if (v == 1) {
        _grid(c, s, 40, _line(ink, 0.8, 0.12));
      }
      if (v == 2) {
        c
          ..save()
          ..translate(w / 2, h / 2)
          ..rotate(-0.6);
        for (final (y, bh, col) in [
          (-0.75, 0.10, red),
          (-0.6, 0.03, ink),
          (0.62, 0.14, blue),
          (0.8, 0.04, yellow),
        ]) {
          c.drawRect(
            Rect.fromLTWH(-w - h, u * y, 2 * (w + h), u * bh),
            _fill(col),
          );
        }
        c.restore();
      } else {
        c.drawCircle(Offset(w * 0.94, h * 0.08), u * 0.24, _fill(yellow));
        c.drawRect(
          Rect.fromLTWH(0, h - u * 0.09, u * 0.09, u * 0.09),
          _fill(red),
        );
        c.drawPath(
          Path()
            ..moveTo(w, h - u * 0.12)
            ..lineTo(w, h)
            ..lineTo(w - u * 0.12, h)
            ..close(),
          _fill(blue),
        );
        for (var i = 0; i < 4; i++) {
          c.drawRect(
            Rect.fromLTWH(0, h * 0.1 + i * 9, u * (0.16 - i * 0.03), 4),
            _fill(ink),
          );
        }
      }
    case 'terrario':
      _sky(c, s, const [
        Color(0xFF1B3B2B),
        Color(0xFF0D1F17),
        Color(0xFF0A1710),
      ]);
      _BgPainter._glow(
        c,
        Offset(w * 0.5, 0),
        math.max(w, h) * 0.6,
        const Color(0xFFCFE8A9),
        0.16,
      );
      // Helechos que asoman desde abajo.
      final rnd = math.Random(9);
      for (var x = -10.0; x < w + 20; x += 38) {
        final top = h * (0.72 + rnd.nextDouble() * 0.14);
        final lean = (rnd.nextDouble() - 0.5) * 50;
        final col = Color.lerp(
          const Color(0xFF2F6B45),
          const Color(0xFF5E9E5A),
          rnd.nextDouble(),
        )!;
        for (var k = 0.0; k < 1; k += 0.09) {
          final at = Offset(x + lean * k * k, h - (h - top) * k);
          final len = 26 * (1 - k) + 5;
          _leaf(c, at, len, -0.5, _fill(col, 0.75));
          _leaf(c, at, len, math.pi + 0.5, _fill(col, 0.75));
        }
      }
      // Estructura de vidrio y madera del invernadero.
      final wood = _line(const Color(0xFF6E5233), 5, 0.55);
      for (final x in [0.0, 0.5, 1.0]) {
        c.drawLine(Offset(w * x, 0), Offset(w * x, h), wood);
      }
      c.drawLine(Offset(0, h * 0.3), Offset(w, h * 0.3), wood);
    case 'steampunk':
      c.drawRect(
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, -0.3),
            radius: 1.2,
            colors: [
              [const Color(0xFF4A3218), const Color(0xFF1A110A)],
              [const Color(0xFF4F2A18), const Color(0xFF1A0E09)],
              [const Color(0xFF3A3A34), const Color(0xFF14130F)],
            ][v],
          ).createShader(r),
      );
      // Chapa remachada en el borde.
      final brass = o.skin.fx.ink!;
      c.drawRect(r.deflate(6), _line(brass, 5, 0.55));
      for (var x = 22.0; x < w - 10; x += 44) {
        c.drawCircle(Offset(x, 6), 3.4, _fill(const Color(0xFFC79A55)));
        c.drawCircle(Offset(x, h - 6), 3.4, _fill(const Color(0xFFC79A55)));
      }
      for (var y = 22.0; y < h - 10; y += 44) {
        c.drawCircle(Offset(6, y), 3.4, _fill(const Color(0xFFC79A55)));
        c.drawCircle(Offset(w - 6, y), 3.4, _fill(const Color(0xFFC79A55)));
      }
    case 'noir':
      c.drawRect(
        r,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(0.3, -0.5),
            radius: 1.2,
            colors: [Color(0xFF3A3A3A), Color(0xFF080808)],
          ).createShader(r),
      );
      if (v == 0) {
        // Luz que entra por la persiana.
        c
          ..save()
          ..translate(w * 0.5, h * 0.36)
          ..rotate(-0.22);
        final bw = math.max(w, h) * 0.55;
        for (var i = -7; i <= 7; i++) {
          c.drawRect(
            Rect.fromLTWH(-bw, i * 26.0, bw * 2, 12),
            _fill(Colors.white, 0.10 - i.abs() * 0.008),
          );
        }
        c.restore();
      }
    case 'gatsby':
      _sky(c, s, const [Color(0xFF12181F), Color(0xFF07090C)]);
      final gold = o.skin.fx.ink!;
      if (v == 1) {
        for (var i = 0; i < 24; i++) {
          c.drawLine(
            Offset(w / 2, h),
            _polar(Offset(w / 2, h), w + h, math.pi + i * math.pi / 23),
            _line(gold, i.isEven ? 1.6 : 0.7, 0.28),
          );
        }
      } else {
        final step = v == 0 ? 96.0 : 48.0;
        var odd = false;
        for (var y = step; y < h + step; y += step / 2) {
          for (var x = odd ? 0.0 : step / 2; x < w + step; x += step) {
            _fan(
              c,
              Offset(x, y),
              step / 2,
              _line(gold, 0.9, 0.20),
              rays: v == 0 ? 7 : 0,
            );
          }
          odd = !odd;
        }
      }
      for (final m in [9.0, 14.0, 22.0]) {
        c.drawRect(r.deflate(m), _line(gold, m == 14 ? 2.2 : 0.9, 0.75));
      }
    case 'sistema':
      c.drawRect(r, _fill(const Color(0xFF040711)));
      _BgPainter._glow(
        c,
        Offset(w * 0.5, h * 0.32),
        math.max(w, h) * 0.55,
        v == 1 ? a : b,
        0.26,
      );
      // Panel hexagonal tenue y esquinas de ventana.
      const hx = 26.0;
      var odd = false;
      for (var y = 0.0; y < h + hx; y += hx * 1.5) {
        for (var x = odd ? hx * 0.87 : 0.0; x < w + hx; x += hx * 1.74) {
          final p = Path();
          for (var i = 0; i < 6; i++) {
            final q = _polar(Offset(x, y), hx, math.pi / 6 + i * math.pi / 3);
            i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
          }
          c.drawPath(p..close(), _line(a, 0.7, 0.07));
        }
        odd = !odd;
      }
      _BgPainter._corners(c, s, a);
    case 'shonen':
      c.drawRect(r, _fill(const Color(0xFFFBF7EC)));
      if (v == 1) {
        c.drawPath(
          Path()
            ..moveTo(0, h * 0.7)
            ..lineTo(w, h * 0.55)
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close(),
          _fill(const Color(0xFFFF8A1F), 0.35),
        );
      } else if (v == 2) {
        c.drawPath(
          Path()
            ..moveTo(0, h * 0.7)
            ..lineTo(w, h * 0.55)
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close(),
          _fill(b, 0.30),
        );
      }
      _halftone(
        c,
        s,
        v == 2 ? b : const Color(0xFF141414),
        v == 3 ? 0.30 : 0.13,
        step: v == 3 ? 15 : 11,
      );
      // Marco de viñeta.
      c.drawRect(r.deflate(5), _line(const Color(0xFF141414), 3));
  }
}

// ── Parte que se mueve ──

void _paintMotion(Canvas c, Size s, SkinOpts o, double t) {
  final a = o.color, b = o.second, v = o.variant, k = o.amount;
  final w = s.width, h = s.height;
  switch (o.skin.id) {
    case 'vinilo':
      // Polvo iluminado por la lámpara.
      _drift(
        c,
        s,
        -t,
        _count(s, 5),
        (at, z, _) => c.drawCircle(
          Offset(at.dx, (at.dy + h) % h),
          1 + z * 1.6,
          _fill(b, 0.45),
        ),
        speed: 7,
      );
    case 'grunge':
      break;
    case 'y2k':
      // Reflejo que recorre el metal.
      final x = (t * 90) % (w + 500) - 250;
      final band = Rect.fromLTWH(x, 0, 200, h);
      c.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0.5),
              if (v == 2) b.withValues(alpha: 0.25),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(band),
      );
    case 'zen':
      // Un círculo que respira, sin apuro.
      final z = (math.sin(t * 0.5) + 1) / 2;
      c.drawCircle(
        Offset(w * 0.5, h * 0.34),
        math.min(w, h) * (0.40 + 0.06 * z),
        _fill(a, 0.05 + 0.03 * z),
      );
    case 'solar':
      final sun = Offset(w * 0.5, h * 0.34);
      final far = math.max(w, h) * 0.8;
      if (v != 2) {
        for (var i = 0; i < 16; i++) {
          final ang = t * 0.06 + i * math.pi / 8;
          final l = _polar(sun, far, ang - 0.07);
          final q = _polar(sun, far, ang + 0.07);
          c.drawPath(
            Path()
              ..moveTo(sun.dx, sun.dy)
              ..lineTo(l.dx, l.dy)
              ..lineTo(q.dx, q.dy)
              ..close(),
            _fill(a, 0.07 * k),
          );
        }
      } else {
        _BgPainter._stars(c, s, 60, t, Colors.white);
      }
      _BgPainter._glow(
        c,
        sun,
        math.min(w, h) * (0.62 + 0.03 * math.sin(t)),
        a,
        (0.28 * k).clamp(0, 0.6),
      );
      for (var i = 0; i < 9; i++) {
        final y = h * 0.875 + i * h * 0.013;
        final lw = w * (0.05 + 0.05 * i) * (1 + 0.3 * math.sin(t * 1.4 + i));
        c.drawLine(
          Offset(w / 2 - lw, y),
          Offset(w / 2 + lw, y),
          _line(i.isEven ? a : b, 2, 0.55),
        );
      }
    case 'sinfonia':
      // Araña de luces: destellos dorados que titilan.
      final rnd = math.Random(6);
      for (var i = 0; i < _count(s, 10); i++) {
        final at = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h * 0.7);
        final z = (math.sin(t * (0.6 + i % 4 * 0.2) + i) + 1) / 2;
        c.drawCircle(at, 1 + z * 1.6, _fill(b, 0.10 + 0.35 * z));
      }
    case 'club':
      // Golpe de cuatro tiempos (simulado) y láseres.
      final beat = 1 - (t * 2 % 1);
      if (v == 0) {
        c.drawRect(
          Rect.fromLTWH(0, h - 6, w * ((t * 0.5) % 1), 6),
          _fill(a, 0.25 + 0.6 * beat),
        );
      } else if (v == 1) {
        for (var i = 0; i < 8; i++) {
          final ang = math.pi / 2 + math.sin(t * 0.5 + i * 0.7) * 1.1;
          final from = Offset(i.isEven ? 0 : w, 0);
          c.drawLine(from, _polar(from, w + h, ang), _line(a, 1.2, 0.35));
        }
      }
    case 'espacial':
      if (v == 2) {
        final ctr = Offset(w / 2, h * 0.36);
        final rnd = math.Random(2);
        for (var i = 0; i < _count(s, 30, k); i++) {
          final ang = rnd.nextDouble() * 2 * math.pi;
          final z = (rnd.nextDouble() + t * 0.25) % 1;
          final d = z * z * (w + h) * 0.6;
          c.drawLine(
            _polar(ctr, d, ang),
            _polar(ctr, d + 4 + 34 * z, ang),
            _line(i % 6 == 0 ? b : Colors.white, 0.6 + z, z),
          );
        }
      } else {
        _BgPainter._stars(c, s, _count(s, 30, k), t, Colors.white);
        final z = (t * 0.12) % 1;
        if (z < 0.2) {
          final at = Offset(w * (0.1 + z * 4), h * (0.1 + z * 1.4));
          c.drawLine(at, at - const Offset(60, 21), _line(b, 1.6, 0.8 - z * 4));
        }
      }
    case 'animeneon':
      if (v != 1) {
        _speedLines(
          c,
          s,
          v == 2 ? a : Colors.white,
          v == 2 ? 0.28 : 0.10,
          ((v == 2 ? 70 : 40) * k).round(),
          (t * 6).floor(),
        );
      }
      _drift(
        c,
        s,
        t,
        _count(s, 5),
        (at, z, i) => c.drawLine(
          at,
          at + Offset(18 + 20 * z, -9 - 10 * z),
          _line(i.isEven ? a : b, 2, 0.6),
        ),
        speed: 46,
        sway: 0,
      );
    case 'gremio':
      _flames(c, s, t, v == 2 ? const Color(0xFFFF7043) : a, 0.9 * k);
      if (v == 1) {
        for (var i = 0; i < 5; i++) {
          _BgPainter._glow(
            c,
            Offset(
              (w * 0.3 * i + t * 12) % (w * 1.4) - w * 0.2,
              h * (0.72 + 0.05 * math.sin(t * 0.4 + i)),
            ),
            w * 0.4,
            const Color(0xFFB8C8E0),
            0.14,
          );
        }
      }
      _drift(
        c,
        s,
        -t,
        _count(s, 9, k),
        (at, z, _) => c.drawRect(
          Rect.fromCenter(
            center: Offset(at.dx, (at.dy + h) % h),
            width: 2 + z * 2,
            height: 2 + z * 2,
          ),
          _fill(v == 2 ? const Color(0xFFFFAB66) : b, 0.6),
        ),
        speed: 26,
      );
    case 'aero':
      _drift(c, s, -t, _count(s, 6, k), (at, z, _) {
        final p = Offset(at.dx, (at.dy + h) % h);
        final br = 5 + z * 15;
        c.drawCircle(p, br, _fill(Colors.white, 0.22));
        c.drawCircle(p, br, _line(Colors.white, 1.3, 0.85));
        c.drawArc(
          Rect.fromCircle(center: p, radius: br * 0.65),
          math.pi * 1.05,
          0.9,
          false,
          _line(Colors.white, 2, 0.95),
        );
      }, speed: 22);
    case 'bosque':
      if (v == 1) {
        _rain(c, s, t, _count(s, 22, k), const Color(0xFF5E7F86), 0.45);
      } else {
        _drift(
          c,
          s,
          t,
          _count(s, 5, k),
          (at, z, i) => i.isEven
              ? _leaf(
                  c,
                  at,
                  10 + z * 8,
                  t * 0.7 + i,
                  _fill(v == 2 ? const Color(0xFF6B7FA3) : b, 0.75),
                )
              : c.drawCircle(
                  at,
                  1.5 + z * 1.5,
                  _fill(const Color(0xFFD9A62E), 0.7),
                ),
          speed: 16,
          sway: 26,
        );
      }
    case 'bauhaus':
      break;
    case 'terrario':
      if (v == 2) {
        final rnd = math.Random(3);
        for (var i = 0; i < _count(s, 7, k); i++) {
          final at = Offset(
            rnd.nextDouble() * w + 18 * math.sin(t * 0.5 + i),
            h * (0.35 + rnd.nextDouble() * 0.6) +
                12 * math.cos(t * 0.6 + i * 2),
          );
          final z = (math.sin(t * 1.3 + i * 1.7) + 1) / 2;
          _BgPainter._glow(c, at, 12, const Color(0xFFF5E663), 0.6 * z);
          c.drawCircle(at, 1.8, _fill(const Color(0xFFFDF6B2), z));
        }
      } else {
        if (v == 1) {
          _rain(c, s, t, _count(s, 26, k), const Color(0xFFBFE3D6), 0.4);
        }
        // Gotas que bajan por el vidrio.
        _drift(
          c,
          s,
          t,
          _count(s, 8, k),
          (at, z, _) {
            c.drawOval(
              Rect.fromCenter(center: at, width: 3 + z * 3, height: 5 + z * 5),
              _fill(Colors.white, 0.30),
            );
          },
          speed: v == 1 ? 34 : 8,
          sway: 1,
        );
      }
    case 'steampunk':
      final brass = o.skin.fx.ink!;
      final u = math.min(w, h);
      // Engranajes que encajan: el tamaño define cuánto gira cada uno.
      _gear(
        c,
        Offset(w * 0.02, h * 0.16),
        u * 0.2,
        16,
        t * 0.2,
        _fill(brass, 0.5),
      );
      _gear(
        c,
        Offset(w * 0.02 + u * 0.27, h * 0.16 + u * 0.14),
        u * 0.125,
        10,
        -t * 0.32 + 0.2,
        _fill(a, 0.28),
      );
      _gear(
        c,
        Offset(w * 0.98, h * 0.88),
        u * 0.26,
        20,
        -t * 0.15,
        _fill(brass, 0.5),
      );
      final steam = (v == 2 ? 1.0 : 0.45) * k;
      if (steam > 0) {
        for (var i = 0; i < 6; i++) {
          final z = (t * 0.09 + i / 6) % 1;
          _BgPainter._glow(
            c,
            Offset(
              w * (0.12 + 0.02 * math.sin(t + i) + 0.18 * z),
              h * (1 - z * 0.6),
            ),
            u * (0.08 + 0.2 * z),
            const Color(0xFFE8E0D0),
            (0.28 * (1 - z) * steam).clamp(0, 1),
          );
        }
      }
    case 'noir':
      if (v == 1) {
        _rain(c, s, t, _count(s, 26), Colors.white, 0.22);
      } else if (v == 2) {
        for (var i = 0; i < 5; i++) {
          _BgPainter._glow(
            c,
            Offset(
              w * (0.2 + 0.18 * i) + 40 * math.sin(t * 0.3 + i),
              h * (0.65 + 0.12 * math.sin(t * 0.2 + i * 2)),
            ),
            math.min(w, h) * 0.45,
            Colors.white,
            0.07,
          );
        }
      }
      // Grano y rayas de la cinta, 12 veces por segundo.
      final f = (t * 12).floor();
      _grain(c, s, Colors.white, _count(s, 45, k), 0.10, f % 24);
      if (k > 0 && f % 7 < 3) {
        final x = (f * 97) % math.max(1, w.floor());
        c.drawLine(
          Offset(x.toDouble(), 0),
          Offset(x + 1.0, h),
          _line(Colors.white, 0.7, 0.14),
        );
      }
    case 'gatsby':
      _drift(
        c,
        s,
        t,
        _count(s, 6),
        (at, z, i) => c.drawRect(
          Rect.fromCenter(
            center: at,
            width: (2 + 3 * z) * math.cos(t * 2 + i).abs(),
            height: 2 + 3 * z,
          ),
          _fill(b, 0.55),
        ),
        speed: 18,
      );
    case 'sistema':
      _flames(c, s, t, v == 1 ? a : b, k);
      _drift(
        c,
        s,
        -t,
        _count(s, 8, k),
        (at, z, i) => c.drawPath(
          _diamond(Offset(at.dx, (at.dy + h) % h), 2 + z * 3),
          _fill(i.isEven ? a : b, 0.7),
        ),
        speed: 24,
      );
      // Barrido de escaneo.
      final y = (t * 70) % (h + 200) - 100;
      c.drawLine(Offset(0, y), Offset(w, y), _line(a, 1, 0.35));
    case 'shonen':
      if (v != 3) {
        _speedLines(
          c,
          s,
          const Color(0xFF141414),
          0.30,
          (46 * k).round(),
          // Cambia cada dos cuadros, como la animación «en doses».
          (t * 6).floor(),
        );
      }
  }
}

Path _diamond(Offset at, double r) => Path()
  ..moveTo(at.dx, at.dy - r)
  ..lineTo(at.dx + r * 0.7, at.dy)
  ..lineTo(at.dx, at.dy + r)
  ..lineTo(at.dx - r * 0.7, at.dy)
  ..close();
