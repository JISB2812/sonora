part of '../player_skins.dart';

// Escenas de paisaje: cielo, agua, bosque y fuego.

// ── Anime ──

void _animeStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, v = o.variant;
  final sky = const [
    [Color(0xFF9CCBFA), Color(0xFFCFE2FF), Color(0xFFFFE3EF)],
    [Color(0xFF5B4BA8), Color(0xFFD9749B), Color(0xFFFFC38F)],
    [Color(0xFF120E38), Color(0xFF2A2068), Color(0xFF5A4498)],
  ][v];
  final hy = g.h * g.pick(full: 0.58, calm: 0.92, thumb: 0.78, land: 0.80);
  _sky(c, g, [...sky, sky.last], [0, hy / g.h * 0.55, hy / g.h, 1]);
  final u = g.u;
  final sun = Offset(g.w * 0.22, g.h * (g.thumb ? 0.24 : 0.12));
  if (v == 2) {
    _stars(c, g, g.count(80), bottom: 0.55, seed: 6);
    if (!g.calm) {
      _BgPainter._glow(c, sun, u * 0.4, const Color(0xFFCFC4FF), 0.45);
      c.drawCircle(
        sun,
        u * 0.075,
        _grad(Rect.fromCircle(center: sun, radius: u * 0.075), const [
          Color(0xFFFFFDF2),
          Color(0xFFE3DAFF),
        ]),
      );
    }
  } else if (v == 1) {
    final at = Offset(g.w * 0.44, hy - u * 0.30);
    _BgPainter._glow(c, at, u * 0.9, const Color(0xFFFFE3A8), 0.7);
    if (!g.calm) {
      c.drawCircle(at, u * 0.11, _fill(const Color(0xFFFFF6DC)));
    }
  } else {
    _BgPainter._glow(c, sun, u * 0.9, Colors.white, 0.65);
  }
  final (light, shade) = const [
    (Colors.white, Color(0xFFBBD2F5)),
    (Color(0xFFFFE2C9), Color(0xFFC06A9E)),
    (Color(0xFF8C7BD0), Color(0xFF35286F)),
  ][v];
  for (final (x, y, w, s) in const [
    (0.92, 0.80, 0.80, 3),
    (0.10, 0.96, 0.85, 6),
    (0.62, 1.00, 0.60, 9),
    (0.08, 0.46, 0.42, 2),
    (0.80, 0.30, 0.34, 7),
  ]) {
    if (g.calm && y < 0.7) continue;
    _cloud(
      c,
      Offset(g.w * x, hy * y),
      u * w * (g.calm ? 0.6 : 1),
      light,
      shade,
      0.96,
      s,
    );
  }
  // Lomas en tres planos, cada vez más cerca.
  final hills = const [
    [Color(0xFFB9D3EE), Color(0xFFA6D3C4), Color(0xFF86C49C)],
    [Color(0xFFA0649C), Color(0xFF7B4C8C), Color(0xFF553572)],
    [Color(0xFF3B2F78), Color(0xFF2A2160), Color(0xFF1B1546)],
  ][v];
  for (final (i, col) in hills.indexed) {
    final y = hy + u * (0.045 * i);
    final p = _hills(g, y, u * (0.05 - 0.008 * i), 2.2 + i * 1.1, i * 1.9 + 1);
    _body(
      c,
      p,
      _mix(col, Colors.white, v == 0 ? 0.22 : 0.10),
      i == 2
          ? _mix(col, const Color(0xFF3E6FA8), v == 0 ? 0.42 : 0.10)
          : _mix(col, sky.last, 0.35),
      Rect.fromLTRB(0, y - u * 0.05, g.w, i == 2 ? g.h : y + u * 0.35),
    );
  }
  if (g.calm) return;
  // Rama de cerezo que entra desde la esquina.
  final bark = const [
    Color(0xFF6B4650),
    Color(0xFF4A2742),
    Color(0xFF54407F),
  ][v];
  final petal = _mix(
    const [Color(0xFFFFB9D3), Color(0xFFFF9DB8), Color(0xFFD79BE0)][v],
    a,
    0.25,
  );
  final k = u * (g.thumb ? 1.15 : 0.95);
  Offset at(double x, double y) => Offset(g.w - x * k, y * k);
  Path limb(List<Offset> q) => Path()
    ..moveTo(q[0].dx, q[0].dy)
    ..cubicTo(q[1].dx, q[1].dy, q[2].dx, q[2].dy, q[3].dx, q[3].dy);
  final limbs = [
    (
      limb([at(-0.05, 0.05), at(0.12, 0.10), at(0.30, 0.04), at(0.60, 0.15)]),
      0.020,
    ),
    (
      limb([at(0.10, 0.085), at(0.16, 0.17), at(0.20, 0.24), at(0.32, 0.30)]),
      0.012,
    ),
    (
      limb([at(0.33, 0.08), at(0.40, 0.03), at(0.46, 0.02), at(0.54, -0.02)]),
      0.010,
    ),
    (
      limb([at(-0.04, 0.20), at(0.03, 0.26), at(0.06, 0.34), at(0.10, 0.44)]),
      0.012,
    ),
  ];
  for (final (p, w) in limbs) {
    c.drawPath(p, _line(bark, k * w));
  }
  final rnd = math.Random(11);
  for (final (p, _) in limbs) {
    final m = p.computeMetrics().first;
    for (var d = m.length * 0.22; d <= m.length; d += k * 0.040) {
      final q =
          m.getTangentForOffset(d)!.position +
          Offset(rnd.nextDouble() - 0.5, rnd.nextDouble() - 0.45) * k * 0.075;
      _blossom(
        c,
        q,
        k * (0.013 + 0.022 * rnd.nextDouble()),
        rnd.nextDouble() * 6,
        _mix(petal, Colors.white, 0.45 * rnd.nextDouble()),
      );
    }
  }
}

/// Flor de cinco pétalos con el centro más vivo.
void _blossom(Canvas c, Offset at, double r, double turn, Color color) {
  final p = Path();
  for (var i = 0; i < 5; i++) {
    final q = _polar(at, r * 0.55, turn + i * 2 * math.pi / 5);
    p.addOval(Rect.fromCircle(center: q, radius: r * 0.52));
  }
  final deep = HSLColor.fromColor(color);
  c
    ..drawPath(
      p,
      Paint()
        ..shader = RadialGradient(
          colors: [
            deep.withLightness((deep.lightness - 0.16).clamp(0, 1)).toColor(),
            color,
          ],
        ).createShader(Rect.fromCircle(center: at, radius: r)),
    )
    ..drawCircle(at, r * 0.16, _fill(const Color(0xFFFFE9A8)));
}

void _animeMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final base = _mix(const Color(0xFFFFB3D0), o.color, 0.3);
  _drift(
    g,
    t,
    g.count(15),
    (at, z, i, k) {
      final s = g.u * (0.011 + 0.014 * z);
      c
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(t * 0.35 + i * 1.9)
        // El pétalo gira de canto al caer.
        ..scale(1, 0.45 + 0.4 * math.sin(t * 0.6 + i).abs());
      c.drawPath(
        Path()
          ..moveTo(0, s)
          ..cubicTo(-s * 1.1, s * 0.3, -s * 0.8, -s, -s * 0.15, -s * 0.9)
          ..lineTo(0, -s * 0.62)
          ..lineTo(s * 0.15, -s * 0.9)
          ..cubicTo(s * 0.8, -s, s * 1.1, s * 0.3, 0, s),
        _fill(_mix(base, Colors.white, 0.3 * z), 0.9 * k),
      );
      c.restore();
    },
    speed: 0.045,
    sway: 0.06,
    seed: 3,
  );
}

// ── Océano ──

void _oceanoStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, v = o.variant, u = g.u;
  final water = const [
    [Color(0xFF3FA9D8), Color(0xFF0A5C94), Color(0xFF01223F)],
    [Color(0xFF5FD3C4), Color(0xFF127F80), Color(0xFF00363A)],
    [Color(0xFF1C3F74), Color(0xFF0B1F45), Color(0xFF000A1C)],
  ][v];
  _sky(c, g, water, [0, g.pick(full: 0.36, calm: 0.30, thumb: 0.45), 1]);
  _BgPainter._glow(
    c,
    Offset(g.w * 0.28, -u * 0.05),
    u * 0.95,
    v == 2 ? const Color(0xFFB9D2FF) : const Color(0xFFE4FFFB),
    v == 2 ? 0.32 : 0.5,
  );
  // Fondo marino: médanos y algas en capas.
  final deep = water.last;
  final base = g.h * g.pick(full: 0.90, calm: 0.95, thumb: 0.86, land: 0.88);
  final k = g.pick(full: 1.0, calm: 0.62, thumb: 1.0);
  for (var l = 0; l < 3; l++) {
    final col = _mix(_mix(water[1], a, 0.12), deep, 0.35 + l * 0.32);
    final y = base + u * 0.05 * l * k;
    _body(
      c,
      _hills(g, y, u * 0.045 * k, 1.9 + l * 0.8, l * 2.7 + 0.6),
      _mix(col, a, 0.10),
      _mix(col, Colors.black, 0.25),
      Rect.fromLTRB(0, y - u * 0.05, g.w, g.h),
    );
    if (l == 2) break;
    final rnd = math.Random(40 + l);
    final n = g.w / u * (l == 0 ? 9 : 7);
    for (var i = 0; i < n; i++) {
      // Grupos hacia los costados; el centro queda despejado.
      final e = math.pow(rnd.nextDouble(), 1.7) * 0.46;
      final x = g.w * (i.isEven ? e : 1 - e);
      _kelp(
        c,
        Offset(x, y + u * 0.06),
        u * (0.13 + 0.20 * rnd.nextDouble()) * k * (l == 0 ? 1.15 : 0.85),
        (rnd.nextDouble() - 0.5) * 0.6,
        _mix(col, v == 1 ? const Color(0xFF3FBF8A) : a, l == 0 ? 0.20 : 0.10),
      );
    }
  }
}

/// Alga: tallo ondulado con hojas alternadas.
void _kelp(Canvas c, Offset base, double h, double lean, Color color) {
  final p = Path(), stem = Path()..moveTo(base.dx, base.dy);
  Offset at(double k) =>
      base +
      Offset(h * (lean * k * k + 0.07 * math.sin(k * 6 + lean * 9)), -h * k);
  const n = 11;
  for (var i = 1; i <= n; i++) {
    final k = i / n, q = at(k);
    stem.lineTo(q.dx, q.dy);
    final l = h * 0.24 * math.sin(math.pi * (0.2 + 0.72 * k));
    _addLeaf(p, q, l, -math.pi / 2 + (i.isEven ? 0.75 : -0.75) + lean, 0.16);
  }
  _addLeaf(p, at(1), h * 0.14, -math.pi / 2 + lean, 0.18);
  c
    ..drawPath(stem, _line(color, math.max(0.6, h * 0.02)))
    ..drawPath(p, _fill(color));
}

void _oceanoMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final v = o.variant, u = g.u;
  final light = v == 2 ? const Color(0xFFA9C8FF) : const Color(0xFFE8FFFB);
  // Rayos que bajan desde la superficie.
  final from = Offset(g.w * 0.28, -u * 0.45);
  final len = (g.calm ? 0.75 : 1.0) * math.max(g.w, g.h) * 0.9;
  for (var i = 0; i < 6; i++) {
    final ang = 0.72 + i * 0.27 + 0.04 * math.sin(t * 0.16 + i * 2.1);
    final w = 0.035 + 0.03 * ((i * 5) % 3);
    final al =
        (v == 2 ? 0.10 : 0.17) *
        (g.calm ? 0.6 : 1) *
        (0.65 + 0.35 * math.sin(t * 0.22 + i * 1.7));
    c.drawPath(
      Path()..addPolygon([
        from,
        _polar(from, len, ang - w),
        _polar(from, len, ang + w),
      ], true),
      Paint()
        ..shader = RadialGradient(
          colors: [
            light.withValues(alpha: al),
            light.withValues(alpha: 0),
          ],
          stops: const [0.25, 1],
        ).createShader(Rect.fromCircle(center: from, radius: len)),
    );
  }
  // La superficie vista desde abajo: tres olas de luz.
  for (var l = 0; l < 3; l++) {
    final y = u * (g.thumb ? 0.05 : 0.02) + u * 0.035 * l;
    final p = Path()..moveTo(0, -2);
    for (var x = 0.0; x <= g.w + 6; x += math.max(2, g.w / 90)) {
      p.lineTo(
        x,
        y +
            u *
                0.018 *
                (math.sin(x / u * (6 + l * 2.3) + t * (0.35 + l * 0.12)) +
                    0.5 * math.sin(x / u * 13 - t * 0.3 + l * 2)),
      );
    }
    c.drawPath(
      p
        ..lineTo(g.w + 6, -2)
        ..close(),
      _fill(light, 0.15),
    );
  }
  if (g.calm) return;
  _drift(
    g,
    -t,
    g.count(20 * o.amount),
    (at, z, i, k) {
      _bubble(c, at, u * (0.006 + 0.030 * z), light, 0.75 * k);
    },
    speed: 0.05,
    sway: 0.02,
  );
}

/// Burbuja: borde fino, brillo arriba a la izquierda y reflejo abajo.
void _bubble(Canvas c, Offset at, double r, Color color, double a) {
  c.drawCircle(
    at,
    r,
    Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: a * 0.05),
          color.withValues(alpha: a * 0.12),
          color.withValues(alpha: a * 0.75),
        ],
        stops: const [0, 0.72, 1],
      ).createShader(Rect.fromCircle(center: at, radius: r)),
  );
  if (r < 2.5) return;
  c
    ..drawArc(
      Rect.fromCircle(center: at, radius: r * 0.70),
      math.pi * 1.08,
      0.85,
      false,
      _line(Colors.white, r * 0.15, a),
    )
    ..drawArc(
      Rect.fromCircle(center: at, radius: r * 0.76),
      0.35,
      0.6,
      false,
      _line(Colors.white, r * 0.07, a * 0.6),
    );
}

// ── Lámpara de lava ──

List<Color> _lavaColors(SkinOpts o) => o.variant == 0
    ? [
        o.color,
        _mix(o.color, o.second, 0.55),
        _mix(o.color, const Color(0xFFE0123C), 0.5),
      ]
    : [
        o.color,
        const Color(0xFFFF3D7F),
        const Color(0xFFB388FF),
        const Color(0xFF22C7A9),
      ];

void _lavaStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color;
  _sky(c, g, [
    const Color(0xFF160405),
    _mix(const Color(0xFF2B0808), a, 0.10),
    _mix(const Color(0xFF3A0B08), a, 0.28),
  ]);
  // La lamparita está abajo.
  c
    ..save()
    ..translate(g.w / 2, g.h * 1.02)
    ..scale(g.w / g.u, 1);
  _BgPainter._glow(c, Offset.zero, g.h * (g.calm ? 0.42 : 0.8), a, 0.45);
  c.restore();
}

/// Gota de cera: contorno que ondula y luz que viene de abajo.
void _wax(Canvas c, Offset at, double rx, double ry, double t, Color color) {
  final p = Path();
  const n = 28;
  final pts = [
    for (var i = 0; i < n; i++)
      () {
        final ang = i * 2 * math.pi / n;
        final k =
            1 +
            0.05 * math.sin(ang * 2 + t * 0.5) +
            0.035 * math.sin(ang * 3 - t * 0.37);
        return at + Offset(math.cos(ang) * rx * k, math.sin(ang) * ry * k);
      }(),
  ];
  // Curva cerrada que pasa por los puntos medios: sin quiebres.
  final s0 = (pts.last + pts.first) / 2;
  p.moveTo(s0.dx, s0.dy);
  for (var i = 0; i < n; i++) {
    final m = (pts[i] + pts[(i + 1) % n]) / 2;
    p.quadraticBezierTo(pts[i].dx, pts[i].dy, m.dx, m.dy);
  }
  final box = Rect.fromCenter(center: at, width: rx * 2.2, height: ry * 2.2);
  c.drawPath(
    p..close(),
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.15, 0.45),
        radius: 0.78,
        colors: [
          _mix(color, const Color(0xFFFFE3A0), 0.55),
          color,
          _mix(color, const Color(0xFFA0122A), 0.55),
        ],
        stops: const [0, 0.5, 1],
      ).createShader(box),
  );
}

void _lavaMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final cols = _lavaColors(o), u = g.u;
  // Más fluida = más rápida; cerca de 0 queda espesa.
  final f = t * o.amount * 0.55 + 3;
  // Charco de cera al pie, del que salen las gotas.
  void pool(double y, double amp, Color col) {
    final p = _under(
      g,
      (x) => y - u * amp * _noise(x / u * 2.6 + math.sin(f * 0.12), f * 0.05),
    );
    _body(
      c,
      p,
      _mix(col, const Color(0xFF3A0410), 0.35),
      _mix(col, const Color(0xFFFFE3A0), 0.40),
      Rect.fromLTRB(0, y - u * amp, g.w, g.h),
    );
  }

  if (g.calm) {
    pool(g.h - u * 0.09, 0.07, _mix(cols[1], const Color(0xFF3A0410), 0.3));
    pool(g.h - u * 0.045, 0.045, cols.first);
    return;
  }
  const spots = [
    (0.10, 0.150, 0.00),
    (0.90, 0.115, 2.10),
    (0.80, 0.175, 4.00),
    (0.20, 0.085, 3.20),
    (0.52, 0.095, 5.20),
    (0.95, 0.060, 1.10),
    (0.05, 0.055, 4.60),
  ];
  for (final (i, q) in spots.indexed) {
    final (x, r, ph) = q;
    final s = math.sin(f * (0.10 + 0.017 * i) + ph);
    // Se estira al pasar por el medio y se redondea en los extremos.
    final go = math.cos(f * (0.10 + 0.017 * i) + ph).abs();
    final rr = u * r * (g.thumb ? 0.95 : 1);
    _wax(
      c,
      Offset(
        g.w * x * (g.land && g.full ? 0.42 : 1) +
            u * 0.03 * math.sin(f * 0.21 + i),
        g.h * (0.46 + 0.40 * s),
      ),
      rr * (1.02 - 0.14 * go),
      rr * (1.02 + 0.30 * go),
      f + i * 2,
      cols[i % cols.length],
    );
  }
  pool(g.h - u * 0.06, 0.06, cols.first);
}

// ── Festival solar ──

void _solarStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, b = o.second, v = o.variant, u = g.u;
  final hy = g.h * g.pick(full: 0.56, calm: 0.90, thumb: 0.70, land: 0.74);
  final sky = const [
    [
      Color(0xFF2A123F),
      Color(0xFF8E2F5C),
      Color(0xFFF0704A),
      Color(0xFFFFC163),
    ],
    [
      Color(0xFF0E6E8C),
      Color(0xFF2BA6B0),
      Color(0xFFA7DDC0),
      Color(0xFFFFE3A0),
    ],
    [
      Color(0xFF0B0719),
      Color(0xFF1E1240),
      Color(0xFF4A2160),
      Color(0xFF8A3A6A),
    ],
  ][v];
  final q = hy / g.h;
  _sky(c, g, [...sky, sky.last], [0, q * 0.45, q * 0.84, q, 1]);
  final sun = Offset(
    g.w * (g.land && g.full ? 0.22 : 0.5),
    hy - u * g.pick(full: 0.02, calm: 0.0, thumb: 0.02),
  );
  if (v == 2) _stars(c, g, g.count(80), bottom: q * 0.8, seed: 9);
  final glow = v == 2 ? _mix(a, const Color(0xFFFF7AA8), 0.4) : a;
  _BgPainter._glow(
    c,
    sun,
    u * (g.calm ? 0.6 : 0.95),
    glow,
    0.6 * math.min(1.3, o.amount),
  );
  final sr = u * g.pick(full: 0.27, calm: 0.09, thumb: 0.25);
  if (!g.calm) {
    c.drawCircle(
      sun,
      sr,
      _grad(Rect.fromCircle(center: sun, radius: sr), [
        v == 2 ? const Color(0xFFFFF4DC) : const Color(0xFFFFF3C2),
        v == 2 ? const Color(0xFFFFB9A8) : _mix(a, Colors.white, 0.12),
      ]),
    );
  }
  // Costa lejana.
  final coast = _mix(sky[1], const Color(0xFF150D24), 0.45);
  _body(
    c,
    _under(g, (x) {
      final d = ((x - sun.dx).abs() / g.w * 1.7).clamp(0.0, 1.0);
      return hy + 1 - u * 0.10 * d * d * (1 + 0.35 * _noise(x / u * 5, 2));
    }),
    coast,
    _mix(coast, sky[2], 0.35),
    Rect.fromLTRB(0, hy - u * 0.12, g.w, hy),
  );
  // Mar.
  final sea = Rect.fromLTRB(0, hy, g.w, g.h);
  c.drawRect(
    sea,
    _grad(
      sea,
      [
        _mix(sky[2], b, 0.2),
        _mix(sky[1], const Color(0xFF150D24), 0.35),
        const Color(0xFF150D24),
      ],
      stops: const [0, 0.28, 0.8],
    ),
  );
  // Playa y palmeras en primer plano.
  const dark = Color(0xFF0D0717);
  final sand = g.h - u * g.pick(full: 0.05, calm: 0.02, thumb: 0.07);
  c.drawPath(_hills(g, sand, u * 0.03, 1.6, 3), _fill(dark));
  final tall = g.pick(
    full: g.h * 0.62,
    calm: u * 0.36,
    thumb: u * 0.80,
    land: u * 0.84,
  );
  final small = tall * 0.72;
  _palm(
    c,
    Offset(g.w - u * 0.07, g.h),
    tall,
    g.land || g.thumb ? -0.12 : -0.05,
    dark,
  );
  if (!g.calm) {
    if (!(g.land && g.full)) {
      _palm(c, Offset(u * 0.04, g.h), small, 0.10, dark);
    }
  }
}

void _solarMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final v = o.variant, u = g.u;
  final hy = g.h * g.pick(full: 0.56, calm: 0.90, thumb: 0.70, land: 0.74);
  final cx = g.w * (g.land && g.full ? 0.22 : 0.5);
  if (v != 2 && !g.calm) {
    // Rayos anchos que giran apenas.
    c
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, g.w, hy));
    final p = Path();
    final ctr = Offset(cx, hy), far = g.w + g.h;
    for (var i = 0; i < 18; i++) {
      final ang = t * 0.012 + i * math.pi / 9;
      p.addPolygon([
        ctr,
        _polar(ctr, far, ang - 0.055),
        _polar(ctr, far, ang + 0.055),
      ], true);
    }
    c
      ..drawPath(
        p,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFF0C0)
                  .withValues(alpha: (0.22 * o.amount).clamp(0, 0.5)),
              const Color(0x00FFF0C0),
            ],
          ).createShader(Rect.fromCircle(center: ctr, radius: g.u * 1.25)),
      )
      ..restore();
  }
  if (v == 2) _twinkle(c, g, t, 8, bottom: g.calm ? 0.14 : 0.4);
  // Reflejos sobre el agua: lentes finas que se ensanchan y encogen.
  for (var i = 0; i < 12; i++) {
    final k = i / 12;
    final y = hy + (g.h - hy) * (0.04 + 0.80 * k * k);
    final w =
        u * (0.24 + 0.10 * k) * (0.62 + 0.38 * math.sin(t * 0.55 + i * 1.9));
    final hh = u * (0.004 + 0.008 * k);
    c.drawOval(
      Rect.fromCenter(
        center: Offset(cx + u * 0.03 * math.sin(t * 0.3 + i * 2.3), y),
        width: w * 2,
        height: hh * 2,
      ),
      _fill(_mix(const Color(0xFFFFF0C0), o.color, k), 0.75 * (1 - k)),
    );
  }
}

// ── Gremio de cazadores ──

void _gremioStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, v = o.variant, u = g.u;
  final dusk = const [
    Color(0xFF173B73),
    Color(0xFF2C4463),
    Color(0xFF5A2228),
  ][v];
  final glow = v == 2 ? const Color(0xFFFF8A5C) : a;
  final base = g.h * g.pick(full: 0.58, calm: 0.95, thumb: 0.82, land: 0.84);
  _sky(
    c,
    g,
    [
      const Color(0xFF060B18),
      dusk,
      _mix(dusk, glow, 0.28),
      const Color(0xFF04060D),
    ],
    [0, base / g.h * 0.6, base / g.h, 1],
  );
  _stars(c, g, g.count(80), bottom: base / g.h * 0.7, seed: 14);
  final moon = g.pick(
    full: Offset(g.w * 0.5, g.h * 0.30),
    calm: Offset(g.w * 0.5, g.h),
    thumb: Offset(g.w * 0.66, g.h * 0.32),
    land: Offset(g.w * 0.22, g.h * 0.46),
  );
  _BgPainter._glow(
    c,
    moon,
    u * (g.calm ? 0.8 : 0.85),
    glow,
    g.calm ? 0.25 : 0.42,
  );
  if (!g.calm) {
    final r = u * g.pick(full: 0.40, calm: 0, thumb: 0.21, land: 0.37);
    c.drawCircle(
      moon,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.5),
          radius: 1.2,
          colors: [
            _mix(glow, Colors.white, 0.75),
            _mix(glow, Colors.white, 0.25),
            _mix(glow, dusk, 0.55),
          ],
          stops: const [0, 0.5, 1],
        ).createShader(Rect.fromCircle(center: moon, radius: r)),
    );
  }
  final k = g.calm ? 0.5 : 1.0;
  final mid = _mix(dusk, glow, 0.12);
  void ridge(double y, double amp, double f, double seed, double dark) {
    final col = _mix(mid, const Color(0xFF04060D), dark);
    _body(
      c,
      _peaks(g, y, amp, f, seed),
      col,
      _mix(col, _mix(dusk, glow, 0.35), 0.45 * (1 - dark)),
      Rect.fromLTRB(0, y - amp, g.w, y + amp * 0.3),
    );
  }

  ridge(base, u * 0.32 * k, 2.6, 0.9, 0.15);
  ridge(base + u * 0.05, u * 0.22 * k, 3.6, 3.7, 0.45);
  // Fortaleza del gremio con el portal encendido.
  if (!g.calm) {
    _castle(
      c,
      Offset(
        g.w *
            (g.land && g.full
                ? 0.40
                : g.thumb
                ? 0.30
                : 0.80),
        base + u * 0.09,
      ),
      u * (g.thumb ? 0.44 : 0.36),
      _mix(const Color(0xFF070C1A), dusk, 0.18),
      _mix(glow, Colors.white, 0.45),
    );
  }
  _body(
    c,
    _hills(g, base + u * 0.09, u * 0.035, 2.4, 5),
    const Color(0xFF070B17),
    const Color(0xFF04060D),
  );
  _pines(
    c,
    g,
    base + u * (g.calm ? 0.09 : 0.17),
    u * (g.thumb ? 0.13 : 0.09),
    const Color(0xFF020409),
    17,
  );
}

/// Castillo a contraluz: torres con techo cónico, muro y arco con luz.
void _castle(Canvas c, Offset at, double h, Color color, Color light) {
  final p = Path(), win = Path();
  void tower(double x, double w, double t) {
    final l = at.dx + x * h - w * h / 2, y = at.dy - t * h, ww = w * h;
    p
      ..addRect(Rect.fromLTRB(l, y, l + ww, at.dy + h * 0.2))
      ..addRect(Rect.fromLTWH(l - ww * 0.12, y, ww * 1.24, ww * 0.22))
      ..moveTo(l - ww * 0.2, y + 0.5)
      ..quadraticBezierTo(
        l + ww * 0.35,
        y - ww * 0.6,
        l + ww / 2,
        y - ww * 1.75,
      )
      ..quadraticBezierTo(l + ww * 0.65, y - ww * 0.6, l + ww * 1.2, y + 0.5)
      ..close();
    win.addRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(l + ww * 0.40, y + ww * 0.55, ww * 0.2, ww * 0.42),
        topLeft: Radius.circular(ww * 0.1),
        topRight: Radius.circular(ww * 0.1),
      ),
    );
  }

  tower(-0.36, 0.11, 0.40);
  tower(-0.17, 0.14, 0.60);
  tower(0.02, 0.17, 0.82);
  tower(0.21, 0.13, 0.52);
  tower(0.38, 0.10, 0.34);
  p.addRect(
    Rect.fromLTRB(
      at.dx - h * 0.40,
      at.dy - h * 0.24,
      at.dx + h * 0.42,
      at.dy + h * 0.2,
    ),
  );
  for (var x = -0.40; x < 0.42; x += 0.055) {
    p.addRect(
      Rect.fromLTWH(at.dx + x * h, at.dy - h * 0.27, h * 0.03, h * 0.04),
    );
  }
  final gate = Rect.fromLTWH(
    at.dx - h * 0.035,
    at.dy - h * 0.17,
    h * 0.11,
    h * 0.20,
  );
  c.drawPath(p, _fill(color));
  _BgPainter._glow(c, gate.center, h * 0.3, light, 0.6);
  c
    ..drawPath(win, _fill(light, 0.9))
    ..drawRRect(
      RRect.fromRectAndCorners(
        gate,
        topLeft: Radius.circular(h * 0.055),
        topRight: Radius.circular(h * 0.055),
      ),
      _fill(light),
    );
}

void _gremioMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final v = o.variant, u = g.u;
  final aura = v == 2 ? const Color(0xFFFF7043) : o.color;
  // Niebla baja que se desliza.
  final fog = v == 1 ? 0.30 : 0.15;
  final y = g.h * g.pick(full: 0.60, calm: 0.97, thumb: 0.84, land: 0.86);
  for (var i = 0; i < 4; i++) {
    final span = g.w + u * 1.6;
    final x =
        (i * span / 4 + t * u * 0.008 * (i.isEven ? 1 : 1.5)) % span - u * 0.8;
    c
      ..save()
      ..translate(x, y + u * 0.03 * (i % 3))
      ..scale(1, 0.20);
    _BgPainter._glow(
      c,
      Offset.zero,
      u * 0.75,
      _mix(aura, const Color(0xFFD6E2F5), 0.6),
      fog,
    );
    c.restore();
  }
  if (g.calm) return;
  _fire(
    c,
    g,
    t,
    v == 2 ? const Color(0xFFFFC27A) : _mix(aura, Colors.white, 0.35),
    v == 2 ? aura : o.second,
    g.h *
        g.pick(full: 0.14, calm: 0, thumb: 0.16, land: 0.18) *
        math.min(1.4, o.amount),
    0.6,
  );
  _drift(g, -t, g.count(13 * o.amount), (at, z, i, k) {
    _mote(
      c,
      at,
      g.px(0.8 + 2 * z),
      v == 2 ? const Color(0xFFFFAB66) : _mix(o.second, Colors.white, 0.35),
      0.75 * k,
    );
  }, speed: 0.03);
}

// ── Aero 2000 ──

void _aeroStill(Canvas c, _Geo g, SkinOpts o) {
  final v = o.variant, u = g.u, b = o.second;
  final hy = g.h * g.pick(full: 0.62, calm: 0.93, thumb: 0.76, land: 0.82);
  final sky = const [
    [Color(0xFF2F9BE0), Color(0xFF8FD3F4), Color(0xFFEFFBFF)],
    [Color(0xFF1FA8B8), Color(0xFF7FE0E6), Color(0xFFE0FBF6)],
    [Color(0xFF7FA9E8), Color(0xFFFFCFB0), Color(0xFFFFF3DC)],
  ][v];
  final soft = g.calm ? 0.35 : 0.0;
  _sky(
    c,
    g,
    [
      for (final q in sky) _mix(q, Colors.white, soft),
      _mix(sky.last, Colors.white, soft),
    ],
    [0, hy / g.h * 0.5, hy / g.h, 1],
  );
  // Cintas de luz, la firma de aquellos escritorios.
  for (final (i, al) in const [0.30, 0.20, 0.13].indexed) {
    final p = Path()
      ..moveTo(-u * 0.1, hy * (0.62 + i * 0.13))
      ..cubicTo(
        g.w * 0.35,
        hy * (0.18 + i * 0.10),
        g.w * 0.6,
        hy * (0.98 - i * 0.06),
        g.w + u * 0.1,
        hy * (0.28 + i * 0.14),
      )
      ..cubicTo(
        g.w * 0.62,
        hy * (1.10 - i * 0.04),
        g.w * 0.35,
        hy * (0.34 + i * 0.12),
        -u * 0.1,
        hy * (0.80 + i * 0.10),
      )
      ..close();
    c.drawPath(
      p,
      _grad(
        g.r,
        [
          Colors.white.withValues(alpha: al * 0.2),
          Colors.white.withValues(alpha: al * (g.calm ? 0.7 : 1.6)),
          Colors.white.withValues(alpha: al * 0.1),
        ],
        from: Alignment.centerLeft,
        to: Alignment.centerRight,
      ),
    );
  }
  if (v == 1) {
    // Pecera: arena clara y plantas acuáticas.
    final rnd = math.Random(4);
    for (var l = 0; l < 2; l++) {
      final y = g.h - u * (g.calm ? 0.02 : 0.05) * (2 - l);
      for (var i = 0; i < g.w / u * 9; i++) {
        final e = math.pow(rnd.nextDouble(), 1.5) * 0.48;
        _kelp(
          c,
          Offset(g.w * (i.isEven ? e : 1 - e), y + u * 0.04),
          u * (0.16 + 0.24 * rnd.nextDouble()) * (g.calm ? 0.5 : 1),
          (rnd.nextDouble() - 0.5) * 0.5,
          _mix(
            const Color(0xFF2FAE74),
            const Color(0xFF9BE58A),
            rnd.nextDouble(),
          ).withValues(alpha: l == 0 ? 0.55 : 0.95),
        );
      }
      _body(
        c,
        _hills(g, y, u * 0.02, 2.2, l * 3 + 1),
        const Color(0xFFFFF6DA),
        const Color(0xFFE8D3A0),
      );
    }
    return;
  }
  final cloud = v == 2 ? const Color(0xFFFFD9C9) : const Color(0xFFBFE3F7);
  for (final (x, y, w, s) in const [
    (0.14, 0.24, 0.52, 3),
    (0.92, 0.42, 0.62, 5),
    (0.30, 0.90, 0.66, 8),
    (0.98, 0.98, 0.50, 2),
  ]) {
    if (g.calm && y < 0.8) continue;
    _cloud(
      c,
      Offset(g.w * x, hy * y),
      u * w * (g.calm ? 0.6 : 1),
      Colors.white,
      cloud,
      0.95,
      s,
    );
  }
  // Pradera brillante: cada loma con su franja de luz.
  final green = _mix(const Color(0xFF6CCB4E), b, 0.4);
  for (final (i, q) in const [
    (0.0, 0.055, 1.5),
    (0.07, 0.05, 1.9),
    (0.16, 0.04, 2.3),
  ].indexed) {
    final (dy, amp, f) = q;
    final k = g.calm ? 0.45 : 1.0;
    final y = hy + u * dy * k;
    final p = _hills(g, y, u * amp * k, f, i * 2.4 + 0.5);
    final col = [
      _mix(green, const Color(0xFFCFF2C0), 0.45),
      _mix(green, const Color(0xFFB5E86A), 0.35),
      green,
    ][i];
    c
      ..drawPath(
        p,
        _grad(
          Rect.fromLTRB(0, y - u * amp, g.w, y + u * 0.30 * k),
          [
            _mix(col, Colors.white, 0.45),
            col,
            _mix(col, const Color(0xFF2E9A4A), 0.45),
          ],
          stops: const [0, 0.35, 1],
        ),
      )
      ..drawPath(p, _line(Colors.white, g.px(1), 0.6));
  }
}

void _aeroMotion(Canvas c, _Geo g, SkinOpts o, double t) => _drift(
  g,
  -t,
  g.count(13 * o.amount),
  (at, z, i, k) {
    _bubble(c, at, g.u * (0.010 + 0.045 * z), Colors.white, 0.95 * k);
  },
  speed: 0.035,
  sway: 0.03,
  seed: 8,
);

// ── Bosque acuarela ──

/// Mancha de acuarela: varias aguadas y el pigmento juntado en el borde.
void _washPath(Canvas c, Path p, Color color, double a, double edge) {
  c
    ..drawPath(p, _fill(color, a * 0.55))
    ..drawPath(p.shift(Offset(edge * 1.4, edge)), _fill(color, a * 0.22))
    ..drawPath(p, _line(_mix(color, Colors.black, 0.12), edge, a * 0.30));
}

/// Copa redondeada e irregular, pintada a mano.
Path _crown(Offset at, double r, double tall, int seed) {
  final p = Path();
  const n = 16;
  Offset q(int i) {
    final ang = i * 2 * math.pi / n;
    final k = 1 + 0.09 * _noise(ang * 2.2, seed);
    return at + Offset(math.cos(ang) * r * k, math.sin(ang) * r * tall * k);
  }

  final s = (q(n - 1) + q(0)) / 2;
  p.moveTo(s.dx, s.dy);
  for (var i = 0; i < n; i++) {
    final a = q(i), m = (a + q((i + 1) % n)) / 2;
    p.quadraticBezierTo(a.dx, a.dy, m.dx, m.dy);
  }
  return p..close();
}

void _bosqueStill(Canvas c, _Geo g, SkinOpts o) {
  final v = o.variant, u = g.u, a = o.color;
  final paper = const [
    [Color(0xFFF8F1DC), Color(0xFFEDEBCB)],
    [Color(0xFFE9ECE6), Color(0xFFD6DFD3)],
    [Color(0xFFD5D8EC), Color(0xFFEDE6D8)],
  ][v];
  _sky(c, g, paper);
  // Aguadas del cielo.
  final wash = const [
    [Color(0xFFF0C96A), Color(0xFFB9CF8C)],
    [Color(0xFF8FB0B4), Color(0xFFA9BFA8)],
    [Color(0xFF8E94C8), Color(0xFFB9A8CF)],
  ][v];
  for (final (i, q) in const [
    (0.20, 0.10, 0.55),
    (0.80, 0.24, 0.62),
    (0.45, 0.40, 0.70),
  ].indexed) {
    final (x, y, r) = q;
    _BgPainter._glow(
      c,
      Offset(g.w * x, g.h * y),
      u * r,
      wash[i % 2],
      g.calm ? 0.22 : 0.42,
    );
  }
  if (!g.calm && v != 1) {
    final disc = Offset(
      g.w * 0.78,
      g.h *
          (g.thumb
              ? 0.22
              : g.land
              ? 0.18
              : 0.115),
    );
    _washPath(
      c,
      _crown(disc, u * 0.095, 1, 3),
      v == 2 ? const Color(0xFFFFFBEA) : const Color(0xFFF2B84B),
      1.15,
      g.px(1.2),
    );
  }
  // Bosque en planos: niebla lejos, pigmento cerca.
  final near = _mix(
    v == 2 ? const Color(0xFF46558A) : const Color(0xFF5F8245),
    a,
    0.18,
  );
  final base = g.h * g.pick(full: 0.62, calm: 0.955, thumb: 0.80, land: 0.84);
  final k = g.pick(full: 1.0, calm: 0.40, thumb: 0.9, land: 0.9);
  for (var l = 0; l < 4; l++) {
    final rnd = math.Random(30 + l);
    final col = _mix(paper.last, near, 0.20 + l * 0.22);
    final y = base + u * 0.075 * l * k;
    final trunk = Path();
    var i = 0;
    for (var x = -u * 0.05; x < g.w + u * 0.1; i++) {
      final r = u * (0.055 + 0.055 * rnd.nextDouble()) * k * (1 + l * 0.12);
      final tall = 1.15 + 0.75 * rnd.nextDouble();
      final top = y - u * 0.10 * k - r * tall * 0.6;
      trunk
        ..moveTo(x, y + u * 0.1)
        ..quadraticBezierTo(x + r * 0.1, y - r * 0.4, x, top);
      _washPath(
        c,
        _crown(Offset(x, top), r, tall, i + l * 9),
        _mix(col, i % 3 == 0 ? o.second : col, 0.35),
        0.62 + 0.10 * l,
        g.px(1),
      );
      x += r * (1.25 + 0.7 * rnd.nextDouble());
    }
    c.drawPath(
      trunk,
      _line(_mix(col, const Color(0xFF5A4632), 0.35), g.px(1.6) * k, 0.55),
    );
    final ground = _hills(g, y + u * 0.045 * k, u * 0.018, 2.1, l + 2);
    _body(
      c,
      ground,
      col.withValues(alpha: 0.95),
      _mix(col, paper.last, 0.45),
      Rect.fromLTRB(0, y, g.w, y + u * 0.4 * k),
    );
  }
  _paper(c, g, const Color(0xFF6B5A30), g.calm ? 0.05 : 0.09, 2);
}

void _bosqueMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  if (o.variant == 1) {
    _rainfall(
      c,
      g,
      t * 0.7,
      g.count(55 * o.amount),
      const Color(0xFF5E7F86),
      0.32,
      slant: 0.05,
    );
    return;
  }
  final leaf = o.variant == 2 ? const Color(0xFF6B7FA3) : o.second;
  _drift(
    g,
    t,
    g.count(14 * o.amount),
    (at, z, i, k) {
      if (i % 3 == 0) {
        _mote(c, at, g.px(1 + 1.4 * z), const Color(0xFFD9A62E), 0.7 * k);
        return;
      }
      _leaf(
        c,
        at,
        g.u * (0.022 + 0.024 * z),
        0.9 * math.sin(t * 0.4 + i) + i,
        _fill(
          _mix(leaf, i.isEven ? const Color(0xFFD9A62E) : o.color, 0.3),
          0.8 * k,
        ),
      );
    },
    speed: 0.035,
    sway: 0.07,
  );
}

// ── Terrario ──

void _terrarioStill(Canvas c, _Geo g, SkinOpts o) {
  final a = o.color, u = g.u;
  _sky(
    c,
    g,
    [const Color(0xFF2B5A40), const Color(0xFF14301F), const Color(0xFF0A1710)],
    [0, g.pick(full: 0.45, calm: 0.35, thumb: 0.5), 1],
  );
  _BgPainter._glow(
    c,
    Offset(g.w * 0.3, -u * 0.05),
    math.max(g.w, g.h) * 0.62,
    const Color(0xFFE4F5B8),
    g.calm ? 0.22 : 0.42,
  );
  if (!g.calm) {
    // Invernadero al fondo: arcos y listones finos.
    final top = g.h * (g.thumb ? 0.12 : 0.05);
    final low = g.h * g.pick(full: 0.60, calm: 1.0, thumb: 0.86, land: 0.92);
    final frame = Path();
    final cx = g.w / 2, half = g.w * 0.56;
    for (final k in const [0.0, 0.34, 0.68, 1.0]) {
      for (final s in const [-1, 1]) {
        if (k == 0 && s == 1) continue;
        final x = cx + s * half * k;
        frame
          ..moveTo(x, low)
          ..lineTo(x, top + (g.h * 0.30) * (0.25 + 0.75 * k))
          ..quadraticBezierTo(x, top + g.h * 0.02, cx, top);
      }
    }
    for (final y in const [0.42, 0.68]) {
      frame
        ..moveTo(0, top + (low - top) * y)
        ..lineTo(g.w, top + (low - top) * y);
    }
    c.drawPath(
      frame,
      _grad(g.r, [
          const Color(0xFFD5E8B8).withValues(alpha: 0.34),
          const Color(0xFF9DB88A).withValues(alpha: 0.10),
        ])
        ..style = PaintingStyle.stroke
        ..strokeWidth = g.px(1.6),
    );
  }
  // Helechos en tres planos, abiertos en abanico desde los costados.
  final k = g.pick(full: 0.92, calm: 0.42, thumb: 0.82, land: 0.86);
  final rnd = math.Random(9);
  for (var l = 0; l < 3; l++) {
    final light = _mix(
      const [Color(0xFF2F6B4A), Color(0xFF3F8A52), Color(0xFF6BB463)][l],
      a,
      0.10 + 0.10 * l,
    );
    final dark = const [
      Color(0xFF12301F),
      Color(0xFF113522),
      Color(0xFF0E3A20),
    ][l];
    final fans = g.land
        ? const [0.0, 0.16, 0.34, 0.66, 0.84, 1.0]
        : const [0.0, 0.30, 0.72, 1.0];
    for (final fx in fans) {
      final at = Offset(
        g.w * fx + u * 0.05 * (rnd.nextDouble() - 0.5) + u * 0.05 * (l - 1),
        g.h + u * 0.03,
      );
      final mid = (fx - 0.5).abs() < 0.25 ? 0.62 : 1.0;
      for (var i = 0; i < 4; i++) {
        final dir = (i - 1.5) * 0.52 + (rnd.nextDouble() - 0.5) * 0.25;
        _fern(
          c,
          at,
          u * (0.62 - 0.12 * l) * k * mid * (0.75 + 0.35 * rnd.nextDouble()),
          -math.pi / 2 + dir,
          dir.sign * (0.25 + 0.25 * rnd.nextDouble()),
          light,
          dark,
        );
      }
    }
  }
  if (g.calm) return;
  // Enredadera que cuelga del marco.
  final vine = _mix(const Color(0xFF5EA35A), a, 0.3);
  for (final (x, len, s) in const [
    (0.04, 0.34, 1.0),
    (0.13, 0.20, 1.6),
    (0.90, 0.27, 2.2),
    (0.98, 0.40, 3.1),
  ]) {
    final h = (g.thumb ? 1.0 : 1.25) * u * len;
    final stem = Path()..moveTo(g.w * x, -2);
    final leaves = Path();
    for (var i = 1; i <= 12; i++) {
      final y = h * i / 12;
      final q = Offset(g.w * x + u * 0.018 * math.sin(i * 0.8 + s), y);
      stem.lineTo(q.dx, q.dy);
      _addLeaf(
        leaves,
        q,
        u * 0.05 * (1.15 - i / 20),
        i.isEven ? 0.5 : 2.6,
        0.34,
      );
    }
    c
      ..drawPath(stem, _line(const Color(0xFF2E5A36), g.px(1.2)))
      ..drawPath(
        leaves,
        _grad(Rect.fromLTWH(0, 0, g.w, h), [vine, const Color(0xFF2B6A3C)]),
      );
  }
}

void _terrarioMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final v = o.variant, u = g.u;
  if (v == 2) {
    final rnd = math.Random(3);
    for (var i = 0; i < g.count(16 * o.amount); i++) {
      final at = Offset(
        rnd.nextDouble() * g.w + u * 0.05 * math.sin(t * 0.25 + i),
        g.h * (0.12 + rnd.nextDouble() * 0.8) +
            u * 0.04 * math.cos(t * 0.3 + i * 2),
      );
      final z = (math.sin(t * 0.7 + i * 1.7) + 1) / 2 * g.clear(at);
      _BgPainter._glow(c, at, u * 0.05, const Color(0xFFF5E663), 0.6 * z);
      c.drawCircle(at, g.px(1.7), _fill(const Color(0xFFFDF6B2), z));
    }
    return;
  }
  if (v == 1) {
    _rainfall(
      c,
      g,
      t,
      g.count(55 * o.amount),
      const Color(0xFFCDEBDD),
      0.30,
      slant: 0.04,
    );
  }
  // Gotas sobre el vidrio, casi quietas.
  _drift(
    g,
    t,
    g.count(20 * o.amount),
    (at, z, i, k) {
      final r = u * (0.005 + 0.013 * z);
      final box = Rect.fromCenter(center: at, width: r * 1.8, height: r * 2.3);
      c
        ..drawOval(
          box,
          _grad(box, [
            Colors.white.withValues(alpha: 0.10 * k),
            Colors.white.withValues(alpha: 0.55 * k),
          ]),
        )
        ..drawCircle(
          at - Offset(r * 0.3, r * 0.5),
          r * 0.22,
          _fill(Colors.white, 0.9 * k),
        );
    },
    speed: v == 1 ? 0.035 : 0.008,
    sway: 0.002,
  );
}
