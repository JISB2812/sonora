part of '../player_skins.dart';

// Escenas de ciudad, escenario y pantallas retro.

// ── Synthwave 80 ──

/// Sol a rayas: los cortes dejan ver el cielo.
void _stripedSun(Canvas c, Offset at, double r, List<Color> colors, double hy) {
  final cut = Path();
  var y = at.dy - r;
  // Franjas llenas que se afinan hacia abajo.
  cut.addRect(Rect.fromLTRB(at.dx - r, y, at.dx + r, at.dy - r * 0.05));
  y = at.dy - r * 0.05;
  for (var i = 0; i < 7; i++) {
    final gap = r * (0.035 + 0.012 * i), band = r * (0.125 - 0.012 * i);
    y += gap;
    cut.addRect(Rect.fromLTWH(at.dx - r, y, r * 2, band));
    y += band;
  }
  c
    ..save()
    ..clipRect(Rect.fromLTRB(at.dx - r, 0, at.dx + r, hy))
    ..clipPath(cut);
  final box = Rect.fromCircle(center: at, radius: r);
  c
    ..drawCircle(at, r, _grad(box, colors))
    ..restore();
}

void _retroStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, hy = g.hy;
  final hot = _mix(const Color(0xFFFF7A45), a, 0.15);
  _sky(
    c,
    g,
    [
      const Color(0xFF0D0322),
      const Color(0xFF2A0B4A),
      _mix(const Color(0xFF8A1E74), a, 0.25),
      hot,
    ],
    [0, hy / g.h * 0.45, hy / g.h * 0.84, hy / g.h],
  );
  _stars(c, g, g.count(60), bottom: hy / g.h * 0.7, seed: 21);
  final r = g.u * g.pick(full: 0.42, calm: 0.10, thumb: 0.33, land: 0.36);
  final sun = Offset(g.w * (g.calm || !g.land ? 0.5 : 0.22), hy - r * 0.42);
  _BgPainter._glow(c, sun, r * 2.1, a, 0.5);
  _stripedSun(c, sun, r, [
    const Color(0xFFFFE98A),
    const Color(0xFFFF9A4D),
    _mix(const Color(0xFFFF2F92), a, 0.4),
  ], hy);
  // Sierra a los costados, con el filo encendido.
  for (final (l, amp, f) in [(0, 0.17, 3.4), (1, 0.10, 5.2)]) {
    final k = g.calm ? 0.5 : 1.0;
    double y(double x) {
      final off = ((x - sun.dx).abs() / (g.u * 0.55)).clamp(0.0, 1.0);
      final v = x / g.u * f + 0.8 + l * 2;
      final pk =
          0.68 * (1 - math.sin(v).abs()) + 0.32 * (1 - math.sin(v * 2.3).abs());
      return hy - g.u * amp * k * pk * (0.15 + 0.85 * off);
    }

    final p = _under(g, y);
    c
      ..drawPath(
        p,
        _grad(Rect.fromLTRB(0, hy - g.u * amp, g.w, hy), [
          l == 0 ? const Color(0xFF4A1364) : const Color(0xFF260840),
          l == 0 ? const Color(0xFF7A1E72) : const Color(0xFF3A0D52),
        ]),
      )
      ..drawPath(p, _line(l == 0 ? a : o.second, g.px(0.9), 0.55));
  }
  final floor = Rect.fromLTRB(0, hy, g.w, g.h);
  c.drawRect(
    floor,
    _grad(
      floor,
      [
        _mix(const Color(0xFF4A0F5E), a, 0.25),
        const Color(0xFF1A0530),
        const Color(0xFF0B0218),
      ],
      stops: const [0, 0.35, 1],
    ),
  );
  _BgPainter._glow(c, Offset(sun.dx, hy), g.u * 0.5, hot, 0.22);
  c.drawRect(
    floor,
    _grad(floor, [const Color(0x000B0218), const Color(0xAA0B0218)]),
  );
  _floorRays(c, g, hy, a, g.calm ? 0.35 : 0.75);
  c.drawLine(
    Offset(0, hy),
    Offset(g.w, hy),
    _line(_mix(a, Colors.white, 0.45), g.px(1.4), 0.9),
  );
  _scanlines(c, g, o.amount);
}

void _retroMotion(Canvas c, _Geo g, SkinOpts o, double t) =>
    _floorSteps(c, g, g.hy, o.color, g.calm ? 0.35 : 0.75, t * 0.16);

// ── Vaporwave ──

void _vaporStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, b = o.second, night = o.variant == 1, hy = g.hy;
  final sky = night
      ? [
          const Color(0xFF140A33),
          const Color(0xFF3A1B6B),
          const Color(0xFF9A4FB0),
        ]
      : g.calm
      ? [
          const Color(0xFF3A2470),
          const Color(0xFF7A4BB0),
          const Color(0xFFD873C0),
        ]
      : [
          const Color(0xFF6B5BD6),
          const Color(0xFFC77BE0),
          const Color(0xFFFFB3D4),
        ];
  _sky(c, g, [...sky, sky.last], [0, hy / g.h * 0.55, hy / g.h, 1]);
  if (night) _stars(c, g, g.count(60), bottom: 0.4, seed: 5);
  final r = g.u * g.pick(full: 0.44, calm: 0.10, thumb: 0.31, land: 0.36);
  final sun = Offset(g.w * (g.land && g.full ? 0.22 : 0.5), hy - r * 0.55);
  _BgPainter._glow(c, sun, r * 1.8, const Color(0xFFFFE0F0), 0.35);
  _stripedSun(c, sun, r, [
    const Color(0xFFFFF6B8),
    const Color(0xFFFFB38F),
    _mix(const Color(0xFFFF6FB5), a, 0.4),
  ], hy);
  final light = night ? const Color(0xFFD9B8FF) : Colors.white;
  final shade = night ? const Color(0xFF6A3FA0) : const Color(0xFFE59AD6);
  for (final (x, y, w, s) in const [
    (0.06, 0.93, 0.50, 2),
    (0.97, 0.88, 0.58, 5),
    (0.86, 0.34, 0.34, 8),
    (0.10, 0.22, 0.28, 4),
  ]) {
    if (g.calm && y < 0.5) continue;
    _cloud(
      c,
      Offset(g.w * x, hy * (g.calm ? 1 : y)),
      g.u * w * (g.calm ? 0.5 : 1),
      light,
      shade,
      0.75,
      s,
    );
  }
  // Damero en perspectiva.
  final floor = Rect.fromLTRB(0, hy, g.w, g.h);
  final tile = night ? const Color(0xFF1B0F3A) : const Color(0xFF2A1758);
  c.drawRect(floor, _grad(floor, [_mix(tile, sky.last, 0.55), tile]));
  final p = Path();
  const z0 = 1.0;
  double depth(int i) => hy + (g.h - hy) * z0 / (z0 + i * 0.42);
  final cw = g.u * 0.24, cx = g.w / 2;
  for (var i = 0; i < 14; i++) {
    final y1 = depth(i), y2 = depth(i + 1);
    final k1 = (y1 - hy) / (g.h - hy), k2 = (y2 - hy) / (g.h - hy);
    final n = (g.w / cw / k2 / 2).ceil().clamp(1, 60);
    for (var j = -n; j <= n; j++) {
      if ((i + j).isOdd) continue;
      p.addPolygon([
        Offset(cx + j * cw * k1, y1),
        Offset(cx + (j + 1) * cw * k1, y1),
        Offset(cx + (j + 1) * cw * k2, y2),
        Offset(cx + j * cw * k2, y2),
      ], true);
    }
  }
  c.drawPath(
    p,
    _grad(floor, [
      _mix(sky.last, b, 0.4).withValues(alpha: 0.25),
      _mix(a, b, 0.55).withValues(alpha: g.calm ? 0.35 : 0.7),
    ]),
  );
  if (!g.calm) {
    // Columnas clásicas a los lados.
    final foot = hy + (g.h - hy) * (g.thumb ? 0.42 : 0.16);
    for (final (x, k) in [(g.w - g.u * 0.10, 1.0), (g.u * 0.09, 0.66)]) {
      if (g.land && x > g.w / 2) continue;
      _column(
        c,
        Offset(x, foot),
        (foot - g.h * 0.12) * k * (g.thumb ? 0.8 : 0.72),
        night,
        broken: k < 1,
      );
    }
  }
  _scanlines(c, g, o.amount);
}

/// Columna estriada con la luz desde la izquierda.
void _column(
  Canvas c,
  Offset foot,
  double h,
  bool night, {
  bool broken = false,
}) {
  final w = h * 0.13;
  final lit = night ? const Color(0xFFCDB4F2) : const Color(0xFFFFF4FA);
  final dim = night ? const Color(0xFF4A2F82) : const Color(0xFFB08AD8);
  void slab(double x, double y, double ww, double hh) {
    final r = Rect.fromLTWH(foot.dx - ww / 2 + x, foot.dy - y - hh, ww, hh);
    c.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(hh * 0.25)),
      _grad(
        r,
        [lit, dim],
        from: Alignment.centerLeft,
        to: Alignment.centerRight,
      ),
    );
  }

  slab(0, 0, w * 1.7, h * 0.03);
  slab(0, h * 0.03, w * 1.4, h * 0.03);
  final top = foot.dy - h * (broken ? 0.94 : 0.90), base = foot.dy - h * 0.06;
  final shaft = Path()
    ..moveTo(foot.dx - w * 0.5, base)
    ..lineTo(foot.dx - w * 0.43, top + (broken ? h * 0.05 : 0));
  if (broken) {
    shaft
      ..lineTo(foot.dx - w * 0.15, top)
      ..lineTo(foot.dx + w * 0.1, top + h * 0.07)
      ..lineTo(foot.dx + w * 0.43, top + h * 0.025);
  } else {
    shaft.lineTo(foot.dx + w * 0.43, top);
  }
  shaft
    ..lineTo(foot.dx + w * 0.5, base)
    ..close();
  final box = Rect.fromLTRB(foot.dx - w / 2, top, foot.dx + w / 2, base);
  c
    ..drawPath(
      shaft,
      _grad(
        box,
        [lit, dim],
        from: Alignment.centerLeft,
        to: Alignment.centerRight,
      ),
    )
    ..save()
    ..clipPath(shaft);
  for (var i = 1; i < 5; i++) {
    final x = box.left + w * i / 5;
    c.drawLine(
      Offset(x, top),
      Offset(x, base),
      _line(dim, math.max(0.5, w * 0.05), 0.55),
    );
  }
  c.restore();
  if (broken) return;
  slab(0, h * 0.90, w * 1.25, h * 0.03);
  slab(0, h * 0.93, w * 1.6, h * 0.045);
}

void _vaporMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  if (g.thumb) return;
  // Esferas de vidrio que flotan muy despacio.
  for (final (i, q) in const [
    (0.13, 0.10, 0.050),
    (0.86, 0.155, 0.032),
    (0.92, 0.47, 0.044),
  ].indexed) {
    final (x, y, r) = q;
    final at = Offset(
      g.w * (g.land ? x * 0.42 : x),
      g.h * (g.land ? y * 1.6 : y) + g.u * 0.018 * math.sin(t * 0.35 + i * 2),
    );
    final rr = g.u * r;
    c.drawCircle(
      at,
      rr,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.5),
          radius: 1.1,
          colors: [
            Colors.white,
            i.isEven ? o.second : o.color,
            const Color(0xFF6B3FB0),
          ],
          stops: const [0, 0.42, 1],
        ).createShader(Rect.fromCircle(center: at, radius: rr)),
    );
  }
}

// ── Ciudad (Cyberpunk y Anime neón) ──

/// Fila de edificios con remates distintos, ventanas en grilla y bruma.
void _skyline(
  Canvas c,
  _Geo g, {
  required double base,
  required double low,
  required double high,
  required double wide,
  required Color top,
  required Color haze,
  List<Color> lights = const [],
  double lit = 0.3,
  int seed = 1,
}) {
  final rnd = math.Random(seed);
  final body = Path();
  final wins = [for (final _ in lights) Path()];
  final ww = wide * 0.075, wh = wide * 0.055;
  var x = -wide * rnd.nextDouble();
  while (x < g.w) {
    final w = wide * (0.62 + 0.8 * rnd.nextDouble());
    final h = low + (high - low) * math.pow(rnd.nextDouble(), 1.4);
    final t = base - h;
    body.addRect(Rect.fromLTRB(x, t, x + w, g.h + 1));
    switch (rnd.nextInt(5)) {
      case 0: // Remate escalonado.
        body
          ..addRect(
            Rect.fromLTWH(x + w * 0.18, t - h * 0.07, w * 0.64, h * 0.08),
          )
          ..addRect(
            Rect.fromLTWH(x + w * 0.34, t - h * 0.12, w * 0.32, h * 0.08),
          );
      case 1: // Antena.
        body
          ..addRect(
            Rect.fromLTWH(x + w * 0.30, t - h * 0.03, w * 0.4, h * 0.04),
          )
          ..addRect(
            Rect.fromLTWH(
              x + w * 0.49,
              t - h * 0.20,
              math.max(0.8, w * 0.025),
              h * 0.2,
            ),
          );
      case 2: // Techo en pendiente.
        body.addPolygon([
          Offset(x, t + 1),
          Offset(x + w, t + 1),
          Offset(x + w, t - h * 0.10),
        ], true);
      default:
        break;
    }
    if (lights.isNotEmpty) {
      final m = ww * 1.4;
      final n = ((w - m) / (ww * 2)).floor();
      final pad = (w - (n * 2 - 1) * ww) / 2;
      for (var y = t + m; y < g.h; y += wh * 2.6) {
        // Algunos pisos enteros a oscuras: se lee como edificio.
        final floor = rnd.nextDouble() < 0.35 ? 0.05 : lit;
        for (var i = 0; i < n; i++) {
          if (rnd.nextDouble() > floor) continue;
          wins[rnd.nextInt(wins.length)].addRect(
            Rect.fromLTWH(x + pad + i * ww * 2, y, ww, wh),
          );
        }
      }
    }
    x += w + wide * 0.04 * rnd.nextInt(3);
  }
  c.drawPath(
    body,
    _grad(Rect.fromLTRB(0, base - high, g.w, base), [top, haze]),
  );
  for (final (i, p) in wins.indexed) {
    c.drawPath(
      p,
      _grad(Rect.fromLTRB(0, base - high, g.w, base), [
        lights[i],
        lights[i].withValues(alpha: 0.12),
      ]),
    );
  }
}

/// Cartel vertical de neón con su resplandor.
void _sign(Canvas c, _Geo g, Rect r, Color color, int marks) {
  final gl = r.inflate(r.width * 2.2);
  _BgPainter._glow(c, gl.center, r.height * 0.95, color, 0.36);
  final rr = RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.22));
  c
    ..drawRRect(rr, _fill(const Color(0xFF12061E)))
    ..drawRRect(rr, _line(color, math.max(0.7, r.width * 0.09)));
  final d = r.height / marks, s = r.width * 0.22;
  for (var i = 0; i < marks; i++) {
    final at = Offset(r.center.dx, r.top + d * (i + 0.5));
    final p = Path()
      ..moveTo(at.dx - s, at.dy - s)
      ..lineTo(at.dx + s, at.dy - s);
    switch (i % 3) {
      case 0:
        p
          ..moveTo(at.dx, at.dy - s)
          ..lineTo(at.dx, at.dy + s);
      case 1:
        p
          ..lineTo(at.dx - s, at.dy + s)
          ..lineTo(at.dx + s, at.dy + s);
      default:
        p
          ..lineTo(at.dx + s, at.dy + s)
          ..moveTo(at.dx - s, at.dy)
          ..lineTo(at.dx + s, at.dy);
    }
    c.drawPath(
      p,
      _line(_mix(color, Colors.white, 0.45), math.max(0.6, r.width * 0.08)),
    );
  }
}

void _cyberStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, b = o.second;
  final base = g.h * g.pick(full: 0.62, calm: 1.0, thumb: 0.94, land: 0.92);
  final haze = _mix(const Color(0xFF5A1660), a, 0.35);
  _sky(
    c,
    g,
    [
      const Color(0xFF0A0616),
      const Color(0xFF1E0A38),
      haze,
      _mix(haze, const Color(0xFF0A0614), 0.55),
    ],
    [0, base / g.h * 0.42, base / g.h * 0.86, 1],
  );
  final u = g.u;
  final k = g.pick(full: 1.0, calm: 0.42, thumb: 1.0, land: 0.9);
  // Luna detrás de la bruma.
  final moon = Offset(
    g.w * (g.land && g.full ? 0.30 : 0.70),
    base - u * (g.thumb ? 0.60 : 0.92) * k,
  );
  if (!g.calm) {
    _BgPainter._glow(c, moon, u * 0.62, a, 0.42);
    c.drawCircle(
      moon,
      u * 0.17,
      _grad(Rect.fromCircle(center: moon, radius: u * 0.17), [
        _mix(a, Colors.white, 0.55),
        _mix(haze, a, 0.4),
      ]),
    );
  } else {
    _BgPainter._glow(c, Offset(g.w * 0.7, g.h), u * 0.9, a, 0.3);
  }
  final far = _mix(const Color(0xFF3B1250), a, 0.22);
  _skyline(
    c,
    g,
    base: base,
    low: u * 0.34 * k,
    high: u * 0.80 * k,
    wide: u * 0.10,
    top: far,
    haze: haze,
    seed: 31,
  );
  _skyline(
    c,
    g,
    base: base,
    low: u * 0.22 * k,
    high: u * 0.62 * k,
    wide: u * (g.thumb ? 0.20 : 0.15),
    top: const Color(0xFF1C0A30),
    haze: _mix(haze, const Color(0xFF1C0A30), 0.35),
    lights: [_mix(a, Colors.white, 0.25), _mix(b, Colors.white, 0.1)],
    lit: 0.24,
    seed: 77,
  );
  _skyline(
    c,
    g,
    base: base,
    low: u * 0.06 * k,
    high: u * 0.34 * k,
    wide: u * (g.thumb ? 0.30 : 0.22),
    top: const Color(0xFF0B0516),
    haze: const Color(0xFF140720),
    lights: [b, _mix(a, Colors.white, 0.35), const Color(0xFFFFD98A)],
    lit: 0.22,
    seed: 9,
  );
  if (!g.calm) {
    _sign(
      c,
      g,
      Rect.fromLTWH(u * 0.08, base - u * 0.46, u * 0.062, u * 0.25),
      a,
      4,
    );
    if (!(g.land && g.full)) {
      _sign(
        c,
        g,
        Rect.fromLTWH(g.w - u * 0.17, base - u * 0.38, u * 0.05, u * 0.17),
        b,
        3,
      );
    }
  }
  if (!g.calm && !g.thumb) {
    // Calle mojada: la ciudad se refleja en trazos largos.
    final street = Rect.fromLTRB(0, base, g.w, g.h);
    c.drawRect(
      street,
      _grad(street, [const Color(0xFF1C0A2C), const Color(0xFF07030F)]),
    );
    final rnd = math.Random(6);
    for (var i = 0; i < 16; i++) {
      final at = Offset(
        rnd.nextDouble() * g.w,
        base + u * 0.02 + rnd.nextDouble() * u * 0.05,
      );
      final r = Rect.fromLTWH(
        at.dx,
        at.dy,
        u * (0.012 + 0.03 * rnd.nextDouble()),
        (g.h - base) * (0.35 + 0.5 * rnd.nextDouble()),
      );
      final col = i.isEven ? a : b;
      c.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(r.width / 2)),
        _grad(
          r,
          [
            col.withValues(alpha: 0),
            col.withValues(alpha: 0.26),
            col.withValues(alpha: 0),
          ],
          stops: const [0, 0.25, 1],
        ),
      );
    }
  }
}

/// Lluvia fina: cada gota es un trazo que se afina hacia atrás.
void _rainfall(
  Canvas c,
  _Geo g,
  double t,
  int n,
  Color color,
  double a, {
  double slant = 0.12,
}) {
  final near = Path(), far = Path();
  final rnd = math.Random(4);
  final h = g.h * 1.2;
  for (var i = 0; i < n; i++) {
    final z = rnd.nextDouble();
    final x = rnd.nextDouble() * (g.w + h * slant);
    final y =
        (rnd.nextDouble() * h + t * g.u * (0.7 + 0.7 * z)) % h - g.h * 0.1;
    final l = g.u * (0.03 + 0.05 * z);
    (z > 0.6 ? near : far)
      ..moveTo(x - y * slant, y)
      ..lineTo(x - (y + l) * slant, y + l);
  }
  c
    ..drawPath(far, _line(color, g.px(0.6), a * 0.5))
    ..drawPath(near, _line(color, g.px(1), a));
}

void _cyberMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  if (o.variant != 0 || o.amount == 0) return;
  _rainfall(
    c,
    g,
    t,
    g.count(70 * o.amount),
    _mix(o.color, Colors.white, 0.6),
    0.26,
  );
}

// ── Anime neón ──

void _neonStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, b = o.second, v = o.variant;
  final blue = _mix(const Color(0xFF121C48), a, 0.12);
  _sky(c, g, [const Color(0xFF080B1A), const Color(0xFF0B1130)]);
  // El corte en diagonal divide la escena.
  final y0 = g.h * g.pick(full: 0.64, calm: 1.0, thumb: 0.80, land: 0.98);
  final y1 = g.h * g.pick(full: 0.42, calm: 0.84, thumb: 0.36, land: 0.46);
  double cut(double x) => y0 + (y1 - y0) * x / g.w;
  final low = Path()
    ..moveTo(0, y0)
    ..lineTo(g.w, y1)
    ..lineTo(g.w, g.h)
    ..lineTo(0, g.h)
    ..close();
  _BgPainter._glow(c, Offset(g.w * 0.5, cut(g.w * 0.5)), g.u * 0.95, a, 0.38);
  if (v == 1) {
    _skyline(
      c,
      g,
      base: y0,
      low: g.u * 0.12,
      high: g.u * (g.calm ? 0.26 : 0.62),
      wide: g.u * 0.17,
      top: const Color(0xFF0F1740),
      haze: _mix(blue, a, 0.35),
      lights: [_mix(a, Colors.white, 0.4), b],
      lit: 0.25,
      seed: 12,
    );
  }
  c.drawPath(
    low,
    _grad(
      Rect.fromLTRB(0, math.min(y0, y1), g.w, g.h),
      [_mix(blue, a, 0.28), blue, const Color(0xFF080B1A)],
      stops: const [0, 0.4, 1],
      from: Alignment.topRight,
      to: Alignment.bottomLeft,
    ),
  );
  // Trama que nace en el corte y se pierde.
  c
    ..save()
    ..clipPath(low);
  _tone(c, g, _fill(a, 0.30), (x, y) {
    final d = (y * g.h - cut(x * g.w)) / (g.u * (g.calm ? 0.22 : 0.42));
    return (0.85 - d) * (0.35 + 0.65 * x);
  });
  c.restore();
  // Tajos de energía: lentes finas con el centro blanco.
  void slash(double off, double w, Color col, double from, double to) {
    Offset at(double k, double d) {
      final x = g.w * k;
      return Offset(x, cut(x) + g.u * off + d);
    }

    final p = Path()..moveTo(at(from, 0).dx, at(from, 0).dy);
    final m = at((from + to) / 2, -g.u * w), n = at((from + to) / 2, g.u * w);
    p
      ..quadraticBezierTo(m.dx, m.dy, at(to, 0).dx, at(to, 0).dy)
      ..quadraticBezierTo(n.dx, n.dy, at(from, 0).dx, at(from, 0).dy);
    c.drawPath(p, _fill(col));
  }

  final k = g.calm ? 0.55 : 1.0;
  slash(0, 0.034 * k, a.withValues(alpha: 0.35), -0.15, 1.15);
  slash(0, 0.017 * k, a, -0.1, 1.1);
  slash(0, 0.007 * k, Colors.white, 0.05, 1.02);
  slash(0.05 * k, 0.009 * k, b, 0.3, 1.12);
  if (!g.calm) {
    slash(-0.09, 0.006, b, 0.62, 1.1);
    slash(-0.13, 0.004, a, -0.1, 0.34);
  }
}

/// Líneas de velocidad: cuñas largas que respiran, sin parpadeo.
void _burst(
  Canvas c,
  _Geo g,
  Offset ctr,
  Paint paint,
  int n,
  double t, {
  double inner = 0.62,
  double wide = 0.011,
  int seed = 7,
}) {
  if (n <= 0) return;
  final rnd = math.Random(seed);
  final far = g.w + g.h;
  final p = Path();
  // La boca es un óvalo que sigue la forma de la pantalla.
  final rx = g.land && g.full ? g.w * 0.24 : g.w * 0.5;
  final ry = g.land && g.full ? g.h * 0.5 : math.min(g.h * 0.5, g.w * 0.72);
  for (var i = 0; i < n; i++) {
    final ang = (i + 0.85 * rnd.nextDouble()) * 2 * math.pi / n;
    final z = rnd.nextDouble();
    final k =
        inner * 1.35 * (0.88 + 0.5 * z + 0.05 * math.sin(t * 0.8 + i * 2.4));
    final e = Offset(math.cos(ang) * rx * k, math.sin(ang) * ry * k);
    final dir = e.direction;
    final w = wide * (0.35 + 1.3 * rnd.nextDouble());
    final tip = ctr + e;
    final l = _polar(ctr, far, dir - w), q = _polar(ctr, far, dir + w);
    p
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(l.dx, l.dy)
      ..lineTo(q.dx, q.dy)
      ..close();
  }
  c.drawPath(p, paint);
}

void _neonMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final v = o.variant;
  if (v == 1) return;
  final fast = v == 2;
  final far = math.max(g.w, g.h);
  _burst(
    c,
    g,
    g.focus,
    Paint()
      ..shader = RadialGradient(
        colors: [
          _mix(o.color, Colors.white, 0.7).withValues(alpha: 0),
          _mix(
            o.color,
            Colors.white,
            0.6,
          ).withValues(alpha: fast ? 0.55 : 0.26),
          o.color.withValues(alpha: 0.05),
        ],
        stops: const [0.25, 0.55, 1],
      ).createShader(Rect.fromCircle(center: g.focus, radius: far * 0.75)),
    ((fast ? 90 : 46) * o.amount * (g.thumb ? 0.6 : 1)).round(),
    t,
    inner: 0.72,
  );
}

// ── Pixel arcade ──

/// Lado del pixel: todo cae en esta grilla.
double _pxCell(_Geo g) =>
    (g.u /
            (g.thumb
                ? 34
                : g.u > 600
                ? 110
                : 74))
        .clamp(2.0, 9.0);

void _pixelStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, q = _pxCell(g);
  final cols = (g.w / q).ceil(), rows = (g.h / q).ceil();
  Rect cell(int x, int y, [int w = 1, int h = 1]) =>
      Rect.fromLTWH(x * q, y * q, w * q, h * q);
  // Cielo en escalones con transición tramada.
  final sky = [
    const Color(0xFF0E0B1E),
    const Color(0xFF17123A),
    const Color(0xFF241A54),
    const Color(0xFF3A2470),
    _mix(const Color(0xFF5A3488), a, 0.12),
  ];
  final hy = (g.h * g.pick(full: 0.60, calm: 0.95, thumb: 0.82, land: 0.86) / q)
      .round();
  final band = hy / sky.length;
  for (var i = 0; i < sky.length; i++) {
    final y = (band * i).round();
    c.drawRect(cell(0, y, cols, rows - y), _fill(sky[i]));
    if (i == 0) continue;
    final dots = Path();
    for (var x = 0; x < cols; x++) {
      if (x.isEven) dots.addRect(cell(x, y - 1));
      if (x % 4 == 1) dots.addRect(cell(x, y - 2));
    }
    c.drawPath(dots, _fill(sky[i]));
  }
  // Luna redonda en pixeles, con sombra.
  if (!g.calm) {
    final mr = g.thumb ? 5 : 9;
    final mx = (cols * (g.land && g.full ? 0.36 : 0.80)).round();
    final my = g.thumb ? 8 : (g.land ? 14 : (hy * 0.20).round());
    final lit = Path(), dim = Path();
    for (var y = -mr; y <= mr; y++) {
      for (var x = -mr; x <= mr; x++) {
        if (x * x + y * y > mr * mr + 1) continue;
        final e = (x + 3) * (x + 3) + (y + 3) * (y + 3);
        (e > mr * mr * 1.1 ? dim : lit).addRect(cell(mx + x, my + y));
      }
    }
    c
      ..drawPath(lit, _fill(const Color(0xFFFFF3C4)))
      ..drawPath(dim, _fill(const Color(0xFFE3C48A)));
  }
  // Estrellas alineadas a la grilla.
  final rnd = math.Random(9);
  final st = Path();
  for (var i = 0; i < g.count(g.calm ? 8 : 38); i++) {
    st.addRect(
      cell(
        rnd.nextInt(cols),
        rnd.nextInt(math.max(1, g.calm ? rows ~/ 7 : hy * 2 ~/ 3)),
      ),
    );
  }
  c.drawPath(st, _fill(Colors.white, 0.55));
  // Tres planos de sierra escalonada, con luz en el filo.
  final k = g.pick(full: 1.0, calm: 0.45, thumb: 0.55, land: 0.8);
  for (final (l, col, amp, f, up) in [
    (0, const Color(0xFF4B3585), 17.0, 0.11, 12.0),
    (1, _mix(const Color(0xFF2C3F70), a, 0.18), 12.0, 0.17, 7.0),
    (2, _mix(const Color(0xFF1C3A44), a, 0.30), 6.0, 0.23, 3.0),
  ]) {
    final body = Path(), rim = Path();
    for (var x = 0; x < cols; x++) {
      // De a dos columnas: escalones más limpios.
      final v = (x ~/ 2) * 2 * f + l * 2.3;
      final e = ((up + amp * (0.5 + 0.5 * _noise(v, l + 2))) * k).round();
      body.addRect(cell(x, hy - e, 1, rows - hy + e));
      rim.addRect(cell(x, hy - e));
    }
    c
      ..drawPath(body, _fill(col))
      ..drawPath(rim, _fill(_mix(col, Colors.white, 0.22)));
  }
  // Suelo: pasto y tierra con piedras.
  final grass = _mix(a, const Color(0xFF1E6B3A), 0.35);
  const soil = Color(0xFF2B1B2E);
  c
    ..drawRect(cell(0, hy, cols, rows - hy), _fill(soil))
    ..drawRect(cell(0, hy, cols, 2), _fill(grass))
    ..drawRect(cell(0, hy, cols), _fill(_mix(grass, Colors.white, 0.35)));
  final tufts = Path(), stones = Path();
  for (var x = 0; x < cols; x++) {
    if (rnd.nextInt(3) == 0) {
      tufts.addRect(cell(x, hy + 2, 1, 1 + rnd.nextInt(2)));
    }
  }
  for (var i = 0; i < cols; i++) {
    final y = hy + 5 + rnd.nextInt(math.max(1, rows - hy));
    stones.addRect(cell(rnd.nextInt(cols), y, 2 + rnd.nextInt(2)));
  }
  c
    ..drawPath(tufts, _fill(grass))
    ..drawPath(stones, _fill(const Color(0xFF3D2840)));
}

void _pixelMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final q = _pxCell(g);
  final cols = (g.w / q).ceil();
  // Nubes que avanzan de a un pixel.
  const shape = [
    '....####......',
    '..########.##.',
    '.#############',
    '##############',
  ];
  for (final (i, y) in [
    g.pick(full: 0.10, calm: 0.0, thumb: 0.34, land: 0.10),
    g.pick(full: 0.47, calm: 0.0, thumb: 0.52, land: 0.62),
    g.pick(full: 0.40, calm: 0.0, thumb: 0.18, land: 0.30),
  ].indexed) {
    final span = cols + 32;
    final x0 =
        ((t * (1.0 + i * 0.5) + i * span * 0.37 + 6) % span).floor() - 16;
    final p = Path();
    for (final (j, row) in shape.indexed) {
      for (var k = 0; k < row.length; k++) {
        if (row[k] == '#') {
          p.addRect(
            Rect.fromLTWH((x0 + k) * q, ((g.h * y / q).round() + j) * q, q, q),
          );
        }
      }
    }
    c.drawPath(p, _fill(const Color(0xFFB9A8E8), 0.40 - i * 0.08));
  }
}

// ── Club nocturno ──

void _clubStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, v = o.variant;
  c.drawRect(g.r, _fill(Colors.black));
  final floor = g.h * g.pick(full: 0.58, calm: 1.0, thumb: 0.86, land: 0.9);
  if (v != 2) {
    c
      ..save()
      ..translate(g.w / 2, floor)
      ..scale(g.w / g.u, 0.42);
    _BgPainter._glow(c, Offset.zero, g.u * 0.8, a, g.calm ? 0.10 : 0.16);
    c.restore();
  }
  if (v == 2 && !g.calm) {
    // Vacío: una sola línea de luz y su reflejo.
    c
      ..save()
      ..translate(g.focus.dx, floor)
      ..scale(1, 0.10);
    _BgPainter._glow(c, Offset.zero, g.u * 0.62, a, 0.5);
    c.restore();
    final r = Rect.fromCenter(
      center: Offset(g.focus.dx, floor),
      width: g.u * 1.1,
      height: g.px(1.6),
    );
    c.drawRect(
      r,
      _grad(
        r,
        [
          a.withValues(alpha: 0),
          _mix(a, Colors.white, 0.4),
          a.withValues(alpha: 0),
        ],
        from: Alignment.centerLeft,
        to: Alignment.centerRight,
      ),
    );
  }
}

void _clubMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final a = o.color, v = o.variant;
  if (v == 2) return;
  if (v == 1 && !g.calm) {
    // Dos abanicos de láser que se cruzan sobre humo.
    for (final side in const [0, 1]) {
      final from = Offset(side == 0 ? -g.u * 0.02 : g.w * 1.02, -g.u * 0.02);
      final turn = 0.16 * math.sin(t * 0.22 + side * 1.6);
      for (var i = 0; i < 7; i++) {
        final d = 0.38 + i * 0.155 + turn;
        final ang = side == 0 ? d : math.pi - d;
        final to = _polar(from, (g.w + g.h) * 0.8, ang);
        final r = Rect.fromCircle(center: from, radius: (g.w + g.h) * 0.62);
        final sh = RadialGradient(
          colors: [
            _mix(a, Colors.white, 0.4).withValues(alpha: 0.9),
            a.withValues(alpha: 0.38),
            a.withValues(alpha: 0),
          ],
          stops: const [0, 0.4, 1],
        ).createShader(r);
        c.drawLine(from, to, _line(a, g.px(1.3))..shader = sh);
        if (i < 6) {
          // Plano de humo entre dos rayos.
          final n = _polar(
            from,
            (g.w + g.h) * 0.8,
            side == 0 ? d + 0.155 : math.pi - d - 0.155,
          );
          c.drawPath(
            Path()..addPolygon([from, to, n], true),
            Paint()
              ..shader = RadialGradient(
                colors: [
                  a.withValues(alpha: i.isEven ? 0.16 : 0.07),
                  a.withValues(alpha: 0),
                ],
              ).createShader(r),
          );
        }
      }
    }
    return;
  }
  // Pared de LED: puntos en grilla con una onda de brillo que la cruza.
  final d =
      g.u /
      (g.thumb
          ? 14
          : g.u > 600
          ? 30
          : 21);
  final nx = (g.w / d).ceil(), ny = (g.h / d).ceil();
  final off = Offset((g.w - (nx - 1) * d) / 2, (g.h - (ny - 1) * d) / 2);
  const steps = 7;
  final pts = List.generate(steps, (_) => <Offset>[]);
  for (var j = 0; j < ny; j++) {
    final yk = j / ny;
    if (g.calm && yk < 0.84) continue;
    for (var i = 0; i < nx; i++) {
      final at = off + Offset(i * d, j * d);
      final x = i / nx;
      // Barras de ecualizador hechas de luz, sin escalones bruscos.
      final wave =
          0.5 +
          0.5 *
              math.sin(x * g.w / g.u * 5.2 + t * 0.32) *
              math.cos(x * g.w / g.u * 2.3 - t * 0.21);
      final floor = g.pick(full: 0.57, calm: 1.0, thumb: 0.98, land: 1.0);
      final tall = g.pick(full: 0.50, calm: 0.13, thumb: 0.8, land: 0.8);
      final up = (floor - yk) / tall;
      var z = up < 0
          ? 0.35 * (1 + up * 4).clamp(0.0, 1.0)
          : ((wave * 0.95 + 0.08 - up) * 3.2).clamp(0.0, 1.0) *
                (0.35 + 0.65 * up.clamp(0.0, 1.0));
      z = math.max(z, g.calm ? 0.0 : 0.17) * (g.full ? g.clear(at) : 1);
      final s = (z * (steps - 1)).round();
      if (s > 0) pts[s].add(at);
    }
  }
  for (var s = 1; s < steps; s++) {
    final k = s / (steps - 1);
    c.drawPoints(
      ui.PointMode.points,
      pts[s],
      _line(
        _mix(a, Colors.white, 0.25 * k),
        d * (0.14 + 0.36 * k),
        (g.calm ? 0.55 : 1) * (0.15 + 0.85 * k),
      ),
    );
  }
}

// ── Rock ──

void _rockStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, v = o.variant;
  _sky(c, g, [
    const Color(0xFF070505),
    _mix(const Color(0xFF0E0707), a, 0.05),
    _mix(const Color(0xFF1A0808), a, 0.12),
  ]);
  if (v == 1 && !g.calm) {
    _BgPainter._glow(
      c,
      Offset(g.w * 0.5, g.h * (g.land ? 0.9 : 0.56)),
      g.u * 0.9,
      a,
      0.34,
    );
    _truss(c, g);
    // El público, a contraluz.
    final base =
        g.h *
        (g.thumb
            ? 0.95
            : g.land
            ? 0.97
            : 0.60);
    for (var l = 0; l < 2; l++) {
      _crowd(
        c,
        g,
        base + g.u * 0.07 * l,
        g.u * (0.038 + 0.014 * l) * (g.thumb ? 1.7 : 1),
        l == 0
            ? _mix(const Color(0xFF1E0A0A), a, 0.14)
            : const Color(0xFF060303),
        5 + l,
      );
    }
    return;
  }
  if (v == 2) {
    // Pinceladas secas cruzadas sobre pared oscura.
    _BgPainter._glow(c, g.focus, g.u * 0.95, a, g.calm ? 0.10 : 0.26);
    if (!g.calm) {
      final flip = g.thumb ? 0.9 : 1.0;
      _brush(
        c,
        g.focus + Offset(0, g.u * 0.02),
        g.u * 1.25 * flip,
        g.u * 0.30,
        -0.62,
        a,
        0.62,
        3,
      );
      _brush(
        c,
        g.focus - Offset(0, g.u * 0.02),
        g.u * 1.25 * flip,
        g.u * 0.26,
        0.58,
        _mix(a, Colors.black, 0.35),
        0.62,
        8,
      );
    } else {
      _brush(
        c,
        Offset(g.w * 0.85, g.h * 0.99),
        g.u * 1.1,
        g.u * 0.16,
        -0.32,
        a,
        0.28,
        3,
      );
    }
    _paper(c, g, Colors.white, 0.10, 11);
    _vignette(c, g, Colors.black, 0.6);
    return;
  }
  c
    ..save()
    ..translate(g.w / 2, g.h)
    ..scale(g.w / g.u * 1.1, 1);
  _BgPainter._glow(c, Offset.zero, g.h * (g.calm ? 0.35 : 0.8), a, 0.42);
  c.restore();
}

/// Pincelada seca: muchas cerdas paralelas de largo distinto.
void _brush(
  Canvas c,
  Offset at,
  double len,
  double wide,
  double ang,
  Color color,
  double a,
  int seed,
) {
  final rnd = math.Random(seed);
  c
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(ang);
  const n = 46;
  for (var i = 0; i < n; i++) {
    final k = i / (n - 1) * 2 - 1;
    final y = k * wide / 2;
    final edge = 1 - 0.35 * k * k;
    final x0 = -len / 2 * edge * (0.86 + 0.14 * rnd.nextDouble());
    final x1 = len / 2 * edge * (0.55 + 0.45 * rnd.nextDouble());
    final dry = rnd.nextDouble() * k.abs();
    final bow = wide * 0.16;
    c.drawPath(
      Path()
        ..moveTo(x0, y + bow)
        ..quadraticBezierTo(0, y - bow, x1, y + bow * 0.7),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = wide / n * (0.7 + 0.9 * rnd.nextDouble())
        ..shader = LinearGradient(
          colors: [
            color.withValues(alpha: a),
            color.withValues(alpha: a * (1 - dry)),
            color.withValues(alpha: 0),
          ],
          stops: [0, 0.45 + 0.3 * rnd.nextDouble(), 1],
        ).createShader(Rect.fromLTRB(x0, -1, x1, 1)),
    );
  }
  c.restore();
}

/// Estructura de luces en lo alto.
void _truss(Canvas c, _Geo g) {
  final y = g.h * (g.land ? 0.05 : 0.035), d = g.u * 0.06;
  final p = Path()
    ..moveTo(0, y)
    ..lineTo(g.w, y)
    ..moveTo(0, y + d)
    ..lineTo(g.w, y + d);
  for (var x = 0.0, i = 0; x < g.w + d; x += d, i++) {
    p
      ..moveTo(x, i.isEven ? y : y + d)
      ..lineTo(x + d, i.isEven ? y + d : y);
  }
  c.drawPath(p, _line(const Color(0xFF3A2424), g.px(1.6)));
}

void _crowd(Canvas c, _Geo g, double base, double r, Color color, int seed) {
  final rnd = math.Random(seed);
  final p = Path()..addRect(Rect.fromLTRB(0, base + r * 1.6, g.w, g.h + 1));
  final arms = Path();
  for (var x = -r; x < g.w + r; x += r * (1.7 + 0.6 * rnd.nextDouble())) {
    final y = base + r * 0.9 * rnd.nextDouble();
    p
      ..addOval(
        Rect.fromCenter(center: Offset(x, y), width: r * 1.5, height: r * 1.9),
      )
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - r * 1.25, y + r * 0.95, r * 2.5, r * 4),
          Radius.circular(r * 0.9),
        ),
      );
    if (rnd.nextDouble() < 0.34) {
      final s = rnd.nextBool() ? 1 : -1;
      arms
        ..moveTo(x + s * r * 1.0, y + r * 1.6)
        ..quadraticBezierTo(
          x + s * r * 1.7,
          y - r * 0.4,
          x + s * r * (0.9 + 0.8 * rnd.nextDouble()),
          y - r * (1.8 + 1.2 * rnd.nextDouble()),
        );
    }
  }
  c
    ..drawPath(p, _fill(color))
    ..drawPath(arms, _line(color, r * 0.62));
}

void _rockMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final a = o.color, v = o.variant;
  if (v == 2) return;
  if (v == 1) {
    if (g.calm) return;
    // Focos con cono suave que barren despacio.
    final low =
        g.h *
        (g.thumb
            ? 0.95
            : g.land
            ? 0.97
            : 0.62);
    c
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, g.w, low));
    for (var i = 0; i < 5; i++) {
      final from = Offset(
        g.w * (0.08 + 0.21 * i),
        g.h * (g.land ? 0.11 : 0.055),
      );
      final ang =
          math.pi / 2 + (2 - i) * 0.16 + 0.22 * math.sin(t * 0.28 + i * 1.9);
      final len = low * 1.1;
      final col = i.isEven ? a : _mix(a, o.second, 0.7);
      for (final (w, al) in const [(0.17, 0.16), (0.10, 0.22), (0.04, 0.32)]) {
        c.drawPath(
          Path()..addPolygon([
            from,
            _polar(from, len, ang - w),
            _polar(from, len, ang + w),
          ], true),
          Paint()
            ..shader = RadialGradient(
              colors: [
                _mix(col, Colors.white, 0.3).withValues(alpha: al),
                col.withValues(alpha: 0),
              ],
            ).createShader(Rect.fromCircle(center: from, radius: len)),
        );
      }
      _mote(c, from, g.px(2.6), _mix(col, Colors.white, 0.7), 1);
    }
    c.restore();
    return;
  }
  _fire(
    c,
    g,
    t,
    _mix(a, const Color(0xFFFFC44D), 0.62),
    a,
    g.h * g.pick(full: 0.36, calm: 0.11, thumb: 0.58, land: 0.42),
  );
  if (g.calm) return;
  _drift(g, -t, g.count(16), (at, z, i, k) {
    final up = (1 - at.dy / g.h).clamp(0.0, 1.0);
    _mote(
      c,
      at,
      g.px(0.8 + 1.8 * z),
      const Color(0xFFFFB25A),
      0.85 * (1 - up) * k,
    );
  }, speed: 0.06);
}
