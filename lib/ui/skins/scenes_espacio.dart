part of '../player_skins.dart';

// Escenas de espacio, cielo nocturno y pantallas.

// ── Futurista ──

void _futuristaStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, hy = g.hy;
  final deep = _mix(const Color(0xFF04060C), a, 0.09);
  _sky(
    c,
    g,
    [const Color(0xFF04060C), deep, const Color(0xFF03050A)],
    [0, hy / g.h, 1],
  );
  if (o.variant == 0 || g.calm) {
    // La luz sale del horizonte.
    c
      ..save()
      ..translate(g.w / 2, hy)
      ..scale(g.w / g.u * 1.1, 0.34);
    _BgPainter._glow(c, Offset.zero, g.u * 0.75, a, g.calm ? 0.30 : 0.42);
    c.restore();
  } else {
    _BgPainter._glow(c, g.focus, g.u * 0.8, a, 0.30);
  }
  if (o.variant == 1 && !g.calm) {
    _circuit(c, g, _line(a, g.px(1), 0.26), _fill(a, 0.55));
  } else if (o.variant == 2 && !g.calm) {
    for (var i = 1; i <= 7; i++) {
      c.drawCircle(
        g.focus,
        g.u * 0.155 * i,
        _line(a, g.px(i.isEven ? 1 : 0.6), 0.26 - i * 0.026),
      );
    }
    for (var i = 0; i < 72; i++) {
      final ang = i * math.pi / 36, q = g.u * 0.62;
      c.drawLine(
        _polar(g.focus, q, ang),
        _polar(g.focus, q + g.u * (i % 6 == 0 ? 0.03 : 0.014), ang),
        _line(a, g.px(1), i % 6 == 0 ? 0.42 : 0.2),
      );
    }
  } else {
    // Arcos finos de instrumento alrededor de la portada.
    if (!g.calm) {
      for (final (r, from, len, al) in const [
        (0.50, 3.5, 1.5, 0.34),
        (0.50, 0.4, 0.9, 0.20),
        (0.62, 2.4, 1.1, 0.16),
        (0.62, 5.2, 1.4, 0.24),
        (0.78, 3.9, 1.9, 0.12),
      ]) {
        c.drawArc(
          Rect.fromCircle(center: g.focus, radius: g.u * r),
          from,
          len,
          false,
          _line(a, g.px(1), al),
        );
      }
    }
    final floor = Rect.fromLTRB(0, hy, g.w, g.h);
    c.drawRect(
      floor,
      _grad(floor, [_mix(deep, a, 0.10), const Color(0xFF03050A)]),
    );
    _floorRays(c, g, hy, a, g.calm ? 0.16 : 0.34);
    final edge = Rect.fromLTWH(0, hy - g.px(0.7), g.w, g.px(1.4));
    c.drawRect(
      edge,
      _grad(
        edge,
        [
          a.withValues(alpha: 0),
          a.withValues(alpha: 0.8),
          a.withValues(alpha: 0),
        ],
        from: Alignment.centerLeft,
        to: Alignment.centerRight,
      ),
    );
  }
  _vignette(c, g, Colors.black, 0.45);
}

/// Pistas de circuito: haces paralelos con quiebres a 45 grados.
List<Path> _tracks(_Geo g) {
  final out = <Path>[];
  final d = g.u * 0.034;
  for (final (fx, fy, dx, dy) in const [
    (0.0, 0.10, 1.0, 1.0),
    (1.0, 0.20, -1.0, 1.0),
    (0.0, 0.92, 1.0, -1.0),
    (1.0, 0.80, -1.0, -1.0),
  ]) {
    for (var i = 0; i < 5; i++) {
      var q = Offset(g.w * fx, g.h * fy + i * d);
      final p = Path()..moveTo(q.dx, q.dy);
      final l1 = g.w * (0.10 + 0.035 * (dy > 0 ? 4 - i : i));
      final l2 = g.u * (0.07 + 0.016 * i);
      for (final v in [
        Offset(l1 * dx, 0),
        Offset(l2 * dx, l2 * dy),
        Offset(g.u * (0.10 + 0.03 * ((i * 3) % 4)) * dx, 0),
      ]) {
        q += v;
        p.lineTo(q.dx, q.dy);
      }
      out.add(p);
    }
  }
  return out;
}

void _circuit(Canvas c, _Geo g, Paint line, Paint node) {
  for (final p in _tracks(g)) {
    c.drawPath(p, line);
    final m = p.computeMetrics().first;
    final e = m.getTangentForOffset(m.length)!.position;
    c
      ..drawCircle(e, g.px(3), line)
      ..drawCircle(e, g.px(1.3), node);
  }
}

void _futuristaMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final a = o.color;
  if (o.variant == 1 && !g.calm) {
    // Pulsos que recorren las pistas.
    for (final (i, p) in _tracks(g).indexed) {
      final m = p.computeMetrics().first;
      final k = (t * 0.10 + i * 0.37) % 1;
      final end = m.length * k;
      c.drawPath(
        m.extractPath(math.max(0, end - g.u * 0.08), end),
        _line(a, g.px(1.8), 0.85 * math.sin(math.pi * k)),
      );
    }
  } else if (o.variant == 2 && !g.calm) {
    final r = Rect.fromCircle(center: g.focus, radius: g.u * 1.085);
    c.drawCircle(
      g.focus,
      r.width / 2,
      Paint()
        ..shader = SweepGradient(
          colors: [
            a.withValues(alpha: 0),
            a.withValues(alpha: 0),
            a.withValues(alpha: 0.30),
            a.withValues(alpha: 0),
          ],
          stops: const [0, 0.78, 0.995, 1],
          transform: GradientRotation(t * 0.35),
        ).createShader(r),
    );
  } else {
    _floorSteps(c, g, g.hy, a, g.calm ? 0.16 : 0.34, t * 0.12);
  }
}

// ── Galaxia ──

void _galaxiaStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color;
  final warm = _mix(const Color(0xFFFF5FA8), a, 0.25);
  _sky(c, g, [
    _mix(const Color(0xFF0B0720), a, 0.06),
    const Color(0xFF080418),
    const Color(0xFF05030F),
  ]);
  _BgPainter._glow(
    c,
    Offset(g.w * 0.05, g.h * (g.calm ? 0.10 : 0.82)),
    math.max(g.w, g.h) * 0.55,
    _mix(const Color(0xFF3A2E9A), a, 0.3),
    0.28,
  );
  // Galaxia espiral inclinada; en la app asoma desde abajo.
  final ctr = g.calm ? Offset(g.w * 0.9, g.h * 0.99) : g.focus;
  final size =
      g.u *
      (g.thumb
          ? 0.62
          : g.calm
          ? 0.85
          : 0.98);
  c
    ..save()
    ..translate(ctr.dx, ctr.dy)
    ..rotate(-0.42)
    ..scale(1, 0.52);
  _BgPainter._glow(c, Offset.zero, size * 1.25, a, 0.40);
  final rnd = math.Random(4);
  Offset arm(double k, double spread) =>
      _polar(Offset.zero, size * (0.07 + 0.95 * k), k * 4.3 + spread);
  // Gas de los dos brazos: tibio cerca del núcleo, frío en las puntas.
  for (var i = 0; i < 34; i++) {
    final k = i / 34;
    for (final turn in const [0.0, math.pi]) {
      _BgPainter._glow(
        c,
        arm(k, turn + 0.22 * math.sin(i * 1.7)),
        size * (0.17 + 0.13 * k),
        _mix(_mix(const Color(0xFFFFD9B0), warm, math.min(1, k * 2.2)), a, k),
        0.34 * (1 - k * 0.55),
      );
    }
  }
  _BgPainter._glow(c, Offset.zero, size * 0.40, const Color(0xFFFFEBD2), 0.75);
  // Polvo de estrellas repartido en espiral, en pocas tandas.
  final n = (o.variant == 1 ? 2600 : 1700) ~/ (g.thumb ? 3 : 1);
  final groups = List.generate(6, (_) => <Offset>[]);
  for (var i = 0; i < n; i++) {
    final k = math.pow(rnd.nextDouble(), 0.8).toDouble();
    final off = rnd.nextDouble() + rnd.nextDouble() + rnd.nextDouble() - 1.5;
    final q = arm(k, (i.isEven ? 0 : math.pi) + off * (0.95 - 0.35 * k));
    groups[(k * 2.999).floor() * 2 + (rnd.nextDouble() < 0.10 ? 1 : 0)].add(q);
  }
  for (final (i, pts) in groups.indexed) {
    final far = i ~/ 2, big = i.isOdd;
    c.drawPoints(
      ui.PointMode.points,
      pts,
      _line(
        _mix(
          _mix(const Color(0xFFFFF1DE), a, far * 0.38),
          Colors.white,
          big ? 0.6 : 0.2,
        ),
        g.px(big ? 2.2 : 1.1) * (g.thumb ? 0.85 : 1),
        (big ? 0.85 : 0.55) - far * 0.12,
      ),
    );
  }
  c.restore();
  _stars(c, g, g.count(o.variant == 1 ? 210 : 100), tint: a, seed: 3);
  if (!g.calm) _vignette(c, g, const Color(0xFF020108), 0.4, ctr);
}

void _galaxiaMotion(Canvas c, _Geo g, SkinOpts o, double t) =>
    _twinkle(c, g, t, g.calm ? 7 : 14, bottom: g.calm ? 0.14 : 0.5);

// ── Futuro espacial ──

void _espacialStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, b = o.second, v = o.variant;
  _sky(c, g, const [Color(0xFF07040F), Color(0xFF0E0820), Color(0xFF07040F)]);
  final big = math.max(g.w, g.h);
  _BgPainter._glow(
    c,
    Offset(g.w * 0.12, g.h * 0.10),
    big * 0.6,
    _mix(const Color(0xFF6D3BE0), a, 0.3),
    v == 1 ? 0.50 : 0.26,
  );
  if (v == 1) {
    _BgPainter._glow(
      c,
      Offset(g.w * 0.85, g.h * 0.34),
      big * 0.42,
      const Color(0xFFE0488B),
      0.34,
    );
    _BgPainter._glow(
      c,
      Offset(g.w * 0.55, g.h * 0.2),
      big * 0.3,
      const Color(0xFF3B6BE0),
      0.3,
    );
  }
  if (v == 2 && !g.calm) {
    _BgPainter._glow(c, g.focus, g.u * 0.9, a, 0.4);
    return;
  }
  _stars(c, g, g.count(110), bottom: g.calm ? 1 : 0.8, tint: a, seed: 8);
  if (v == 0 && !g.calm) {
    // Dos constelaciones a los costados de la portada.
    const one = [
      Offset(0.06, 0.30),
      Offset(0.17, 0.16),
      Offset(0.34, 0.20),
      Offset(0.44, 0.07),
      Offset(0.62, 0.12),
    ];
    const two = [
      Offset(0.94, 0.42),
      Offset(0.84, 0.58),
      Offset(0.95, 0.76),
      Offset(0.80, 0.90),
    ];
    final box = g.thumb
        ? g.r
        : g.land
        ? Rect.fromLTWH(0, 0, g.w * 0.44, g.h)
        : Rect.fromLTWH(0, g.h * 0.03, g.w, g.h * 0.52);
    Offset on(Offset q) =>
        box.topLeft + Offset(q.dx * box.width, q.dy * box.height);
    for (final (l, list) in [one, two].indexed) {
      for (var i = 0; i < list.length; i++) {
        final q = on(list[i]);
        if (i > 0) {
          final d = on(list[i - 1]);
          final gap = Offset.fromDirection((q - d).direction, g.u * 0.022);
          c.drawLine(d + gap, q - gap, _line(a, g.px(0.8), 0.45));
        }
        final lead = i == (l == 0 ? 1 : 2);
        _BgPainter._glow(c, q, g.u * 0.045, lead ? b : a, 0.55);
        c.drawPath(
          _sparkle(q, g.u * (lead ? 0.024 : 0.016)),
          _fill(lead ? _mix(b, Colors.white, 0.35) : Colors.white),
        );
      }
    }
  }
  // Limbo del planeta: noche abajo y atmósfera en el borde.
  final r = big * 1.25;
  final top = g.h * g.pick(full: 0.80, calm: 0.90, thumb: 0.76, land: 0.84);
  final ctr = Offset(g.w * 0.62, top + r);
  c
    ..drawCircle(
      ctr,
      r * 1.12,
      Paint()
        ..shader = RadialGradient(
          colors: [
            a.withValues(alpha: 0.55),
            a.withValues(alpha: 0.18),
            a.withValues(alpha: 0),
          ],
          stops: const [0.893, 0.925, 1],
        ).createShader(Rect.fromCircle(center: ctr, radius: r * 1.12)),
    )
    ..drawCircle(
      ctr,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF07040F),
            const Color(0xFF0B0718),
            _mix(const Color(0xFF0B0718), a, 0.42),
            _mix(a, Colors.white, 0.55),
          ],
          stops: const [0, 0.90, 0.985, 1],
        ).createShader(Rect.fromCircle(center: ctr, radius: r)),
    );
}

void _espacialMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  if (o.variant == 2 && !g.calm) {
    // Hiperespacio: cada estela nace, crece y se apaga.
    final rnd = math.Random(2);
    for (var i = 0; i < g.count(70 * o.amount); i++) {
      final ang = rnd.nextDouble() * 2 * math.pi;
      final z = (rnd.nextDouble() + t * 0.10) % 1;
      final d = g.u * 0.1 + z * z * (g.w + g.h) * 0.62;
      final at = _polar(g.focus, d, ang);
      c.drawLine(
        at,
        _polar(g.focus, d + g.u * (0.01 + 0.17 * z), ang),
        _line(
          i % 6 == 0 ? o.second : _mix(Colors.white, o.color, 0.3),
          g.px(0.7 + 1.1 * z),
          0.8 * math.sin(math.pi * z) * g.clear(at),
        ),
      );
    }
    return;
  }
  _twinkle(
    c,
    g,
    t,
    (o.amount * (g.calm ? 6 : 14)).round(),
    bottom: g.calm ? 0.14 : 0.5,
  );
}

// ── Aurora boreal ──

void _auroraStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color;
  _sky(
    c,
    g,
    [
      const Color(0xFF020613),
      const Color(0xFF062032),
      _mix(const Color(0xFF0A3440), a, 0.10),
    ],
    const [0, 0.55, 1],
  );
  _stars(c, g, g.count(90), bottom: 0.6, seed: 12);
  final base = g.h * g.pick(full: 0.60, calm: 0.93, thumb: 0.76, land: 0.82);
  final amp = g.u * (g.calm ? 0.11 : 0.20);
  // Sierra lejana con luz verdosa, sierra cercana y bosque.
  final far = _peaks(g, base, amp, 3.1, 1.3);
  _body(
    c,
    far,
    _mix(const Color(0xFF123A49), a, 0.16),
    const Color(0xFF051620),
    Rect.fromLTRB(0, base - amp, g.w, base + amp * 0.6),
  );
  final near = _peaks(g, base + g.u * 0.07, amp * 0.72, 4.3, 4.1);
  _body(
    c,
    near,
    const Color(0xFF08222E),
    const Color(0xFF020A10),
    Rect.fromLTRB(0, base - amp * 0.5, g.w, base + amp),
  );
  _pines(
    c,
    g,
    base + g.u * (g.calm ? 0.10 : 0.17),
    g.u * (g.thumb ? 0.15 : 0.10),
    const Color(0xFF010509),
    7,
  );
}

/// Fila de coníferas a contraluz sobre una loma.
void _pines(Canvas c, _Geo g, double base, double tall, Color color, int seed) {
  final rnd = math.Random(seed);
  double floor(double x) => base - tall * 0.35 * _noise(x / g.u * 3, seed);
  final p = _under(g, floor);
  for (var x = -tall * 0.2; x < g.w + tall * 0.2;) {
    final h = tall * (0.5 + 0.75 * rnd.nextDouble()), w = h * 0.19;
    final y = floor(x) + tall * 0.05;
    p.moveTo(x, y - h);
    // Ramas en pisos que se abren hacia abajo.
    for (var i = 1; i <= 4; i++) {
      final k = i / 4;
      p
        ..quadraticBezierTo(
          x + w * k * 0.35,
          y - h * (1 - k * 0.86),
          x + w * k,
          y - h * (1 - k * 0.94),
        )
        ..lineTo(x + w * k * 0.5, y - h * (1 - k * 0.96));
    }
    p
      ..lineTo(x + w * 0.1, y + h * 0.1)
      ..lineTo(x - w * 0.1, y + h * 0.1);
    for (var i = 4; i >= 1; i--) {
      final k = i / 4, q = (i - 1) / 4;
      p
        ..lineTo(x - w * k, y - h * (1 - k * 0.94))
        ..quadraticBezierTo(
          x - w * k * 0.35,
          y - h * (1 - k * 0.86),
          x - w * q * 0.5,
          y - h * (1 - q * 0.96),
        );
    }
    p.close();
    x += w * (0.75 + 1.2 * rnd.nextDouble());
  }
  c.drawPath(p, _fill(color));
}

void _auroraMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final a = o.color;
  final cols = o.variant == 0
      ? [
          (a, _mix(a, const Color(0xFF00A8C8), 0.6)),
          (_mix(a, const Color(0xFF00C2A8), 0.5), const Color(0xFF1C6FB8)),
        ]
      : [
          (a, const Color(0xFF7C4DFF)),
          (const Color(0xFF8C6BFF), const Color(0xFFFF6E9C)),
        ];
  final k = (o.amount * (g.calm ? 0.5 : 0.85)).clamp(0.0, 1.2);
  if (k == 0) return;
  // Las cortinas no tapan la sierra.
  final floor = g.h * g.pick(full: 0.47, calm: 0.30, thumb: 0.60, land: 0.66);
  for (var l = cols.length - 1; l >= 0; l--) {
    final (low, high) = cols[l];
    final tall = floor * (0.72 - l * 0.14);
    double edge(double i) {
      final x = i * g.w / g.u;
      return floor -
          l * tall * 0.34 +
          tall *
              0.22 *
              (math.sin(x * 3.1 + t * 0.10 + l * 2.2) +
                  0.45 * math.sin(x * 6.7 - t * 0.07 + l));
    }

    _mesh(
      c,
      64,
      5,
      (i, j) {
        // Pliegues: la cortina ondula también a lo ancho.
        final fold = g.u * 0.03 * math.sin(i * 23 + t * 0.12 + l);
        final y = edge(i) - tall * (1.18 * j - 0.10);
        return Offset(i * (g.w * 1.12) - g.w * 0.06 + fold, y);
      },
      (i, j) {
        final x = i * g.w / g.u;
        final ray =
            0.50 +
            0.28 * math.sin(x * 31 + 3 * math.sin(x * 5 + t * 0.09) + l) +
            0.22 * math.sin(x * 13 - t * 0.16 + l * 3);
        final fade = math.sin(math.pi * (0.08 + 0.84 * i)).clamp(0.0, 1.0);
        final body = j == 0
            ? 0.0
            : j < 0.3
            ? 0.95
            : math.pow(1 - j, 1.5).toDouble();
        return _mix(low, high, math.min(1, j * 1.35)).withValues(
          alpha: (body * ray * fade * k * (0.78 - l * 0.22)).clamp(0, 1),
        );
      },
      BlendMode.plus,
    );
  }
}

// ── Matrix ──

const _glyphs = r'01<>+=*:;{}[]/\|#$%&?ΛΞ7Z43E9XKYT';

double _matrixCell(_Geo g) =>
    g.u /
    (g.thumb
        ? 13
        : g.u > 600
        ? 40
        : 27);

void _matrixStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color;
  const bg = Color(0xFF000A02);
  c.drawRect(g.r, _fill(bg));
  // Las letras quedan fijas; lo que se mueve es la luz que las recorre.
  final cell = _matrixCell(g);
  final rnd = math.Random(13);
  final rows = (g.h / cell / 1.12).ceil();
  for (var i = 0; i < g.w / cell; i++) {
    final text = [
      for (var j = 0; j < rows; j++) _glyphs[rnd.nextInt(_glyphs.length)],
    ].join('\n');
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'ShareTechMono',
          fontSize: cell * 0.92,
          height: 1.12 / 0.92,
          color: _mix(a, Colors.white, 0.22),
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: cell, maxWidth: cell * 2);
    c.save();
    // La mitad va en espejo: parecen signos de otro alfabeto.
    if (i.isOdd) {
      c
        ..translate((i + 1) * cell, 0)
        ..scale(-1, 1);
    } else {
      c.translate(i * cell, 0);
    }
    tp
      ..paint(c, Offset.zero)
      ..dispose();
    c.restore();
  }
}

void _matrixMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  const bg = Color(0xFF000A02);
  final cell = _matrixCell(g);
  final rnd = math.Random(29);
  final speed = (o.variant == 1 ? 2.0 : 1.0) * o.amount;
  final step = cell * 1.12;
  for (var i = 0; i < g.w / cell; i++) {
    final period = g.h * (0.75 + 0.7 * rnd.nextDouble());
    final v = g.u * (0.10 + 0.14 * rnd.nextDouble()) * speed;
    final off = (rnd.nextDouble() * period + t * v) % period;
    // De a una letra por vez, como una pantalla.
    final y = (off / step).floor() * step;
    final deep = rnd.nextDouble();
    // La letra de la punta queda a plena luz.
    final tip = step / period;
    final show = g.thumb ? 0.6 + 0.4 * deep : 0.30 + 0.70 * deep;
    c.drawRect(
      Rect.fromLTWH(i * cell - 0.5, 0, cell + 1, g.h),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          tileMode: TileMode.repeated,
          colors: [
            bg.withValues(alpha: 0.92),
            bg.withValues(alpha: 0.90),
            bg.withValues(alpha: 1 - show * 0.55),
            bg.withValues(alpha: 1 - show * 0.75),
            bg.withValues(alpha: 1 - show),
            bg.withValues(alpha: 1 - show),
            bg.withValues(alpha: 0.92),
          ],
          stops: [0, 0.35, 0.80, 0.999 - tip, 1 - tip, 0.9995, 1],
        ).createShader(Rect.fromLTWH(0, y, cell, period)),
    );
  }
  // En la app el código solo se lee arriba y abajo.
  if (g.calm) {
    c.drawRect(
      g.r,
      _grad(
        g.r,
        [
          bg.withValues(alpha: 0.10),
          bg.withValues(alpha: 0.88),
          bg.withValues(alpha: 0.88),
          bg.withValues(alpha: 0),
        ],
        stops: const [0, 0.16, 0.80, 1],
      ),
    );
  }
}

// ── Sistema RPG ──

void _sistemaStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, b = o.second;
  final aura = o.variant == 1 ? a : b;
  _sky(
    c,
    g,
    [
      const Color(0xFF040711),
      _mix(const Color(0xFF070B1C), aura, 0.16),
      const Color(0xFF03050C),
    ],
    [0, g.pick(full: 0.42, calm: 0.9, thumb: 0.5), 1],
  );
  final hy = g.hy;
  if (!g.calm) {
    // Columna de luz que baja sobre el círculo.
    final beam = Rect.fromCenter(
      center: Offset(g.focus.dx, hy / 2),
      width: g.u * 0.9,
      height: hy,
    );
    c.drawRect(
      beam,
      _grad(
        beam,
        [
          aura.withValues(alpha: 0),
          aura.withValues(alpha: 0.26),
          aura.withValues(alpha: 0),
        ],
        from: Alignment.centerLeft,
        to: Alignment.centerRight,
      ),
    );
  }
  // Círculo de invocación apoyado en el piso.
  c
    ..save()
    ..translate(g.calm ? g.w / 2 : g.focus.dx, g.calm ? g.h * 0.985 : hy)
    ..scale(1, 0.26);
  final r = g.u * (g.calm ? 0.52 : 0.46);
  _BgPainter._glow(c, Offset.zero, r * 1.5, aura, 0.5);
  for (final (k, w, al) in const [
    (1.0, 2.0, 0.85),
    (0.93, 0.8, 0.6),
    (0.66, 1.4, 0.7),
    (0.60, 0.8, 0.45),
  ]) {
    c.drawCircle(
      Offset.zero,
      r * k,
      _line(a, g.px(w), al * (g.calm ? 0.6 : 1)),
    );
  }
  final star = Path();
  for (final off in const [0.0, math.pi / 3]) {
    for (var i = 0; i < 3; i++) {
      final q = _polar(Offset.zero, r * 0.93, off + i * 2 * math.pi / 3);
      i == 0 ? star.moveTo(q.dx, q.dy) : star.lineTo(q.dx, q.dy);
    }
    star.close();
  }
  c.drawPath(star, _line(a, g.px(1), g.calm ? 0.25 : 0.5));
  for (var i = 0; i < 36; i++) {
    final ang = i * math.pi / 18;
    c.drawLine(
      _polar(Offset.zero, r * 0.70, ang),
      _polar(Offset.zero, r * (i % 3 == 0 ? 0.88 : 0.77), ang),
      _line(a, g.px(1), 0.4),
    );
  }
  c.restore();
  // Cristales de maná en los rincones.
  final base = g.h * g.pick(full: 1.0, calm: 1.0, thumb: 1.0);
  final s = g.u * g.pick(full: 0.30, calm: 0.17, thumb: 0.34, land: 0.34);
  for (final (x, k, tilt) in const [
    (0.02, 1.0, 0.10),
    (0.13, 0.62, 0.30),
    (-0.02, 0.6, -0.2),
    (0.98, 0.85, -0.12),
    (0.88, 0.5, -0.34),
    (1.03, 0.55, 0.2),
  ]) {
    // En pantallas anchas los grupos siguen pegados al borde.
    final dx = x < 0.5 ? x * g.u : g.w - (1 - x) * g.u;
    _crystal(c, Offset(dx, base + s * 0.12), s * k, tilt, a, aura);
  }
}

/// Cristal facetado con la luz desde la izquierda.
void _crystal(Canvas c, Offset at, double h, double tilt, Color a, Color b) {
  c
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(tilt);
  final w = h * 0.17;
  final deep = _mix(const Color(0xFF060A1A), b, 0.35);
  Path face(List<Offset> q) => Path()..addPolygon(q, true);
  final tip = Offset(w * 0.1, -h);
  final l = Offset(-w, -h * 0.72), r = Offset(w, -h * 0.66);
  final m = Offset(-w * 0.15, -h * 0.60);
  final bl = Offset(-w * 0.8, 0), br = Offset(w * 0.8, 0);
  final bm = Offset(-w * 0.1, 0);
  _body(c, face([l, m, bm, bl]), _mix(a, Colors.white, 0.25), deep);
  _body(c, face([m, r, br, bm]), _mix(deep, a, 0.55), deep);
  _body(c, face([tip, m, l]), Colors.white, _mix(a, Colors.white, 0.3));
  _body(c, face([tip, r, m]), _mix(a, Colors.white, 0.35), _mix(deep, a, 0.7));
  c.restore();
}

void _sistemaMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final a = o.color, b = o.second;
  final hot = o.variant == 1 ? _mix(a, Colors.white, 0.4) : a;
  final cool = o.variant == 1 ? a : b;
  _fire(
    c,
    g,
    t,
    hot,
    cool,
    g.h *
        g.pick(full: 0.17, calm: 0.07, thumb: 0.24, land: 0.24) *
        math.min(1.4, o.amount),
    0.75,
  );
  if (g.calm) return;
  _drift(g, -t, g.count(13 * o.amount), (at, z, i, k) {
    _mote(c, at, g.px(0.9 + 2.2 * z), i.isEven ? a : b, 0.8 * k);
  }, speed: 0.035);
}
