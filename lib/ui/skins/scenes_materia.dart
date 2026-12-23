part of '../player_skins.dart';

// Escenas de materiales: madera, papel, metal, tela y piedra.

// ── Tocadiscos ──

void _tocadiscosStill(Canvas c, _Geo g, SkinOpts o) {
  final v = o.variant, u = g.u;
  final (light, dark) = const [
    (Color(0xFF6E4224), Color(0xFF38200F)),
    (Color(0xFFB98A5B), Color(0xFF7E5632)),
    (Color(0xFF1E1D1F), Color(0xFF070707)),
  ][v];
  c.drawRect(
    g.r,
    _grad(
      g.r,
      [light, dark],
      from: Alignment.topLeft,
      to: Alignment.bottomRight,
    ),
  );
  if (v != 2) {
    _wood(
      c,
      g.r,
      u * (g.thumb ? 1.5 : 1),
      _mix(light, const Color(0xFFFFD9A0), 0.25),
      _mix(dark, Colors.black, 0.35),
      g.calm ? 0.22 : 0.42,
    );
  } else {
    // Laca: el reflejo ancho de una ventana.
    final p = Path()
      ..moveTo(-u * 0.1, g.h * 0.42)
      ..cubicTo(
        g.w * 0.3,
        g.h * 0.30,
        g.w * 0.6,
        g.h * 0.16,
        g.w * 0.95,
        -g.h * 0.05,
      )
      ..lineTo(g.w * 1.4, -g.h * 0.05)
      ..cubicTo(
        g.w * 0.9,
        g.h * 0.24,
        g.w * 0.4,
        g.h * 0.44,
        -u * 0.1,
        g.h * 0.62,
      )
      ..close();
    c.drawPath(
      p,
      _grad(
        g.r,
        [
          Colors.white.withValues(alpha: 0.02),
          Colors.white.withValues(alpha: g.calm ? 0.05 : 0.12),
          Colors.white.withValues(alpha: 0.02),
        ],
        from: Alignment.bottomLeft,
        to: Alignment.topRight,
      ),
    );
  }
  // Lámpara cálida arriba a la izquierda.
  _BgPainter._glow(
    c,
    Offset(g.w * 0.18, 0),
    math.max(g.w, g.h) * 0.62,
    const Color(0xFFFFD9A0),
    v == 2 ? 0.12 : 0.30,
  );
  if (g.thumb) {
    // Disco que asoma, con su brillo.
    _record(c, Offset(g.w * 0.60, g.h * 0.60), u * 0.52, o.color);
  } else if (!g.calm) {
    // Hueco del plato bajo la portada.
    final r = u * 0.47;
    _BgPainter._glow(
      c,
      g.focus + Offset(u * 0.02, u * 0.035),
      r * 1.2,
      Colors.black,
      0.45,
    );
    c.drawCircle(g.focus, r, _line(Colors.white, g.px(1), 0.10));
  }
  _vignette(c, g, Colors.black, g.calm ? 0.55 : 0.62);
}

/// Vinilo con surcos finos y dos abanicos de brillo.
void _record(Canvas c, Offset at, double r, Color label) {
  _BgPainter._glow(
    c,
    at + Offset(r * 0.05, r * 0.08),
    r * 1.2,
    Colors.black,
    0.8,
  );
  final box = Rect.fromCircle(center: at, radius: r);
  c.drawCircle(
    at,
    r,
    Paint()
      ..shader = const SweepGradient(
        colors: [
          Color(0xFF111113),
          Color(0xFF17171A),
          Color(0xFF111113),
          Color(0xFF55555C),
          Color(0xFF111113),
          Color(0xFF17171A),
          Color(0xFF111113),
          Color(0xFF45454C),
          Color(0xFF111113),
        ],
        stops: [0, 0.10, 0.30, 0.375, 0.45, 0.60, 0.80, 0.875, 1],
        transform: GradientRotation(math.pi / 2),
      ).createShader(box),
  );
  for (var k = 0.44; k < 0.97; k += 0.055) {
    c.drawCircle(at, r * k, _line(Colors.black, math.max(0.5, r * 0.008), 0.5));
  }
  c
    ..drawCircle(
      at,
      r * 0.34,
      _grad(box.deflate(r * 0.66), [
        _mix(label, Colors.white, 0.25),
        _mix(label, Colors.black, 0.18),
      ]),
    )
    ..drawCircle(
      at,
      r * 0.25,
      _line(Colors.black, math.max(0.5, r * 0.01), 0.3),
    )
    ..drawCircle(at, r * 0.035, _fill(const Color(0xFF1A1A1A)));
}

// ── Vinilo dorado ──

const _viniloWood = [
  (Color(0xFF7A5030), Color(0xFF4A2E1B)),
  (Color(0xFFCDA36E), Color(0xFFA3794A)),
  (Color(0xFF343336), Color(0xFF131314)),
];

void _viniloStill(Canvas c, _Geo g, SkinOpts o) {
  final u = g.u;
  const cream = Color(0xFFF7F1E3);
  _sky(c, g, const [Color(0xFFFBF6EA), cream, Color(0xFFF1E7D1)]);
  _BgPainter._glow(c, Offset(g.w * 0.15, 0), u * 1.1, Colors.white, 0.6);
  // Franjas de los 70: bajan por la derecha, doblan y siguen a la izquierda.
  const bands = [
    Color(0xFFE9B44C),
    Color(0xFFDD8A3C),
    Color(0xFFC25B34),
    Color(0xFF7E3B2A),
  ];
  final w = u * g.pick(full: 0.062, calm: 0.026, thumb: 0.075, land: 0.055);
  final soft = g.calm ? 0.40 : 0.0;
  if (g.calm) {
    // En la app: una esquina que dobla abajo a la derecha.
    for (final (i, col) in bands.indexed) {
      final d = u * 0.10 + i * w * 1.02;
      c.drawCircle(
        Offset(g.w, g.h - u * 0.02),
        u * 0.32 - d + w * 2,
        _line(_mix(col, cream, soft), w),
      );
    }
  } else {
    final y0 = g.h * g.pick(full: 0.50, calm: 0, thumb: 0.62, land: 0.80);
    final x0 = g.land && g.full ? g.w * 0.40 : g.w - u * 0.05;
    for (final (i, col) in bands.indexed) {
      final x = x0 - i * w * 1.0, y = y0 - i * w * 1.0;
      final r = u * 0.34 - i * w;
      c.drawPath(
        Path()
          ..moveTo(x, -u * 0.05)
          ..lineTo(x, y - r)
          ..arcToPoint(Offset(x - r, y), radius: Radius.circular(r))
          ..lineTo(-u * 0.05, y),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 1.02
          ..shader = LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [_mix(col, Colors.white, 0.16), col],
          ).createShader(Rect.fromLTRB(0, 0, x0, y0)),
      );
    }
  }
  if (g.thumb) {
    _record(c, Offset(g.w * 0.34, g.h * 0.36), u * 0.27, o.color);
  }
  // Repisa de madera con filete de bronce y su sombra en la pared.
  final (light, dark) = _viniloWood[o.variant];
  final top = g.h - u * g.pick(full: 0.085, calm: 0.03, thumb: 0.15);
  final shelf = Rect.fromLTRB(0, top, g.w, g.h);
  final shade = Rect.fromLTRB(0, top - u * 0.05, g.w, top);
  c
    ..drawRect(
      shade,
      _grad(shade, [dark.withValues(alpha: 0), dark.withValues(alpha: 0.22)]),
    )
    ..drawRect(shelf, _grad(shelf, [light, dark]));
  if (o.variant != 2) {
    _wood(
      c,
      shelf,
      u * 0.6,
      _mix(light, Colors.white, 0.2),
      _mix(dark, Colors.black, 0.3),
      0.5,
    );
  }
  final lip = Rect.fromLTWH(0, top, g.w, g.px(2.4));
  c.drawRect(
    lip,
    _grad(
      lip,
      const [Color(0xFFE9CF8C), Color(0xFFB08A3E), Color(0xFFE2C378)],
      from: Alignment.centerLeft,
      to: Alignment.centerRight,
    ),
  );
  _paper(c, g, const Color(0xFF8A6A3A), 0.06, 3);
}

void _viniloMotion(Canvas c, _Geo g, SkinOpts o, double t) =>
    _drift(g, -t, g.count(10), (at, z, i, k) {
      // Polvo en la luz de la lámpara.
      _mote(c, at, g.px(0.8 + 1.4 * z), o.second, 0.5 * k);
    }, speed: 0.015);

// ── Grunge zine ──

/// Borde de papel rasgado: devuelve la zona de abajo del corte.
Path _torn(_Geo g, double Function(double x) y, int seed, double rough) {
  final rnd = math.Random(seed);
  final p = Path()..moveTo(-2, g.h + 2);
  for (var x = -2.0; x < g.w + 6;) {
    p.lineTo(x, y(x) + g.u * rough * (rnd.nextDouble() - 0.5));
    x += g.u * (0.006 + 0.016 * rnd.nextDouble());
  }
  return p
    ..lineTo(g.w + 6, g.h + 2)
    ..close();
}

void _grungeStill(Canvas c, _Geo g, SkinOpts o) {
  final v = o.variant, u = g.u, k = o.amount;
  final paper = const [
    Color(0xFFEBE6D9),
    Color(0xFFD9C39C),
    Color(0xFFF3F1E8),
  ][v];
  _sky(c, g, [
    _mix(paper, Colors.white, 0.35),
    paper,
    _mix(paper, const Color(0xFF8C7F66), 0.10),
  ]);
  const ink = Color(0xFF1A1A1A);
  if (v == 2) {
    // Renglones de cuaderno.
    final p = Path();
    for (var y = u * 0.11; y < g.h; y += u * 0.066) {
      p
        ..moveTo(0, y)
        ..lineTo(g.w, y);
    }
    c
      ..drawPath(
        p,
        _line(const Color(0xFF7FA3C7), g.px(0.8), g.calm ? 0.16 : 0.38),
      )
      ..drawLine(
        Offset(u * 0.10, 0),
        Offset(u * 0.10, g.h),
        _line(const Color(0xFFC75B5B), g.px(1), g.calm ? 0.2 : 0.5),
      );
  } else if (v == 1) {
    // Canaletas del cartón.
    final p = Path();
    for (var x = 0.0; x < g.w; x += u * 0.028) {
      p
        ..moveTo(x, 0)
        ..lineTo(x, g.h);
    }
    c.drawPath(
      p,
      _line(const Color(0xFF7A5F35), g.px(1.6), g.calm ? 0.05 : 0.10),
    );
  }
  // Pliegues: una arista con luz de un lado y sombra del otro.
  for (final (vert, q) in const [(true, 0.5), (false, 0.36), (false, 0.72)]) {
    final at = (vert ? g.w : g.h) * q, d = u * 0.035;
    for (final s in const [-1, 1]) {
      final r = vert
          ? Rect.fromLTRB(s < 0 ? at - d : at, 0, s < 0 ? at : at + d, g.h)
          : Rect.fromLTRB(0, s < 0 ? at - d : at, g.w, s < 0 ? at : at + d);
      final col = s < 0 ? Colors.black : Colors.white;
      final on = col.withValues(
        alpha: (s < 0 ? 0.055 : 0.40) * (g.calm ? 0.45 : 1),
      );
      c.drawRect(
        r,
        _grad(
          r,
          s < 0
              ? [col.withValues(alpha: 0), on]
              : [on, col.withValues(alpha: 0)],
          from: vert ? Alignment.centerLeft : Alignment.topCenter,
          to: vert ? Alignment.centerRight : Alignment.bottomCenter,
        ),
      );
    }
  }
  void sheet(double Function(double x) y, int seed, Color col, Color low) {
    final body = _torn(g, y, seed, 0.012);
    final fiber = _torn(g, (x) => y(x) - u * 0.014, seed + 1, 0.016);
    c
      ..drawPath(
        fiber.shift(Offset(u * 0.004, -u * 0.012)),
        _fill(Colors.black, 0.10),
      )
      ..drawPath(fiber, _fill(const Color(0xFFFBF9F2)));
    _body(c, body, col, low);
  }

  if (g.calm) {
    sheet(
      (x) =>
          g.h -
          u * 0.05 -
          u * 0.05 * (x / g.w) +
          u * 0.012 * _noise(x / u * 6, 3),
      5,
      const Color(0xFF3A3734),
      ink,
    );
    _paper(c, g, ink, 0.07 * k, 4);
    return;
  }
  // Hojas rasgadas: recorte de color y fotocopia negra con su trama.
  final y1 = g.h * g.pick(full: 0.35, calm: 1, thumb: 0.62, land: 0.80);
  double cut1(double x) =>
      y1 + u * 0.20 * (x / g.w) + u * 0.02 * _noise(x / u * 5, 2);
  double cut2(double x) =>
      y1 + u * 0.26 - u * 0.22 * (x / g.w) + u * 0.02 * _noise(x / u * 6, 7);
  final kraft = _mix(o.second, paper, 0.25);
  sheet(cut1, 21, kraft, _mix(kraft, const Color(0xFF6B4A1E), 0.3));
  sheet(cut2, 33, const Color(0xFF2B2927), ink);
  c
    ..save()
    ..clipPath(_torn(g, cut2, 33, 0.012));
  _tone(c, g, _fill(paper, 0.5), (x, y) {
    final d = (y * g.h - cut2(x * g.w)) / u;
    return (0.62 - d * 1.5) * (0.25 + 0.75 * x);
  });
  c.restore();
  if (g.full) {
    // Otra hoja clara debajo: ahí van los títulos y los controles.
    sheet(
      (x) =>
          cut2(x) +
          u * (g.land ? 0.30 : 0.17) -
          u * 0.10 * (x / g.w) +
          u * 0.015 * _noise(x / u * 7, 4),
      47,
      _mix(paper, Colors.white, 0.25),
      paper,
    );
  }
  // Cinta de papel: borde dentado y luz pareja.
  void tape(Offset at, double ang, double len) {
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(ang);
    final w = u * 0.075;
    final p = Path()..moveTo(-len / 2, -w / 2);
    p.lineTo(len / 2, -w / 2);
    for (var i = 1; i <= 6; i++) {
      p.lineTo(len / 2 + (i.isOdd ? w * 0.09 : 0), -w / 2 + w * i / 6);
    }
    p.lineTo(-len / 2, w / 2);
    for (var i = 5; i >= 0; i--) {
      p.lineTo(-len / 2 - (i.isOdd ? w * 0.09 : 0), -w / 2 + w * i / 6);
    }
    c
      ..drawPath(
        p.shift(Offset(u * 0.004, u * 0.006)),
        _fill(Colors.black, 0.12),
      )
      ..drawPath(
        p,
        _grad(Rect.fromLTRB(-len / 2, -w / 2, len / 2, w / 2), [
          const Color(0xFFF2E3B6).withValues(alpha: 0.92),
          const Color(0xFFDCC58C).withValues(alpha: 0.88),
        ]),
      )
      ..restore();
  }

  tape(Offset(g.w * 0.93, u * 0.10), 0.72, u * 0.36);
  tape(Offset(g.w * 0.05, cut1(0) - u * 0.01), -0.55, u * 0.30);
  _paper(c, g, ink, 0.12 * k, 4);
}

// ── Cromo Y2K ──

const _chromeStops = [0.0, 0.10, 0.20, 0.30, 0.42, 0.52, 0.64, 0.75, 0.88, 1.0];

List<Color> _chrome(SkinOpts o) {
  final t = switch (o.variant) {
    1 => const Color(0xFF8F969E),
    2 => o.second,
    _ => _mix(const Color(0xFF7FA6D0), o.color, 0.15),
  };
  final deep = _mix(t, const Color(0xFF1C2F4A), 0.55);
  return [
    Colors.white,
    _mix(t, Colors.white, 0.65),
    deep,
    t,
    Colors.white,
    _mix(t, Colors.white, 0.75),
    _mix(t, deep, 0.6),
    _mix(t, Colors.white, 0.4),
    deep,
    Colors.white,
  ];
}

/// Aro de metal pulido: el reflejo gira con [turn].
void _ring(
  Canvas c,
  _Geo g,
  Offset at,
  double r,
  double w,
  SkinOpts o,
  double turn,
  double a,
) {
  final box = Rect.fromCircle(center: at, radius: r + w);
  Paint sweep(double rot, double sw, double al) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = sw
    ..shader = SweepGradient(
      colors: [for (final q in _chrome(o)) q.withValues(alpha: al)],
      stops: _chromeStops,
      transform: GradientRotation(rot),
    ).createShader(box);
  final deep = _mix(o.color, const Color(0xFF1C2F4A), 0.6);
  c
    ..drawCircle(
      at + Offset(w * 0.12, w * 0.28),
      r,
      _line(deep, w * 1.15, 0.10 * a),
    )
    ..drawCircle(at, r, sweep(turn, w, a))
    // Bisel interior con el reflejo corrido: da volumen de tubo.
    ..drawCircle(at, r, sweep(turn + math.pi * 0.86, w * 0.52, a))
    ..drawCircle(at, r + w * 0.06, _line(Colors.white, w * 0.10, 0.85 * a))
    ..drawCircle(at, r + w / 2, _line(deep, g.px(0.7), 0.35 * a))
    ..drawCircle(at, r - w / 2, _line(deep, g.px(0.7), 0.35 * a));
}

/// Gota de metal líquido.
void _mercury(Canvas c, Offset at, double r, SkinOpts o) {
  final q = _chrome(o);
  final box = Rect.fromCircle(center: at, radius: r);
  c
    ..drawOval(
      Rect.fromCenter(
        center: at + Offset(r * 0.1, r * 0.95),
        width: r * 1.7,
        height: r * 0.4,
      ),
      _fill(q[2], 0.12),
    )
    ..drawCircle(
      at,
      r,
      _grad(
        box,
        [Colors.white, q[1], q[2], q[3], Colors.white],
        stops: const [0, 0.34, 0.54, 0.62, 1],
      ),
    )
    ..drawOval(
      Rect.fromCenter(
        center: at - Offset(r * 0.28, r * 0.52),
        width: r * 0.7,
        height: r * 0.36,
      ),
      _fill(Colors.white, 0.95),
    );
}

void _y2kStill(Canvas c, _Geo g, SkinOpts o) {
  final u = g.u;
  _sky(
    c,
    g,
    const [
      [Color(0xFFF6FAFF), Color(0xFFDDEBF7), Color(0xFFBCD4EA)],
      [Color(0xFFF7F8FA), Color(0xFFDDE1E6), Color(0xFFB9C2CC)],
      [Color(0xFFE6F6FF), Color(0xFFE6E2FB), Color(0xFFF6DDF0)],
    ][o.variant],
  );
  _BgPainter._glow(c, Offset(g.w * 0.2, 0), u * 1.1, Colors.white, 0.8);
  if (g.calm) {
    _ring(
      c,
      g,
      Offset(g.w - u * 0.03, g.h - u * 0.02),
      u * 0.24,
      u * 0.055,
      o,
      0.8,
      0.5,
    );
    return;
  }
  // Cintas de metal líquido que cruzan detrás.
  final y = g.h * g.pick(full: 0.42, calm: 0, thumb: 0.76, land: 0.86);
  for (final (i, w) in const [0.085, 0.045].indexed) {
    final dy = u * 0.13 * i;
    final p = Path()
      ..moveTo(-u * 0.1, y + dy)
      ..cubicTo(
        g.w * 0.30,
        y - u * 0.26 + dy,
        g.w * 0.55,
        y + u * 0.20 + dy,
        g.w + u * 0.1,
        y - u * 0.12 + dy,
      )
      ..lineTo(g.w + u * 0.1, y - u * 0.12 + dy + u * w * 0.8)
      ..cubicTo(
        g.w * 0.55,
        y + u * (0.20 + w * 1.9) + dy,
        g.w * 0.30,
        y - u * (0.26 - w * 1.5) + dy,
        -u * 0.1,
        y + dy + u * w * 0.6,
      )
      ..close();
    c
      ..drawPath(p.shift(Offset(0, u * 0.02)), _fill(_chrome(o)[2], 0.10))
      ..drawPath(
        p,
        _grad(
          Rect.fromLTRB(0, y - u * 0.2, g.w, y + u * 0.3),
          _chrome(o),
          stops: _chromeStops,
          from: Alignment.centerLeft,
          to: Alignment.centerRight,
        ),
      )
      ..drawPath(p, _line(Colors.white, g.px(1), 0.8));
  }
  for (final (x, dy, r) in const [
    (0.10, 0.14, 0.036),
    (0.17, 0.215, 0.017),
    (0.90, -0.27, 0.026),
  ]) {
    _mercury(
      c,
      Offset(g.land && g.full ? g.w * x * 0.44 : g.w * x, y + u * dy),
      u * r,
      o,
    );
  }
}

void _y2kMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final u = g.u;
  final at = g.thumb
      ? Offset(g.w * 0.62, g.h * 0.36)
      : g.land
      ? g.focus
      : Offset(g.w * 0.80, g.h * 0.16);
  _ring(
    c,
    g,
    at,
    u * g.pick(full: 0.42, calm: 0, thumb: 0.34, land: 0.44),
    u * 0.075,
    o,
    0.8 + 0.5 * math.sin(t * 0.12),
    1,
  );
  for (final (i, q) in const [
    (0.12, 0.07, 0.045),
    (0.40, 0.52, 0.03),
    (0.93, 0.50, 0.035),
  ].indexed) {
    final (x, y, r) = q;
    final z = 0.55 + 0.45 * math.sin(t * 0.6 + i * 2.1);
    c.drawPath(
      _sparkle(
        Offset(g.w * (g.land && g.full ? x * 0.42 : x), g.h * y),
        u * r * z,
      ),
      _fill(Colors.white, 0.95),
    );
  }
}

// ── Zen ──

void _zenStill(Canvas c, _Geo g, SkinOpts o) {
  final v = o.variant, u = g.u;
  final wall = const [
    Color(0xFFF6F5F0),
    Color(0xFFE6ECE1),
    Color(0xFFF0E8DA),
  ][v];
  final sand = const [
    Color(0xFFE4DFD2),
    Color(0xFFCFD8C8),
    Color(0xFFE0D2B8),
  ][v];
  _sky(c, g, [_mix(wall, Colors.white, 0.6), wall, _mix(wall, sand, 0.4)]);
  final hy = g.h * g.pick(full: 0.62, calm: 0.90, thumb: 0.60, land: 0.72);
  if (!g.calm) {
    // Sol pálido detrás de la portada.
    final at = g.thumb ? Offset(g.w * 0.34, g.h * 0.32) : g.focus;
    final r = u * g.pick(full: 0.46, calm: 0, thumb: 0.22);
    final box = Rect.fromCircle(center: at, radius: r);
    c.drawCircle(
      at,
      r,
      _grad(box, [
        _mix(wall, o.color, g.thumb ? 0.42 : 0.20),
        _mix(wall, o.color, g.thumb ? 0.16 : 0.05),
      ]),
    );
    // Lomas de niebla.
    for (var l = 0; l < 2; l++) {
      _body(
        c,
        _hills(g, hy - u * (0.06 - 0.035 * l), u * 0.05, 1.7 + l, l * 2 + 1.4),
        _mix(wall, o.color, 0.13 + 0.07 * l),
        _mix(wall, sand, 0.5),
        Rect.fromLTRB(0, hy - u * 0.12, g.w, hy + u * 0.05),
      );
    }
  }
  // Jardín de arena.
  final area = Rect.fromLTRB(0, hy, g.w, g.h);
  c.drawRect(area, _grad(area, [_mix(wall, sand, 0.6), sand]));
  final stone = Offset(
    g.w * (g.calm ? 0.88 : 0.74),
    g.h - (g.h - hy) * g.pick(full: 0.22, calm: 0.28, thumb: 0.42, land: 0.36),
  );
  final small = Offset(
    g.w * 0.20,
    g.h - (g.h - hy) * (g.land || g.thumb ? 0.18 : 0.10),
  );
  final rx = u * g.pick(full: 0.085, calm: 0.05, thumb: 0.12);
  const flat = 0.42;
  final lo = _mix(sand, const Color(0xFF6B6257), 0.42),
      hi = _mix(sand, Colors.white, 0.75);
  final gap = u * g.pick(full: 0.021, calm: 0.015, thumb: 0.034);
  final rings = g.pick(full: 6, calm: 4, thumb: 4);
  void groove(Path p) {
    c
      ..drawPath(p, _line(lo, g.px(1), g.calm ? 0.45 : 0.65))
      ..drawPath(p.shift(Offset(0, g.px(1.2))), _line(hi, g.px(1), 0.8));
  }

  final spots = [(stone, rx, rings), if (!g.calm) (small, rx * 0.6, rings - 2)];
  final hole = Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(area);
  for (final (at, r, n) in spots) {
    hole.addOval(
      Rect.fromCenter(
        center: at,
        width: 2 * (r + gap * (n + 0.6)),
        height: 2 * (r + gap * (n + 0.6)) * flat,
      ),
    );
  }
  c
    ..save()
    ..clipPath(hole);
  final lines = Path();
  for (var y = hy + gap * 0.6, d = gap * 0.55; y < g.h + gap; y += d) {
    d = math.min(gap * 1.1, d * 1.06);
    for (var x = 0.0; x <= g.w + 6; x += math.max(3, g.w / 90)) {
      final yy = y + u * 0.006 * math.sin(x / u * 5 + y / u * 3);
      x == 0 ? lines.moveTo(x, yy) : lines.lineTo(x, yy);
    }
  }
  groove(lines);
  c.restore();
  for (final (at, r, n) in spots) {
    final p = Path();
    for (var i = 1; i <= n; i++) {
      p.addOval(
        Rect.fromCenter(
          center: at,
          width: 2 * (r + gap * i),
          height: 2 * (r + gap * i) * flat,
        ),
      );
    }
    c
      ..save()
      ..clipRect(area);
    groove(p);
    c.restore();
    _stone(c, at, r);
  }
  _paper(c, g, const Color(0xFF6B6257), 0.05, 6);
}

/// Piedra de río: luz desde arriba a la izquierda y sombra apoyada.
void _stone(Canvas c, Offset at, double r) {
  c
    ..save()
    ..translate(at.dx + r * 0.25, at.dy + r * 0.16)
    ..scale(1, 0.38);
  _BgPainter._glow(c, Offset.zero, r * 1.35, const Color(0xFF3B362E), 0.6);
  c.restore();
  final p = Path()
    ..moveTo(at.dx - r, at.dy + r * 0.08)
    ..cubicTo(
      at.dx - r * 1.02,
      at.dy - r * 0.55,
      at.dx - r * 0.35,
      at.dy - r * 0.86,
      at.dx + r * 0.1,
      at.dy - r * 0.80,
    )
    ..cubicTo(
      at.dx + r * 0.75,
      at.dy - r * 0.72,
      at.dx + r * 1.08,
      at.dy - r * 0.2,
      at.dx + r * 0.95,
      at.dy + r * 0.12,
    )
    ..cubicTo(
      at.dx + r * 0.8,
      at.dy + r * 0.42,
      at.dx - r * 0.85,
      at.dy + r * 0.46,
      at.dx - r,
      at.dy + r * 0.08,
    );
  c.drawPath(
    p,
    Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.45, -0.65),
        radius: 1.15,
        colors: [Color(0xFFB9B5AA), Color(0xFF8A867B), Color(0xFF57534B)],
        stops: [0, 0.45, 1],
      ).createShader(p.getBounds()),
  );
}

void _zenMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  // Sombra de bambú en la pared, que se mece.
  final u = g.u, p = Path(), stem = Path();
  for (final (i, q) in const [
    (0.02, 0.02, 0.75),
    (0.10, -0.02, 1.05),
    (-0.03, 0.16, 0.35),
  ].indexed) {
    final (x, y, dir) = q;
    final from = Offset(g.w * (1 - x), g.h * y);
    final sway = 0.05 * math.sin(t * 0.35 + i);
    final ang = math.pi - dir + sway;
    final tip = _polar(from, u * 0.46, ang);
    stem
      ..moveTo(from.dx, from.dy)
      ..lineTo(tip.dx, tip.dy);
    for (var k = 2; k <= 8; k++) {
      final at = _polar(from, u * 0.46 * k / 8, ang);
      final s = 0.06 * math.sin(t * 0.5 + k + i * 2);
      _addLeaf(p, at, u * 0.13, ang - 0.55 + s, 0.11);
      _addLeaf(p, at, u * 0.12, ang + 0.5 + s, 0.11);
    }
  }
  c
    ..drawPath(p, _fill(o.color, g.thumb ? 0.34 : 0.15))
    ..drawPath(stem, _line(o.color, g.px(1.4), g.thumb ? 0.34 : 0.15));
}

// ── Minimal ──

void _minimalStill(Canvas c, _Geo g, SkinOpts o) {
  final u = g.u, white = o.variant == 1;
  final paper = white ? Colors.white : const Color(0xFFF4F1EA);
  final shade = white ? const Color(0xFFF1F2F4) : const Color(0xFFE9E4D9);
  c.drawRect(
    g.r,
    _grad(
      g.r,
      [_mix(paper, Colors.white, 0.6), paper, shade],
      from: Alignment.topLeft,
      to: Alignment.bottomRight,
      stops: const [0, 0.5, 1],
    ),
  );
  // Un solo gesto: un disco tono sobre tono con luz de costado.
  final at = g.pick(
    full: Offset(g.w * 0.86, g.h * 0.50),
    calm: Offset(g.w * 0.94, g.h * 1.0),
    thumb: Offset(g.w * 0.64, g.h * 0.62),
    land: Offset(g.w * 0.36, g.h * 0.86),
  );
  final r = u * g.pick(full: 0.44, calm: 0.30, thumb: 0.34);
  final box = Rect.fromCircle(center: at, radius: r);
  c.drawCircle(
    at,
    r,
    _grad(
      box,
      [
        _mix(shade, const Color(0xFFCFC7B6), white ? 0.12 : 0.40),
        _mix(paper, shade, 0.4),
      ],
      from: Alignment.topLeft,
      to: Alignment.bottomRight,
    ),
  );
  if (g.calm) return;
  final dot = _polar(at, r, math.pi * 1.2);
  c.drawCircle(dot, u * (g.thumb ? 0.06 : 0.022), _fill(o.color));
}

// ── Sinfonía imperial ──

/// Paño de terciopelo que cae en pliegues desde [x0] hasta [edge].
void _drape(
  Canvas c,
  double x0,
  double Function(double j) edge,
  double y0,
  double y1,
  int folds,
  Color dark,
  Color mid,
  Color light,
) => _mesh(
  c,
  folds * 8,
  14,
  (i, j) => Offset(x0 + (edge(j) - x0) * i, y0 + (y1 - y0) * j),
  (i, j) {
    final s = math.sin(
      i * folds * 2 * math.pi + 0.9 * math.sin(j * 2.4 + i * 3),
    );
    final k = 0.5 + 0.5 * s;
    final col = k < 0.62
        ? _mix(dark, mid, k / 0.62)
        : _mix(mid, light, (k - 0.62) / 0.38 * 0.8);
    return _mix(col, dark, 0.45 * j);
  },
);

void _sinfoniaStill(Canvas c, _Geo g, SkinOpts o) {
  final v = o.variant, u = g.u, b = o.second;
  final gold = o.skin.fx.ink!;
  final (dark, mid, light) = const [
    (Color(0xFF060D1C), Color(0xFF14305F), Color(0xFF3F68AE)),
    (Color(0xFF16040A), Color(0xFF5A1224), Color(0xFFA83A4E)),
    (Color(0xFF09090B), Color(0xFF1D1D22), Color(0xFF3A3A42)),
  ][v];
  _sky(c, g, [_mix(dark, mid, 0.55), _mix(dark, mid, 0.25), dark]);
  if (v == 2) {
    // Mármol negro: vetas doradas que se ramifican.
    final rnd = math.Random(23);
    void vein(Offset at, double dir, double len, double w, int depth) {
      final p = Path()..moveTo(at.dx, at.dy);
      var q = at, d = dir;
      const n = 16;
      for (var i = 0; i < n; i++) {
        d += (rnd.nextDouble() - 0.5) * 0.55 + (dir - d) * 0.25;
        final m = _polar(q, len / n / 2, d + (rnd.nextDouble() - 0.5) * 0.4);
        q = _polar(q, len / n, d);
        p.quadraticBezierTo(m.dx, m.dy, q.dx, q.dy);
        if (depth > 0 && rnd.nextDouble() < 0.16) {
          vein(
            q,
            d + (rnd.nextBool() ? 0.7 : -0.7),
            len * 0.38,
            w * 0.55,
            depth - 1,
          );
        }
      }
      final al = g.calm ? 0.22 : 0.6;
      c
        ..drawPath(p, _line(gold, g.px(w * 5), 0.05 * al))
        ..drawPath(p, _line(depth == 2 ? b : gold, g.px(w), al));
    }

    final far = math.max(g.w, g.h);
    _BgPainter._glow(
      c,
      Offset(g.w * 0.2, g.h * 0.1),
      far * 0.6,
      const Color(0xFF55555F),
      0.35,
    );
    vein(Offset(-u * 0.05, g.h * 0.10), 0.62, far * 0.95, 1.5, 2);
    vein(Offset(g.w * 1.02, g.h * 0.30), 2.45, far * 0.8, 1.1, 2);
    vein(Offset(-u * 0.02, g.h * 0.66), 0.35, far * 0.7, 0.8, 1);
    _vignette(c, g, Colors.black, 0.5);
    return;
  }
  if (g.calm) {
    // Telón cerrado, casi en penumbra: pliegues muy suaves.
    final folds = (g.w / u * 9).round();
    _drape(
      c,
      0,
      (_) => g.w,
      0,
      g.h,
      folds,
      _mix(dark, mid, 0.25),
      _mix(dark, mid, 0.42),
      _mix(dark, mid, 0.62),
    );
    final r = Rect.fromLTRB(0, g.h - u * 0.5, g.w, g.h);
    c
      ..drawRect(
        g.r,
        _grad(g.r, [
          Colors.transparent,
          dark.withValues(alpha: 0.55),
          Colors.transparent,
        ]),
      )
      ..drawRect(
        r,
        _grad(r, [gold.withValues(alpha: 0), gold.withValues(alpha: 0.10)]),
      );
    return;
  }
  // Luz de escenario y piso lustrado.
  final stage = g.h * g.pick(full: 0.62, calm: 1, thumb: 0.84, land: 0.88);
  final cx = g.land && g.full ? g.w * 0.22 : g.w / 2;
  _BgPainter._glow(
    c,
    Offset(cx, stage * 0.42),
    u * 0.85,
    _mix(gold, b, 0.4),
    0.42,
  );
  final floor = Rect.fromLTRB(0, stage, g.w, g.h);
  c.drawRect(
    floor,
    _grad(floor, [_mix(const Color(0xFF3A2410), gold, 0.16), dark]),
  );
  c
    ..save()
    ..translate(cx, stage + u * 0.05)
    ..scale(1, 0.16);
  _BgPainter._glow(c, Offset.zero, u * 0.5, b, 0.5);
  c.restore();
  // Telones recogidos a los lados.
  final wide = g.pick(
    full: 0.36 * g.w,
    calm: 0,
    thumb: 0.40 * g.w,
    land: 0.13 * g.w,
  );
  double edge(double j) {
    const tie = 0.62;
    final k = j < tie
        ? 1 - 0.68 * math.sin(j / tie * math.pi / 2)
        : 0.32 + 0.16 * math.sin((j - tie) / (1 - tie) * math.pi / 2);
    return wide * k;
  }

  final bottom = stage + (g.h - stage) * 0.10;
  for (final right in const [false, true]) {
    double x(double q) => right ? g.w - q : q;
    _drape(c, x(-u * 0.02), (j) => x(edge(j)), 0, bottom, 5, dark, mid, light);
    final trim = Path()..moveTo(x(edge(0)), 0);
    for (var j = 1; j <= 24; j++) {
      trim.lineTo(x(edge(j / 24)), bottom * j / 24);
    }
    c
      ..drawPath(trim, _line(gold, g.px(3.2)))
      ..drawPath(trim, _line(b, g.px(1)));
    // Alzapaño dorado.
    final ty = bottom * 0.62, tw = edge(0.62);
    c
      ..drawLine(
        Offset(x(-2), ty - u * 0.012),
        Offset(x(tw), ty),
        _line(gold, g.px(5)),
      )
      ..drawLine(
        Offset(x(-2), ty - u * 0.016),
        Offset(x(tw), ty - u * 0.004),
        _line(b, g.px(1.4)),
      );
  }
  // Cenefa con ondas y fleco de oro.
  final n = g.land && g.full ? 6 : 3;
  final sw = g.w / n,
      vh = u * g.pick(full: 0.17, calm: 0, thumb: 0.20, land: 0.13);
  for (var i = 0; i < n; i++) {
    double dip(double k) => vh * (0.42 + 0.58 * math.sin(math.pi * k));
    _mesh(c, 18, 16, (k, j) => Offset(sw * (i + k), dip(k) * j), (k, j) {
      final s =
          0.5 + 0.5 * math.sin(j * 5 * math.pi + math.cos((k - 0.5) * 2) * 2);
      final col = _mix(dark, mid, 0.25 + 0.75 * s);
      return _mix(col, light, 0.30 * s * math.sin(math.pi * k));
    });
    final p = Path()..moveTo(sw * i, dip(0));
    for (var k = 1; k <= 18; k++) {
      p.lineTo(sw * (i + k / 18), dip(k / 18));
    }
    c
      ..drawPath(p, _line(gold, g.px(4)))
      ..drawPath(p.shift(Offset(0, -g.px(1))), _line(b, g.px(1)));
  }
}

void _sinfoniaMotion(Canvas c, _Geo g, SkinOpts o, double t) => _drift(
  g,
  t,
  g.count(14),
  (at, z, i, k) {
    // Polvo dorado en el haz de luz.
    final s = 0.4 + 0.6 * math.sin(t * 0.5 + i).abs();
    _mote(c, at, g.px(0.8 + 1.3 * z), o.second, 0.6 * s * k);
  },
  speed: 0.010,
  seed: 6,
);

// ── Bauhaus ──

void _bauhausStill(Canvas c, _Geo g, SkinOpts o) {
  final v = o.variant, u = g.u;
  const paper = Color(0xFFF3EEE1), ink = Color(0xFF1B1B1B);
  const red = Color(0xFFD8352A), blue = Color(0xFF1F4E9E);
  const yellow = Color(0xFFF2B705);
  c.drawRect(g.r, _grad(g.r, const [Color(0xFFF8F4EA), paper]));
  if (g.calm) {
    // Un solo acorde al pie: cuarto de círculo, barra y punto.
    final r = u * 0.24;
    c
      ..drawCircle(Offset(g.w, g.h), r, _fill(yellow, 0.85))
      ..drawRect(
        Rect.fromLTWH(0, g.h - u * 0.022, g.w - r, u * 0.022),
        _fill(ink, 0.85),
      )
      ..drawCircle(
        Offset(u * 0.07, g.h - u * 0.022 - u * 0.045),
        u * 0.045,
        _fill(red, 0.85),
      );
    return;
  }
  // Módulo: toda medida es múltiplo de un octavo del lado corto.
  final m = u / 8;
  if (v == 1) {
    final p = Path();
    for (var x = m / 2; x < g.w; x += m) {
      p
        ..moveTo(x, 0)
        ..lineTo(x, g.h);
    }
    for (var y = m / 2; y < g.h; y += m) {
      p
        ..moveTo(0, y)
        ..lineTo(g.w, y);
    }
    c.drawPath(p, _line(ink, g.px(0.7), 0.14));
  }
  final low =
      g.h * g.pick(full: 0.54, calm: 1, thumb: 1.0, land: 1.0) -
      (g.land && g.full ? m : 0);
  final right = g.land && g.full ? g.w * 0.40 : g.w;
  if (v == 2) {
    c
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, right, low))
      ..translate(right / 2, low / 2)
      ..rotate(-math.pi / 4);
    final far = g.w + g.h;
    for (final (y, bh, col) in const [
      (-3.6, 1.1, red),
      (-2.2, 0.26, ink),
      (2.0, 1.5, blue),
      (3.8, 0.4, yellow),
    ]) {
      c.drawRect(
        Rect.fromLTWH(-far, m * y * (g.thumb ? 0.8 : 1), far * 2, m * bh),
        _fill(col),
      );
    }
    c.restore();
  } else {
    // Gran círculo, su arco concéntrico, semicírculo y triángulo.
    final sun = Offset(right - m * 1.4, m * (g.thumb ? 2.0 : 2.4));
    c
      ..drawCircle(sun, m * 2.4, _fill(yellow))
      ..drawCircle(sun, m * 3.0, _line(ink, g.px(1.6)));
    final rr = m * (g.land && g.full ? 1.4 : 1.9);
    final half = Offset(0, low - rr - m * 0.5);
    c
      ..drawArc(
        Rect.fromCircle(center: half, radius: rr),
        -math.pi / 2,
        math.pi,
        true,
        _fill(red),
      )
      ..drawPath(
        Path()..addPolygon([
          Offset(right, low - m * 2.6),
          Offset(right, low),
          Offset(right - m * 2.6, low),
        ], true),
        _fill(blue),
      )
      ..drawRect(
        Rect.fromLTWH(0, low - m * 0.16, right - m * 2.6, m * 0.16),
        _fill(ink),
      );
    for (var i = 0; i < 4; i++) {
      c.drawRect(
        Rect.fromLTWH(
          0,
          m * (g.thumb ? 0.9 : 1.6) + i * m * 0.42,
          m * (2.4 - i * 0.5),
          m * 0.17,
        ),
        _fill(ink),
      );
    }
  }
  if (g.thumb) return;
  // Friso de módulos al pie.
  final n = (g.w / (m * 1.0)).ceil();
  final y = g.h - m;
  const cols = [red, ink, blue, yellow];
  for (var i = 0; i < n; i++) {
    final q = Rect.fromLTWH(i * m, y, m, m);
    final col = cols[(i * 3 + i ~/ 4) % 4];
    c
      ..save()
      ..clipRect(q);
    switch (i % 5) {
      case 0:
        c.drawCircle(q.bottomLeft, m, _fill(col));
      case 1:
        c.drawRect(q, _fill(col));
      case 2:
        c.drawCircle(q.center, m * 0.5, _fill(col));
      case 3:
        c.drawPath(
          Path()..addPolygon([q.bottomLeft, q.bottomRight, q.topRight], true),
          _fill(col),
        );
      default:
        c.drawCircle(q.topRight, m, _fill(col));
    }
    c.restore();
  }
}

// ── Steampunk ──

/// Engranaje de metal: sombra, cuerpo con luz fija y anillo grabado.
void _brassGear(
  Canvas c,
  Offset at,
  double r,
  int teeth,
  double turn,
  Color lit,
  Color dim,
  double a,
) {
  final box = Rect.fromCircle(center: at, radius: r);
  _gear(
    c,
    at + Offset(r * 0.05, r * 0.08),
    r,
    teeth,
    turn,
    _fill(Colors.black, 0.35 * a),
  );
  _gear(
    c,
    at,
    r,
    teeth,
    turn,
    _grad(
      box,
      [lit.withValues(alpha: a), dim.withValues(alpha: a)],
      from: Alignment.topLeft,
      to: Alignment.bottomRight,
    ),
  );
  c
    ..drawCircle(
      at,
      r * 0.76,
      _line(_mix(dim, Colors.black, 0.4), r * 0.022, 0.6 * a),
    )
    ..drawCircle(
      at,
      r * 0.745,
      _line(_mix(lit, Colors.white, 0.4), r * 0.012, 0.6 * a),
    )
    ..drawCircle(
      at,
      r * 0.37,
      _line(_mix(lit, Colors.white, 0.3), r * 0.03, 0.55 * a),
    );
}

/// Caño horizontal con bridas.
void _pipe(Canvas c, _Geo g, double y, double w, Color lit, Color dim) {
  final r = Rect.fromLTWH(-2, y - w / 2, g.w + 4, w);
  List<Color> metal(double k) => [
    _mix(dim, Colors.black, 0.45),
    _mix(lit, Colors.white, k),
    _mix(lit, dim, 0.4),
    _mix(dim, Colors.black, 0.6),
  ];
  const st = [0.0, 0.28, 0.55, 1.0];
  c.drawRect(r, _grad(r, metal(0.25), stops: st));
  for (var x = g.u * 0.18; x < g.w; x += g.u * 0.44) {
    final f = Rect.fromCenter(
      center: Offset(x, y),
      width: w * 0.62,
      height: w * 1.42,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(f, Radius.circular(w * 0.12)),
      _grad(f, metal(0.4), stops: st),
    );
    c.drawLine(
      Offset(x, f.top + w * 0.06),
      Offset(x, f.bottom - w * 0.06),
      _line(Colors.black, math.max(0.5, w * 0.05), 0.35),
    );
  }
}

void _steamStill(Canvas c, _Geo g, SkinOpts o) {
  final v = o.variant, u = g.u, a = o.color;
  final (warm, deep) = const [
    (Color(0xFF5A3C1E), Color(0xFF1A110A)),
    (Color(0xFF63351F), Color(0xFF1A0E09)),
    (Color(0xFF45453E), Color(0xFF14130F)),
  ][v];
  _sky(c, g, [_mix(warm, deep, 0.25), _mix(warm, deep, 0.6), deep]);
  _BgPainter._glow(
    c,
    Offset(g.w * 0.22, g.h * 0.06),
    math.max(g.w, g.h) * 0.6,
    _mix(warm, a, 0.45),
    g.calm ? 0.35 : 0.6,
  );
  final lit = _mix(o.skin.fx.ink!, a, 0.35),
      dim = _mix(o.skin.fx.ink!, deep, 0.55);
  if (!g.calm) {
    // Esfera de reloj grande y tenue detrás de la portada.
    final at = g.focus, r = u * (g.thumb ? 0.40 : 0.55);
    c
      ..drawCircle(at, r, _line(lit, g.px(5), 0.30))
      ..drawCircle(at, r * 0.95, _line(lit, g.px(0.8), 0.35));
    for (var i = 0; i < 60; i++) {
      final ang = i * math.pi / 30, big = i % 5 == 0;
      c.drawLine(
        _polar(at, r * (big ? 0.82 : 0.89), ang),
        _polar(at, r * 0.92, ang),
        _line(lit, g.px(big ? 2.6 : 0.9), big ? 0.45 : 0.28),
      );
    }
  }
  final y = g.h - u * g.pick(full: 0.075, calm: 0.018, thumb: 0.09);
  final w = u * g.pick(full: 0.055, calm: 0.028, thumb: 0.085);
  if (!g.calm) {
    _pipe(
      c,
      g,
      y - w * 1.7,
      w * 0.6,
      _mix(lit, const Color(0xFFB0603A), 0.4),
      dim,
    );
  }
  _pipe(c, g, y, w, lit, dim);
  _vignette(c, g, Colors.black, 0.5);
}

void _steamMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final u = g.u, a = o.color;
  final lit = _mix(o.skin.fx.ink!, _mix(a, Colors.white, 0.25), 0.6);
  final dim = _mix(o.skin.fx.ink!, const Color(0xFF1A110A), 0.55);
  // Cada par engrana: la velocidad es inversa a los dientes.
  if (g.calm) {
    final at = Offset(g.w - u * 0.02, g.h - u * 0.05);
    _brassGear(c, at, u * 0.17, 18, t * 0.05, lit, dim, 0.55);
    return;
  }
  final k = g.thumb ? 1.15 : 1.0;
  final up = Offset(
    g.land && g.full ? u * 0.02 : u * 0.03,
    g.h * (g.thumb ? 0.13 : 0.10),
  );
  _brassGear(
    c,
    up + Offset(u * 0.262, u * 0.13) * k,
    u * 0.115 * k,
    11,
    -t * 0.131 + 0.12,
    _mix(lit, const Color(0xFFC46A3A), 0.35),
    dim,
    1,
  );
  _brassGear(c, up, u * 0.20 * k, 20, t * 0.072, lit, dim, 1);
  final dn = g.pick(
    full: Offset(g.w - u * 0.01, g.h * 0.555),
    calm: Offset.zero,
    thumb: Offset(g.w * 0.94, g.h * 0.80),
    land: Offset(g.w * 0.40, g.h * 0.92),
  );
  _brassGear(
    c,
    dn + Offset(-u * 0.300, u * 0.06) * k,
    u * 0.105 * k,
    10,
    t * 0.144,
    _mix(lit, Colors.white, 0.12),
    dim,
    1,
  );
  _brassGear(c, dn, u * 0.22 * k, 22, -t * 0.0655 + 0.1, lit, dim, 1);
  final steam = (o.variant == 2 ? 1.0 : 0.5) * o.amount;
  if (steam <= 0) return;
  for (var i = 0; i < 7; i++) {
    final z = (t * 0.035 + i / 7) % 1;
    _BgPainter._glow(
      c,
      Offset(
        u * 0.18 + u * 0.10 * z + u * 0.03 * math.sin(t * 0.3 + i * 2),
        g.h - u * 0.10 - g.h * 0.42 * z,
      ),
      u * (0.07 + 0.20 * z),
      const Color(0xFFE8E0D0),
      (0.30 * math.sin(math.pi * z) * steam).clamp(0, 0.5),
    );
  }
}

// ── Noir 40 ──

void _noirStill(Canvas c, _Geo g, SkinOpts o) {
  final v = o.variant, u = g.u;
  _sky(c, g, const [Color(0xFF262626), Color(0xFF151515), Color(0xFF080808)]);
  if (g.calm) {
    // Una luz de costado y nada más.
    _BgPainter._glow(c, Offset(g.w, 0), u * 1.1, const Color(0xFFBDBAB2), 0.20);
    _skyline(
      c,
      g,
      base: g.h,
      low: u * 0.07,
      high: u * 0.19,
      wide: u * 0.12,
      top: const Color(0xFF1B1B1B),
      haze: const Color(0xFF0A0A0A),
      lights: const [Color(0xFFE8DFC4)],
      lit: 0.10,
      seed: 5,
    );
    return;
  }
  if (v == 0) {
    // Luz de la calle a través de la persiana, sobre la pared.
    final at = g.thumb ? Offset(g.w * 0.52, g.h * 0.46) : g.focus;
    final hw = u * (g.thumb ? 0.44 : 0.56), hh = u * (g.thumb ? 0.44 : 0.62);
    const n = 11, lean = 0.30;
    _BgPainter._glow(c, at, u * 0.95, const Color(0xFFD8D4C8), 0.26);
    for (var i = 0; i < n; i++) {
      final y = -hh + 2 * hh * (i + 0.5) / n;
      final t = hh / n * 0.60;
      Offset q(double x, double yy) => at + Offset(x, yy - x * lean);
      // El cuadro de luz se afina hacia abajo.
      final l = -hw + (y + hh) * 0.10, r = hw + (y + hh) * 0.04;
      final p = Path()
        ..addPolygon([
          q(l, y - t),
          q(r, y - t * 1.1),
          q(r, y + t * 1.1),
          q(l, y + t),
        ], true);
      final box = p.getBounds();
      c.drawPath(
        p,
        _grad(
          box,
          [
            const Color(0xFFF4EFE2).withValues(alpha: 0.10),
            const Color(0xFFF4EFE2).withValues(alpha: 0.60),
            const Color(0xFFF4EFE2).withValues(alpha: 0.22),
          ],
          stops: const [0, 0.62, 1],
          from: Alignment.centerLeft,
          to: Alignment.centerRight,
        ),
      );
    }
    // Sombra de los cordones y del marco.
    for (final x in const [-0.42, 0.46]) {
      c.drawLine(
        at + Offset(hw * x, -hh * 1.1 - hw * x * lean),
        at + Offset(hw * x + hh * 0.1, hh * 1.1 - hw * x * lean),
        _line(const Color(0xFF0C0C0C), g.px(2.4), 0.8),
      );
    }
    _vignette(c, g, Colors.black, 0.75, at);
    return;
  }
  final base = g.h * g.pick(full: 0.60, calm: 1, thumb: 0.95, land: 0.96);
  _BgPainter._glow(
    c,
    Offset(g.w * 0.6, base),
    u * 0.9,
    const Color(0xFFB9B6AE),
    0.32,
  );
  for (final (l, top, low) in const [
    (0, Color(0xFF3A3A3A), Color(0xFF565553)),
    (1, Color(0xFF171717), Color(0xFF262625)),
  ]) {
    _skyline(
      c,
      g,
      base: base,
      low: u * (0.24 - 0.14 * l),
      high: u * (0.74 - 0.30 * l),
      wide: u * (0.13 + 0.07 * l),
      top: top,
      haze: low,
      lights: l == 1 ? const [Color(0xFFF1E9D2)] : const [],
      lit: 0.13,
      seed: 50 + l,
    );
  }
  // Farol con su cono de luz.
  final foot = Offset(g.w * (g.land && g.full ? 0.40 : 0.84), base + u * 0.10);
  final head = foot - Offset(u * 0.10, u * 0.52);
  final cone = Path()
    ..addPolygon([
      head,
      foot + Offset(-u * 0.38, 0),
      foot + Offset(u * 0.16, 0),
    ], true);
  _body(
    c,
    cone,
    const Color(0xFFFFF6DC).withValues(alpha: 0.42),
    const Color(0x00FFF6DC),
  );
  _BgPainter._glow(c, head, u * 0.2, const Color(0xFFFFF6DC), 0.8);
  c
    ..drawPath(
      Path()
        ..moveTo(foot.dx, g.h)
        ..lineTo(foot.dx, head.dy + u * 0.02)
        ..quadraticBezierTo(
          foot.dx,
          head.dy - u * 0.05,
          head.dx,
          head.dy - u * 0.025,
        ),
      _line(const Color(0xFF050505), g.px(3.2)),
    )
    ..drawOval(
      Rect.fromCenter(center: head, width: u * 0.07, height: u * 0.028),
      _fill(const Color(0xFFFFFBEF)),
    );
  if (g.full) {
    final r = Rect.fromLTRB(0, base, g.w, g.h);
    c.drawRect(r, _grad(r, const [Color(0x00080808), Color(0xFF080808)]));
  }
}

void _noirMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  final v = o.variant, u = g.u;
  if (v == 1) {
    _rainfall(c, g, t, g.count(80), Colors.white, 0.24);
  } else {
    // Humo de cigarrillo: dos cintas que se retuercen y se abren.
    final from = v == 2
        ? Offset(
            g.w * (g.land && g.full ? 0.22 : 0.30),
            g.h * (g.land || g.thumb ? 1.0 : 0.62),
          )
        : Offset(
            g.w * (g.land && g.full ? 0.40 : 0.90),
            g.h * (g.land || g.thumb ? 1.0 : 0.60),
          );
    final tall = u * (v == 2 ? 1.05 : 0.75);
    for (var l = 0; l < (v == 2 ? 3 : 2); l++) {
      _mesh(
        c,
        6,
        34,
        (i, j) {
          final e = j * j;
          final x =
              u * 0.13 * e * math.sin(j * 5.5 - t * 0.35 + l * 1.7) +
              u * 0.05 * j * math.sin(j * 11 - t * 0.5 + l);
          final w =
              u *
              (0.008 + 0.14 * j) *
              (0.45 + 0.55 * math.cos(j * 6 - t * 0.28 + l * 2).abs());
          return from + Offset(x + (i - 0.5) * w * 2, -tall * j);
        },
        (i, j) {
          final a =
              math.sin(math.pi * i) *
              math.sin(math.pi * math.pow(j, 0.6)) *
              (1 - j * 0.4);
          return const Color(0xFFE6E3DB)
              .withValues(alpha: (a * (v == 2 ? 0.34 : 0.20)).clamp(0, 1));
        },
      );
    }
  }
}

// ── Gatsby ──

void _gatsbyStill(Canvas c, _Geo g, SkinOpts o) {
  final v = o.variant, u = g.u;
  final gold = o.skin.fx.ink!, lit = _mix(o.second, o.color, 0.4);
  _sky(c, g, const [Color(0xFF121A24), Color(0xFF0B0F14), Color(0xFF07090C)]);
  final foot = g.h * g.pick(full: 0.62, calm: 1.0, thumb: 1.0, land: 1.0);
  final cx = g.land && g.full ? g.focus.dx : g.w / 2;
  Paint metal(double w, double a, Rect r) =>
      _grad(r, [
          lit.withValues(alpha: a),
          gold.withValues(alpha: a),
          _mix(gold, const Color(0xFF3A2A08), 0.4).withValues(alpha: a),
        ])
        ..style = PaintingStyle.stroke
        ..strokeWidth = g.px(w);
  if (!g.calm) {
    // Rayos de sol naciente detrás de la portada.
    final at = Offset(cx, foot - (g.land || g.thumb ? 0 : u * 0.08));
    final n = v == 1 ? 34 : 22, far = g.w + g.h;
    final p = Path();
    for (var i = 0; i < n; i += 2) {
      p.addPolygon([
        at,
        _polar(at, far, -math.pi + i * math.pi / (n - 1)),
        _polar(at, far, -math.pi + (i + 0.82) * math.pi / (n - 1)),
      ], true);
    }
    c.drawPath(
      p,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                lit.withValues(alpha: v == 1 ? 0.42 : 0.26),
                gold.withValues(alpha: v == 1 ? 0.16 : 0.08),
                gold.withValues(alpha: 0),
              ],
              stops: const [0, 0.5, 1],
            ).createShader(
              Rect.fromCircle(
                center: at,
                radius: g.pick(
                  full: g.h * 0.68,
                  calm: 1,
                  thumb: g.h * 1.05,
                  land: g.h * 1.1,
                ),
              ),
            ),
    );
    // Rascacielos escalonado: la silueta de la época.
    if (v != 2) {
      final hh = u * g.pick(full: 0.60, calm: 0, thumb: 0.74, land: 0.9);
      for (final (dx, k) in const [
        (-0.33, 0.52),
        (0.33, 0.52),
        (-0.18, 0.74),
        (0.18, 0.74),
        (0.0, 1.0),
      ]) {
        final x = at.dx + dx * u, w = u * 0.19, y = foot - hh * k;
        final tower = Path()
          ..addRect(
            Rect.fromLTRB(
              x - w * 0.5,
              y + hh * 0.22 * k,
              x + w * 0.5,
              foot + 1,
            ),
          )
          ..addRect(
            Rect.fromLTRB(x - w * 0.34, y + hh * 0.10 * k, x + w * 0.34, foot),
          )
          ..addRect(Rect.fromLTRB(x - w * 0.18, y, x + w * 0.18, foot));
        final edge = Path()
          ..moveTo(x - w * 0.5, foot)
          ..lineTo(x - w * 0.5, y + hh * 0.22 * k)
          ..lineTo(x - w * 0.34, y + hh * 0.22 * k)
          ..lineTo(x - w * 0.34, y + hh * 0.10 * k)
          ..lineTo(x - w * 0.18, y + hh * 0.10 * k)
          ..lineTo(x - w * 0.18, y)
          ..lineTo(x, y - hh * 0.12 * k)
          ..lineTo(x + w * 0.18, y)
          ..lineTo(x + w * 0.18, y + hh * 0.10 * k)
          ..lineTo(x + w * 0.34, y + hh * 0.10 * k)
          ..lineTo(x + w * 0.34, y + hh * 0.22 * k)
          ..lineTo(x + w * 0.5, y + hh * 0.22 * k)
          ..lineTo(x + w * 0.5, foot);
        for (final f in const [-0.09, 0.0, 0.09]) {
          edge
            ..moveTo(x + w * f, y + hh * 0.06 * k)
            ..lineTo(x + w * f, foot);
        }
        final box = Rect.fromLTRB(x - w, y - hh * 0.1, x + w, foot);
        _body(c, tower, const Color(0xFF18202A), const Color(0xFF0A0D12), box);
        c.drawPath(edge, metal(k == 1 ? 1.3 : 1, k == 1 ? 0.95 : 0.6, box));
      }
    }
  }
  if (g.full && !g.land) {
    // Zócalo: dos filetes que cierran la ciudad.
    for (final (dy, sw) in const [(0.0, 1.8), (0.014, 0.8)]) {
      final r = Rect.fromLTWH(0, foot + u * dy, g.w, g.px(sw));
      c.drawRect(
        r,
        _grad(
          r,
          [gold.withValues(alpha: 0), lit, gold.withValues(alpha: 0)],
          from: Alignment.centerLeft,
          to: Alignment.centerRight,
        ),
      );
    }
  }
  // Abanicos en hileras que se pierden hacia arriba.
  final step = u * g.pick(full: 0.20, calm: 0.13, thumb: 0.25, land: 0.17);
  final rows = v == 2 && !g.calm
      ? 14
      : g.pick(full: 3, calm: 2, thumb: 2, land: 2);
  final area = Rect.fromLTRB(0, g.h - step * 0.5 * (rows + 1), g.w, g.h);
  for (var j = 0; j < rows; j++) {
    final y = g.h - step * 0.5 * (rows - 1 - j) + step * 0.02;
    final a =
        (j + 1) /
        rows *
        (g.calm
            ? 0.5
            : v == 2 && !g.thumb
            ? 0.55
            : 0.9);
    final p = Path(), back = Path();
    // Simétrico respecto del centro.
    final n = (g.w / 2 / step).ceil() + 1;
    for (var i = -n; i <= n; i++) {
      final at = Offset(g.w / 2 + (i + (j.isOdd ? 0.5 : 0)) * step, y);
      final r = step * 0.5;
      back.addOval(Rect.fromCircle(center: at, radius: r));
      for (final k in const [1.0, 0.86, 0.46]) {
        p.addArc(Rect.fromCircle(center: at, radius: r * k), -math.pi, math.pi);
      }
      for (var q = 1; q < 8; q++) {
        final ang = -math.pi + q * math.pi / 8;
        final s = _polar(at, r * 0.46, ang), e = _polar(at, r * 0.86, ang);
        p
          ..moveTo(s.dx, s.dy)
          ..lineTo(e.dx, e.dy);
      }
    }
    if (!g.calm) c.drawPath(back, _fill(const Color(0xFF0B0F14)));
    c.drawPath(p, metal(1, a, area.inflate(1)));
  }
  if (g.calm) {
    _BgPainter._glow(c, Offset(g.w / 2, g.h), u * 0.7, gold, 0.18);
  }
}

void _gatsbyMotion(Canvas c, _Geo g, SkinOpts o, double t) =>
    _drift(g, t, g.count(15), (at, z, i, k) {
      // Papelitos dorados: discos que giran de canto.
      final r = g.px(1.2 + 2.2 * z), s = math.sin(t * 0.8 + i * 1.7);
      c.drawOval(
        Rect.fromCenter(
          center: at,
          width: r * 2 * (0.25 + 0.75 * s.abs()),
          height: r * 2,
        ),
        _fill(_mix(o.color, o.second, s.abs()), 0.8 * k),
      );
    }, speed: 0.022);

// ── Shonen manga ──

void _shonenStill(Canvas c, _Geo g, SkinOpts o) {
  final v = o.variant, u = g.u, b = o.second;
  const ink = Color(0xFF141414);
  _sky(c, g, const [Color(0xFFFFFDF6), Color(0xFFFBF7EC), Color(0xFFF5EFDF)]);
  final tint = v == 2
      ? b
      : v == 1
      ? const Color(0xFFFF8A1F)
      : o.color;
  if (g.calm) {
    // Trama solo al pie, como el cierre de una viñeta.
    _tone(c, g, _fill(v == 0 || v == 3 ? ink : tint, 0.22), (x, y) {
      final d = (g.h - y * g.h) / u;
      return (0.80 - d * 4.6) * (0.35 + 0.65 * x);
    });
    return;
  }
  final low = g.h * g.pick(full: 0.525, calm: 1, thumb: 1.0, land: 1.0);
  // El dibujo vive en su viñeta; los títulos van debajo, en papel limpio.
  c
    ..save()
    ..clipRect(Rect.fromLTRB(0, 0, g.w, low));
  if (v != 3) {
    // Estallido de color con borde de tinta.
    final at = g.focus;
    final star = Path();
    const n = 15;
    final rnd = math.Random(8);
    for (var i = 0; i < n * 2; i++) {
      final r =
          u *
          (i.isEven
              ? 0.62 + 0.20 * rnd.nextDouble()
              : 0.44 + 0.04 * rnd.nextDouble()) *
          g.pick(full: 0.94, calm: 1, thumb: 0.72, land: 0.60);
      final q = _polar(at, r, i * math.pi / n - 0.3);
      i == 0 ? star.moveTo(q.dx, q.dy) : star.lineTo(q.dx, q.dy);
    }
    star.close();
    c
      ..drawPath(star.shift(Offset(u * 0.02, u * 0.025)), _fill(ink))
      ..drawPath(
        star,
        Paint()
          ..shader = RadialGradient(
            colors: [
              _mix(tint, const Color(0xFFFFF6C8), 0.88),
              _mix(tint, const Color(0xFFFFB03A), 0.35),
            ],
          ).createShader(Rect.fromCircle(center: at, radius: u * 0.72)),
      )
      ..drawPath(star, _line(ink, g.px(2.4)));
    c
      ..save()
      ..clipPath(star);
    _tone(c, g, _fill(_mix(tint, ink, 0.25), 0.55), (x, y) {
      final d = (Offset(x * g.w, y * g.h) - at).distance / u;
      return (d - 0.30) * 2.0 * (g.thumb ? 1.3 : 1);
    });
    c.restore();
  }
  // Trama de sombra abajo a la derecha.
  _tone(c, g, _fill(ink, v == 3 ? 0.80 : 0.55), (x, y) {
    final yy = (y * g.h) / low;
    if (v == 3) {
      final d = (Offset(x * g.w, y * g.h) - g.focus).distance / u;
      final soft = g.clear(Offset(x * g.w, 0));
      return math.min(0.8, (d - 0.34) * 0.85) *
          (g.land ? 0.25 + 0.75 * soft : 1) *
          (yy > 1 ? math.max(0, 1 - (yy - 1) * 4) : 1);
    }
    if (yy > 1.12) return 0;
    final fade = yy > 1 ? 1 - (yy - 1) / 0.12 : 1.0;
    return (x * 0.55 + yy * 0.75 - 0.88) * 1.7 * fade;
  });
  c.restore();
  if (low < g.h) {
    c.drawRect(Rect.fromLTWH(0, low, g.w, g.px(3)), _fill(ink));
  }
}

void _shonenMotion(Canvas c, _Geo g, SkinOpts o, double t) {
  if (o.variant == 3) return;
  _burst(
    c,
    g,
    g.focus,
    _clearInk(g, const Color(0xFF141414), 0.9),
    (64 * o.amount * (g.thumb ? 0.55 : 1)).round(),
    t,
    inner: g.thumb ? 0.74 : 0.80,
    wide: g.thumb ? 0.020 : 0.010,
    seed: 5,
  );
}
