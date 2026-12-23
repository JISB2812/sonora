part of '../player_skins.dart';

// Objetos centrales. Cada uno se arma en capas: lo quieto (cuerpo, sombra y
// brillo) se pinta una sola vez y solo se mueve lo que gira o late. La luz
// viene siempre de arriba a la izquierda y no gira con el objeto.

// ── Ayudas de material ──

/// Sombra proyectada: una de contacto y otra suave, hacia abajo.
void _objShadow(Canvas c, Path p, double r, {double a = 0.42, Color? tint}) {
  final col = tint ?? Colors.black;
  for (final (dx, dy, blur, k) in [
    (0.02, 0.07, 0.075, 1.0),
    (0.005, 0.018, 0.016, 0.7),
  ]) {
    c.drawPath(
      p.shift(Offset(r * dx, r * dy)),
      Paint()
        ..color = col.withValues(alpha: a * k)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * blur),
    );
  }
}

/// Metal pulido: brillo, tono, sombra y un rebote de luz.
Paint _objMetal(Rect r, Color base, {double contrast = 1}) =>
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0, 0.28, 0.55, 0.8, 1],
        colors: [
          Color.lerp(base, Colors.white, 0.6 * contrast)!,
          base,
          Color.lerp(base, Colors.black, 0.38 * contrast)!,
          Color.lerp(base, Colors.white, 0.22 * contrast)!,
          Color.lerp(base, Colors.black, 0.3 * contrast)!,
        ],
      ).createShader(r);

/// Dos tonos vecinos en diagonal.
Paint _objTone(Rect r, Color from, Color to) => Paint()
  ..shader = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [from, to],
  ).createShader(r);

Path _objCut(Path outer, Path inner) =>
    Path.combine(PathOperation.difference, outer, inner);

Path _objCircle(Offset m, double r) =>
    Path()..addOval(Rect.fromCircle(center: m, radius: r));

/// Filo de luz arriba a la izquierda y de sombra abajo a la derecha.
void _objBevel(Canvas c, Path p, double w, {double light = 0.7}) {
  c.drawPath(
    p,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeJoin = StrokeJoin.round
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: light),
          Colors.white.withValues(alpha: 0),
          Colors.black.withValues(alpha: 0),
          Colors.black.withValues(alpha: light * 0.7),
        ],
        stops: const [0, 0.42, 0.58, 1],
      ).createShader(p.getBounds()),
  );
}

/// Tornillo de cabeza ranurada.
void _objScrew(Canvas c, Offset at, double r, Color base, double turn) {
  final box = Rect.fromCircle(center: at, radius: r);
  c.drawCircle(at + Offset(r * 0.15, r * 0.25), r, _fill(Colors.black, 0.35));
  c.drawCircle(at, r, _objMetal(box, base));
  c.drawLine(
    _polar(at, r * 0.62, turn),
    _polar(at, r * 0.62, turn + math.pi),
    Paint()
      ..color = Colors.black.withValues(alpha: 0.6)
      ..strokeWidth = r * 0.3,
  );
}

/// Hoja con nervadura y dos tonos: mitad iluminada y mitad en sombra.
void _objLeaf(Canvas c, Offset at, double size, double angle, Color col) {
  c
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(angle);
  final half = Path()
    ..moveTo(0, 0)
    ..cubicTo(size * 0.2, -size * 0.32, size * 0.7, -size * 0.3, size, 0)
    ..close();
  final other = Path()
    ..moveTo(0, 0)
    ..cubicTo(size * 0.2, size * 0.32, size * 0.7, size * 0.3, size, 0)
    ..close();
  c
    ..drawPath(half, _fill(Color.lerp(col, Colors.white, 0.16)!))
    ..drawPath(other, _fill(Color.lerp(col, Colors.black, 0.16)!))
    ..drawLine(
      Offset.zero,
      Offset(size * 0.92, 0),
      _line(Color.lerp(col, Colors.white, 0.45)!, size * 0.03, 0.7),
    )
    ..restore();
}

// ── Movimiento ──

/// Reloj que solo corre mientras suena: en pausa el objeto se queda donde
/// estaba y no gasta cuadros.
class _PlayClock extends StatefulWidget {
  const _PlayClock(
    this.o, {
    required this.playing,
    required this.builder,
    this.child,
  });
  final SkinOpts o;
  final bool playing;
  final Widget Function(BuildContext context, double t, Widget? child) builder;
  final Widget? child;

  @override
  State<_PlayClock> createState() => _PlayClockState();
}

class _PlayClockState extends State<_PlayClock>
    with SingleTickerProviderStateMixin {
  late final _ticker = createTicker(_tick);
  final _t = ValueNotifier<double>(0);
  double _base = 0;

  void _tick(Duration d) {
    final fps = _fps(widget.o, background: true);
    var s = d.inMicroseconds / 1e6;
    if (fps > 0) s = (s * fps).floor() / fps;
    _t.value = _base + s * _speed(widget.o);
  }

  void _sync() {
    final run =
        widget.playing &&
        widget.o.motion != 0 &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (run == _ticker.isActive) return;
    if (run) {
      _base = _t.value;
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_PlayClock old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: _t,
    builder: widget.builder,
    child: widget.child,
  );
}

/// Gira a [speed] radianes por segundo mientras suena.
class _Turn extends StatelessWidget {
  const _Turn(this.o, this.speed, {required this.playing, required this.child});
  final SkinOpts o;
  final double speed;
  final bool playing;
  final Widget child;

  @override
  Widget build(BuildContext context) => _PlayClock(
    o,
    playing: playing,
    builder: (_, t, child) => Transform.rotate(angle: t * speed, child: child),
    child: RepaintBoundary(child: child),
  );
}

// ── Objeto en capas ──

/// Dónde va la portada (en fracciones del objeto) y con qué silueta.
(Rect, ShapeBorder) _coreArt(SkinOpts o, double size) {
  Rect box(double k) =>
      Rect.fromCenter(center: const Offset(0.5, 0.5), width: k, height: k);
  return switch (o.core) {
    SkinCore.cd => (box(0.94), const CircleBorder()),
    SkinCore.runas => (box(0.8), const StarBorder.polygon(sides: 6)),
    SkinCore.estallido => (box(0.72), const CircleBorder()),
    SkinCore.atomo => (box(0.7), const CircleBorder()),
    SkinCore.planeta => (box(0.76), const CircleBorder()),
    SkinCore.lava => (box(0.76), const CircleBorder()),
    SkinCore.engranajes => (box(0.68), const CircleBorder()),
    SkinCore.sol => (box(0.72), const CircleBorder()),
    SkinCore.laureles => (box(0.7), const CircleBorder()),
    SkinCore.burbuja => (box(0.9), const CircleBorder()),
    SkinCore.papel => (box(0.78), const RoundedRectangleBorder()),
    SkinCore.geometria => (
      const Rect.fromLTWH(0.02, 0.02, 0.78, 0.78),
      const RoundedRectangleBorder(),
    ),
    SkinCore.invernadero => (
      const Rect.fromLTWH(0.09, 0.05, 0.82, 0.86),
      RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.elliptical(size * 0.41, size * 0.3),
        ),
      ),
    ),
    SkinCore.fotograma => (box(0.76), const RoundedRectangleBorder()),
    SkinCore.abanico => (
      box(0.78),
      BeveledRectangleBorder(borderRadius: BorderRadius.circular(size * 0.1)),
    ),
    SkinCore.holograma => (
      box(0.86),
      BeveledRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(size * 0.07),
          bottomRight: Radius.circular(size * 0.07),
        ),
      ),
    ),
    SkinCore.brutal when o.skin.id == 'matrix' => (
      const Rect.fromLTWH(0.03, 0.1, 0.94, 0.87),
      const RoundedRectangleBorder(),
    ),
    SkinCore.brutal => (box(0.9), const RoundedRectangleBorder()),
    _ => (box(0.94), const RoundedRectangleBorder()),
  };
}

class _CoreCover extends StatelessWidget {
  const _CoreCover(this.o, this.cover, this.size, this.playing);
  final SkinOpts o;
  final Widget cover;
  final double size;
  final bool playing;

  Widget _layer(_Layer l, [double t = 0]) =>
      CustomPaint(size: Size.square(size), painter: _CorePainter(o, l, t));

  @override
  Widget build(BuildContext context) {
    final (rect, shape) = _coreArt(o, size);
    Widget art = ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: cover,
    );
    if (o.core == SkinCore.fotograma) {
      art = ColorFiltered(colorFilter: _bw, child: art);
    }
    if (o.core == SkinCore.cd) {
      art = _Turn(o, 0.9, playing: playing, child: art);
    }
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          RepaintBoundary(child: _layer(_Layer.back)),
          ...switch (o.core) {
            SkinCore.runas => [
              _Turn(o, 0.12, playing: playing, child: _layer(_Layer.turn)),
            ],
            SkinCore.sol => [
              _Turn(o, 0.06, playing: playing, child: _layer(_Layer.turn)),
            ],
            SkinCore.engranajes => [
              // El piñón engrana con la corona: gira al revés y tres veces
              // más rápido (36 dientes contra 12).
              Positioned(
                left: size * 0.735,
                top: size * 0.735,
                width: size * 0.26,
                height: size * 0.26,
                child: _Turn(
                  o,
                  -0.45,
                  playing: playing,
                  child: CustomPaint(
                    size: Size.square(size * 0.26),
                    painter: _PinionPainter(o),
                  ),
                ),
              ),
              _Turn(o, 0.15, playing: playing, child: _layer(_Layer.turn)),
            ],
            SkinCore.atomo || SkinCore.lava || SkinCore.estallido => [
              RepaintBoundary(
                child: _PlayClock(
                  o,
                  playing: playing,
                  builder: (_, t, _) => _layer(_Layer.live, t),
                ),
              ),
            ],
            _ => const <Widget>[],
          },
          Positioned(
            left: rect.left * size,
            top: rect.top * size,
            width: rect.width * size,
            height: rect.height * size,
            child: art,
          ),
          IgnorePointer(child: RepaintBoundary(child: _layer(_Layer.front))),
          if (o.core == SkinCore.atomo)
            IgnorePointer(
              child: RepaintBoundary(
                child: _PlayClock(
                  o,
                  playing: playing,
                  builder: (_, t, _) => _layer(_Layer.liveFront, t),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Blanco y negro con contraste de película.
const _bw = ColorFilter.matrix([
  0.3, 0.62, 0.12, 0, -6, //
  0.3, 0.62, 0.12, 0, -6,
  0.3, 0.62, 0.12, 0, -6,
  0, 0, 0, 1, 0,
]);

/// Borde de papel hecho a mano: ondulado, sin dientes.
class _TornBorder extends ShapeBorder {
  const _TornBorder();

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect r, {TextDirection? textDirection}) {
    final rnd = math.Random(19);
    final d = r.shortestSide * 0.012;
    const n = 14;
    final pts = <Offset>[];
    double j() => rnd.nextDouble() * d;
    for (var i = 0; i < n; i++) {
      pts.add(Offset(r.left + d + (r.width - 2 * d) * i / n, r.top + j()));
    }
    for (var i = 0; i < n; i++) {
      pts.add(Offset(r.right - j(), r.top + d + (r.height - 2 * d) * i / n));
    }
    for (var i = 0; i < n; i++) {
      pts.add(Offset(r.right - d - (r.width - 2 * d) * i / n, r.bottom - j()));
    }
    for (var i = 0; i < n; i++) {
      pts.add(Offset(r.left + j(), r.bottom - d - (r.height - 2 * d) * i / n));
    }
    Offset mid(int i) => (pts[i % pts.length] + pts[(i + 1) % pts.length]) / 2;
    final p = Path()..moveTo(mid(0).dx, mid(0).dy);
    for (var i = 1; i <= pts.length; i++) {
      final q = pts[i % pts.length], e = mid(i);
      p.quadraticBezierTo(q.dx, q.dy, e.dx, e.dy);
    }
    return p..close();
  }

  @override
  Path getInnerPath(Rect r, {TextDirection? textDirection}) => getOuterPath(r);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;
}

/// back: quieto, detrás · turn: quieto pero gira entero · live: cambia por
/// cuadro · front: quieto, sobre la portada.
/// liveFront: como live, pero por delante de la portada.
enum _Layer { back, turn, live, front, liveFront }

class _CorePainter extends CustomPainter {
  _CorePainter(this.o, this.layer, this.t);
  final SkinOpts o;
  final _Layer layer;
  final double t;

  @override
  void paint(Canvas c, Size s) {
    final a = o.color;
    final m = s.center(Offset.zero);
    final r = s.width / 2;
    final (f, shape) = _coreArt(o, s.width);
    final box = Rect.fromLTWH(
      f.left * s.width,
      f.top * s.width,
      f.width * s.width,
      f.height * s.width,
    );
    final cut = shape.getOuterPath(box);
    final whole = Rect.fromCircle(center: m, radius: r);
    switch (o.core) {
      case SkinCore.cd:
        _cd(c, m, r, box);
      case SkinCore.planeta:
        _planet(c, m, r, box, cut);
      case SkinCore.runas:
        _runes(c, m, r, box, cut);
      case SkinCore.estallido:
        _burst(c, m, r, box);
      case SkinCore.atomo:
        _atom(c, m, r, box, cut);
      case SkinCore.lava:
        _lavaBlob(c, m, r, box, cut);
      case SkinCore.engranajes:
        _gears(c, m, r, box);
      case SkinCore.sol:
        _sun(c, m, r, box, cut);
      case SkinCore.laureles:
        _laurels(c, m, r, box, cut);
      case SkinCore.burbuja:
        _orb(c, m, r, box, cut);
      case SkinCore.papel:
        _paper(c, m, r, box);
      case SkinCore.geometria:
        _bauhaus(c, s.width, box);
      case SkinCore.invernadero:
        _greenhouse(c, s.width, box);
      case SkinCore.fotograma:
        _film(c, s.width, box);
      case SkinCore.abanico:
        final gold = o.skin.fx.ink ?? a;
        final out = BeveledRectangleBorder(
          borderRadius: BorderRadius.circular(s.width * 0.14),
        ).getOuterPath(Rect.fromCircle(center: m, radius: r * 0.97));
        if (layer == _Layer.back) {
          _objShadow(c, out, r);
          c.drawPath(out, _fill(const Color(0xFF10151B)));
          c
            ..save()
            ..clipPath(_objCut(out, cut));
          // Abanicos que nacen en el medio de cada lado y mueren en el marco.
          for (var i = 0; i < 4; i++) {
            c
              ..save()
              ..translate(m.dx, m.dy)
              ..rotate(i * math.pi / 2);
            final base = Offset(0, -r * 0.78);
            for (var k = -7; k <= 7; k++) {
              c.drawLine(
                base + Offset(k * r * 0.018, 0),
                base + Offset(k * r * 0.1, -r * 0.2),
                _line(a, r * 0.007, 0.9),
              );
            }
            c.restore();
          }
          // Rayos en las esquinas biseladas.
          for (final (x, y) in [(-1, -1), (1, -1), (1, 1), (-1, 1)]) {
            final q = m + Offset(x * r * 0.63, y * r * 0.63);
            final base = math.atan2(y.toDouble(), x.toDouble());
            for (var k = -3; k <= 3; k++) {
              c.drawLine(
                _polar(q, r * 0.05, base + k * 0.26),
                _polar(q, r * 0.4, base + k * 0.26),
                _line(gold, r * 0.007, 0.9),
              );
            }
          }
          c.restore();
          return;
        }
        for (final (p, w) in [(out, 0.036), (cut, 0.03)]) {
          c.drawPath(
            p,
            _objMetal(whole, a)
              ..style = PaintingStyle.stroke
              ..strokeWidth = r * w,
          );
        }
        c.drawPath(
          BeveledRectangleBorder(
            borderRadius: BorderRadius.circular(s.width * 0.107),
          ).getOuterPath(box.inflate(r * 0.045)),
          _line(gold, r * 0.008),
        );
      case SkinCore.holograma:
        _hologram(c, r, box, cut);
      case SkinCore.brutal:
        if (o.skin.id == 'matrix') {
          _terminal(c, s.width, box);
          return;
        }
        if (layer == _Layer.back) {
          c.drawRect(
            whole.deflate(r * 0.03),
            _line(a, 2)..strokeCap = StrokeCap.butt,
          );
        }
      default:
        break;
    }
  }

  // ── CD ──
  void _cd(Canvas c, Offset m, double r, Rect box) {
    final rr = box.width / 2;
    final disc = _objCircle(m, rr);
    if (layer == _Layer.back) {
      _objShadow(c, disc, r);
      return;
    }
    // Reflejo iridiscente en dos cuñas enfrentadas, como el policarbonato.
    const n = Color(0x00FFFFFF);
    c.drawPath(
      _objCut(disc, _objCircle(m, rr * 0.34)),
      Paint()
        ..shader = const SweepGradient(
          transform: GradientRotation(-2.75),
          colors: [
            n,
            Color(0x38FF7AC8),
            Color(0x45FFE98A),
            Color(0x4D9CFFD2),
            Color(0x458AB8FF),
            n,
            n,
            Color(0x26FF7AC8),
            Color(0x30FFE98A),
            Color(0x338AC6FF),
            n,
            n,
          ],
          stops: [0, .04, .09, .14, .19, .26, .5, .55, .6, .66, .73, 1],
        ).createShader(box),
    );
    // Centro: anillo espejado, zona transparente y agujero.
    final hub = Rect.fromCircle(center: m, radius: rr * 0.34);
    c.drawCircle(
      m,
      rr * 0.34,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0xFFDDE4EC),
            Color(0xFF9AA7B6),
            Color(0xFFF7FAFD),
            Color(0xFFA9B5C3),
            Color(0xFFDDE4EC),
          ],
        ).createShader(hub),
    );
    c.drawCircle(m, rr * 0.27, _fill(const Color(0xFFE9EEF4)));
    c.drawCircle(m, rr * 0.27, _line(const Color(0xFF8896A6), r * 0.006));
    c.drawCircle(m, rr * 0.2, _line(const Color(0xFFB4BFCC), r * 0.014));
    c.drawCircle(m, rr * 0.125, _fill(const Color(0xFF1B2028)));
    c.drawCircle(m, rr * 0.125, _line(const Color(0xFF6E7B8A), r * 0.008));
    c.drawCircle(m, rr * 0.985, _line(const Color(0xFFE6EDF5), r * 0.022, 0.9));
    _objBevel(c, disc, r * 0.012);
  }

  // ── Planeta ──
  void _planet(Canvas c, Offset m, double r, Rect box, Path cut) {
    if (layer == _Layer.back) {
      // Atmósfera ceñida al borde.
      final air = Rect.fromCircle(center: m, radius: r * 0.98);
      c.drawCircle(
        m,
        r * 0.98,
        Paint()
          ..shader = RadialGradient(
            colors: [
              o.color.withValues(alpha: 0.55),
              o.color.withValues(alpha: 0.12),
              o.color.withValues(alpha: 0),
            ],
            stops: const [0.74, 0.84, 1],
          ).createShader(air),
      );
      _planetRing(c, m, r, front: false);
      return;
    }
    // Volumen de esfera: día arriba a la izquierda, noche al otro lado.
    c.drawPath(
      cut,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.42, -0.46),
          radius: 1.02,
          colors: [
            Color(0x2EFFFFFF),
            Color(0x00FFFFFF),
            Color(0x00000000),
            Color(0x59000000),
            Color(0xB8000008),
          ],
          stops: [0, 0.3, 0.55, 0.82, 1],
        ).createShader(box),
    );
    // Amanecer: filo de luz que se apaga hacia los polos.
    final dawn = Color.lerp(o.color, Colors.white, 0.6)!;
    c.drawCircle(
      m,
      box.width / 2 - r * 0.008,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.016
        ..shader = SweepGradient(
          colors: [
            dawn.withValues(alpha: 0),
            dawn.withValues(alpha: 0),
            dawn.withValues(alpha: 0.85),
            dawn.withValues(alpha: 0),
            dawn.withValues(alpha: 0),
          ],
          stops: const [0, 0.42, 0.62, 0.84, 1],
        ).createShader(box),
    );
    // Sombra del anillo sobre el planeta.
    c
      ..save()
      ..clipPath(cut)
      ..translate(m.dx, m.dy + r * 0.045)
      ..rotate(-0.3);
    c.drawArc(
      Rect.fromCenter(center: Offset.zero, width: r * 1.8, height: r * 0.4),
      0,
      math.pi,
      false,
      _line(Colors.black, r * 0.07, 0.3),
    );
    c.restore();
    _planetRing(c, m, r, front: true);
  }

  void _planetRing(Canvas c, Offset m, double r, {required bool front}) {
    c
      ..save()
      ..translate(m.dx, m.dy)
      ..rotate(-0.3);
    final tone = Color.lerp(o.color, Colors.white, 0.35)!;
    for (final (k, w, al) in [
      (0.97, 0.012, 0.55),
      (0.925, 0.05, 0.85),
      (0.865, 0.03, 0.6),
      (0.83, 0.012, 0.4),
    ]) {
      final e = Rect.fromCenter(
        center: Offset.zero,
        width: r * 2 * k,
        height: r * 0.46 * k,
      );
      c.drawArc(
        e,
        front ? 0 : math.pi,
        math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * w
          ..shader = LinearGradient(
            colors: [
              Color.lerp(tone, Colors.white, 0.35)!.withValues(alpha: al),
              tone.withValues(alpha: al * (front ? 0.9 : 0.6)),
              Color.lerp(tone, Colors.black, 0.45)!.withValues(alpha: al),
            ],
          ).createShader(e),
      );
    }
    c.restore();
  }

  // ── Runas ──
  void _runes(Canvas c, Offset m, double r, Rect box, Path cut) {
    final a = o.color, b = o.second;
    final whole = Rect.fromCircle(center: m, radius: r);
    if (layer == _Layer.back) {
      final disc = _objCircle(m, r * 0.97);
      _objShadow(c, disc, r, a: 0.55);
      // Aura: el regulador del estilo la sube o la baja.
      c.drawCircle(
        m,
        r * 1.06,
        Paint()
          ..color = b.withValues(alpha: (0.35 * o.amount).clamp(0, 0.7))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.07),
      );
      // Disco de pizarra con canto de metal azulado.
      c.drawPath(
        disc,
        _objTone(
          whole,
          Color.lerp(const Color(0xFF1B2438), a, 0.12)!,
          const Color(0xFF070A14),
        ),
      );
      c.drawCircle(
        m,
        r * 0.95,
        _objMetal(whole, Color.lerp(const Color(0xFF56647F), a, 0.35)!)
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.035,
      );
      c.drawCircle(m, r * 0.775, _line(a, r * 0.008, 0.55));
      return;
    }
    if (layer == _Layer.turn) {
      const n = 28;
      for (var i = 0; i < n; i++) {
        final ang = i * 2 * math.pi / n;
        final at = _polar(m, r * 0.855, ang);
        c
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(ang + math.pi / 2);
        if (i % 7 == 0) {
          c.drawPath(_diamond(Offset.zero, r * 0.042), _fill(b));
          c.drawPath(
            _diamond(Offset.zero, r * 0.042),
            _line(Colors.white, r * 0.006, 0.7),
          );
        } else {
          final glyph = _rune(i, r * 0.033);
          c.drawPath(glyph, _line(a, r * 0.022, 0.25));
          c.drawPath(
            glyph,
            _line(Color.lerp(a, Colors.white, 0.45)!, r * 0.009),
          );
        }
        c.restore();
      }
      return;
    }
    // Marco facetado: cada lado del hexágono recibe distinta luz.
    final pts = [
      for (var i = 0; i < 6; i++)
        _polar(m, box.width / 2, -math.pi / 2 + i * math.pi / 3),
    ];
    for (var i = 0; i < 6; i++) {
      final p = pts[i], q = pts[(i + 1) % 6];
      final p2 = m + (p - m) * 0.945, q2 = m + (q - m) * 0.945;
      final n = ((p + q) / 2 - m) / box.width * 2;
      final lit = ((-n.dx - n.dy) / 1.3 + 1) / 2;
      c.drawPath(
        Path()..addPolygon([p, q, q2, p2], true),
        _fill(
          Color.lerp(
            Color.lerp(a, Colors.black, 0.55),
            Color.lerp(a, Colors.white, 0.6),
            lit,
          )!,
        ),
      );
    }
    c.drawPath(cut, _line(Colors.black, r * 0.008, 0.5));
  }

  // ── Estallido ──
  void _burst(Canvas c, Offset m, double r, Rect box) {
    const ink = Color(0xFF141414);
    final a = o.color, b = o.second;
    final rr = box.width / 2;
    if (layer == _Layer.back) return;
    if (layer == _Layer.live) {
      // Golpe simulado: las puntas crecen apenas en cada tiempo.
      final beat = math.pow(1 - (t * 2 % 1), 2).toDouble();
      final k = t == 0 ? 1.0 : 0.975 + 0.025 * beat;
      Path star(double out, double short, double inn, double off) {
        const n = 16;
        final p = Path();
        for (var i = 0; i < n * 2; i++) {
          final q = _polar(
            m,
            r *
                (i.isOdd
                    ? inn
                    : i % 4 == 0
                    ? out * k
                    : short),
            off - math.pi / 2 + i * math.pi / n,
          );
          i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
        }
        return p..close();
      }

      // Las puntas de adentro tocan los valles de afuera: nada se pisa.
      final big = star(0.99, 0.92, 0.84, 0);
      final mid = star(0.84, 0.84, 0.765, math.pi / 16);
      // Sombra plana de historieta, sin difuminar.
      c.drawPath(
        big.shift(Offset(r * 0.035, r * 0.045)),
        _fill(o.light ? ink : Colors.black, o.light ? 0.9 : 0.6),
      );
      c.drawPath(big, _fill(b));
      c.drawPath(big, _line(ink, r * 0.022)..strokeJoin = StrokeJoin.miter);
      c.drawPath(mid, _fill(a));
      c.drawPath(mid, _line(ink, r * 0.016)..strokeJoin = StrokeJoin.miter);
      return;
    }
    c.drawCircle(m, rr, _line(ink, r * 0.05));
    c.drawCircle(m, rr * 0.965, _line(Colors.white, r * 0.02));
  }

  // ── Átomo ──
  void _atom(Canvas c, Offset m, double r, Rect box, Path cut) {
    final a = o.color, b = o.second;
    void orbit(int i, void Function(Rect e) draw) {
      c
        ..save()
        ..translate(m.dx, m.dy)
        ..rotate(i * math.pi / 3 + math.pi / 6);
      draw(
        Rect.fromCenter(center: Offset.zero, width: r * 1.92, height: r * 0.82),
      );
      c.restore();
    }

    switch (layer) {
      case _Layer.back:
        _BgPainter._glow(c, m, r * 1.05, a, 0.42);
        for (var i = 0; i < 3; i++) {
          orbit(i, (e) {
            c.drawOval(e, _line(a, r * 0.034, 0.18));
            c.drawOval(e, _line(Color.lerp(a, Colors.white, 0.35)!, r * 0.012));
          });
        }
      case _Layer.live || _Layer.liveFront:
        for (var i = 0; i < 3; i++) {
          orbit(i, (e) {
            // En la punta de la órbita al empezar: se ven los tres.
            final ang = t * (0.8 + i * 0.17) + (i == 1 ? math.pi : 0);
            // Media vuelta pasa por detrás de la portada y media por delante.
            if ((math.sin(ang) >= 0) != (layer == _Layer.liveFront)) return;
            final at = Offset(
              e.width / 2 * math.cos(ang),
              e.height / 2 * math.sin(ang),
            );
            final ball = Rect.fromCircle(center: at, radius: r * 0.052);
            c.drawCircle(at, r * 0.1, _fill(b, 0.22));
            c.drawCircle(
              at,
              r * 0.052,
              Paint()
                ..shader = RadialGradient(
                  center: const Alignment(-0.4, -0.5),
                  colors: [Colors.white, b, Color.lerp(b, Colors.black, 0.45)!],
                  stops: const [0, 0.45, 1],
                ).createShader(ball),
            );
          });
        }
      case _Layer.front:
        _glassSphere(c, m, r, box, cut, a);
      case _Layer.turn:
        break;
    }
  }

  /// Borde y volumen de vidrio, sin tapar la imagen.
  void _glassSphere(
    Canvas c,
    Offset m,
    double r,
    Rect box,
    Path cut,
    Color rim,
  ) {
    c.drawPath(
      cut,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.35),
          radius: 0.95,
          colors: [
            Colors.white.withValues(alpha: 0.12),
            Colors.white.withValues(alpha: 0),
            Colors.black.withValues(alpha: 0),
            Colors.black.withValues(alpha: 0.42),
          ],
          stops: const [0, 0.4, 0.68, 1],
        ).createShader(box),
    );
    c.drawPath(
      cut,
      _objMetal(box, rim)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.03,
    );
    // Reflejo de ventana: una medialuna finita arriba a la izquierda.
    c.drawArc(
      box.deflate(r * 0.055),
      math.pi * 1.08,
      math.pi * 0.36,
      false,
      _line(Colors.white, r * 0.024, 0.6),
    );
  }

  // ── Lava ──
  void _lavaBlob(Canvas c, Offset m, double r, Rect box, Path cut) {
    final a = o.color, b = o.second;
    if (layer == _Layer.back) {
      _BgPainter._glow(c, m, r * 1.12, a, 0.4);
      return;
    }
    if (layer == _Layer.live) {
      final f = t * (0.4 + 0.6 * o.amount);
      Path wax(double k, double ph) {
        final p = Path();
        for (var i = 0; i <= 72; i++) {
          final ang = i * 2 * math.pi / 72;
          final q = _polar(
            m,
            r *
                k *
                (0.955 +
                    0.026 * math.sin(ang * 3 + f + ph) +
                    0.019 * math.sin(ang * 5 - f * 1.3 + ph)),
            ang,
          );
          i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
        }
        return p..close();
      }

      final all = Rect.fromCircle(center: m, radius: r);
      final outer = wax(1, 0);
      c.drawPath(
        outer,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [b, a, Color.lerp(a, Colors.black, 0.45)!],
            stops: const [0, 0.55, 1],
          ).createShader(all),
      );
      // Cera más clara por dentro: da espesor de vidrio con luz abajo.
      c.drawPath(
        wax(0.89, 1.6),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(b, Colors.white, 0.35)!.withValues(alpha: 0.75),
              a.withValues(alpha: 0),
            ],
          ).createShader(all),
      );
      c.drawArc(
        Rect.fromCircle(center: m, radius: r * 0.875),
        math.pi * 1.1,
        math.pi * 0.28,
        false,
        _line(Colors.white, r * 0.035, 0.55),
      );
      return;
    }
    // La portada se hunde en la cera: sombra en el borde de adentro.
    c.drawPath(
      cut,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withValues(alpha: 0),
            Colors.black.withValues(alpha: 0.38),
          ],
          stops: const [0.86, 1],
        ).createShader(box),
    );
    c.drawPath(cut, _line(Color.lerp(a, Colors.black, 0.5)!, r * 0.014, 0.8));
  }

  // ── Engranajes ──
  void _gears(Canvas c, Offset m, double r, Rect box) {
    final brass = o.color;
    final dark = o.skin.fx.ink ?? Color.lerp(brass, Colors.black, 0.35)!;
    final whole = Rect.fromCircle(center: m, radius: r);
    final rr = box.width / 2;
    if (layer == _Layer.back) {
      _objShadow(c, _objCircle(m, r * 0.9), r, a: 0.6);
      return;
    }
    if (layer == _Layer.turn) {
      final body = _objCut(
        _teeth(m, r * 0.97, r * 0.88, 36),
        _objCircle(m, rr),
      );
      c.drawPath(
        body.shift(Offset(r * 0.008, r * 0.014)),
        _fill(Color.lerp(dark, Colors.black, 0.6)!),
      );
      // Tono parejo: al girar, un degradado diagonal giraría la luz.
      c.drawPath(
        body,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Color.lerp(brass, Colors.black, 0.4)!,
              brass,
              Color.lerp(brass, Colors.white, 0.25)!,
              dark,
            ],
            stops: const [0.74, 0.84, 0.9, 1],
          ).createShader(whole),
      );
      c.drawCircle(m, r * 0.855, _line(Colors.black, r * 0.008, 0.45));
      return;
    }
    // Bisel fijo de la portada, atornillado.
    final bezel = _objCut(_objCircle(m, r * 0.815), _objCircle(m, rr * 0.985));
    c.drawPath(
      bezel.shift(Offset(r * 0.01, r * 0.02)),
      _fill(Colors.black, 0.4),
    );
    c.drawPath(bezel, _objMetal(whole.deflate(r * 0.19), brass));
    c.drawCircle(m, r * 0.815, _line(Colors.black, r * 0.006, 0.5));
    c.drawCircle(m, rr * 0.985, _line(Colors.black, r * 0.012, 0.55));
    for (var i = 0; i < 8; i++) {
      _objScrew(
        c,
        _polar(m, r * 0.743, math.pi / 8 + i * math.pi / 4),
        r * 0.026,
        Color.lerp(brass, Colors.white, 0.25)!,
        i * 1.3 + 0.4,
      );
    }
  }

  /// Corona dentada: dientes trapezoidales y parejos.
  static Path _teeth(Offset m, double out, double inn, int n) {
    final p = Path();
    for (var i = 0; i < n; i++) {
      final b = i * 2 * math.pi / n, w = 2 * math.pi / n;
      for (final (k, d) in [
        (inn, 0.0),
        (out, 0.16),
        (out, 0.46),
        (inn, 0.62),
      ]) {
        final q = _polar(m, k, b + d * w);
        i == 0 && d == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
      }
    }
    return p..close();
  }

  // ── Sol ──
  void _sun(Canvas c, Offset m, double r, Rect box, Path cut) {
    final a = o.color, b = o.second;
    final whole = Rect.fromCircle(center: m, radius: r);
    if (layer == _Layer.back) {
      _BgPainter._glow(c, m, r * 1.2, a, (0.42 * o.amount).clamp(0, 0.8));
      return;
    }
    if (layer == _Layer.turn) {
      const n = 24;
      for (var i = 0; i < n; i++) {
        final long = i.isEven;
        final ang = i * 2 * math.pi / n;
        final tip = _polar(m, r * (long ? 0.985 : 0.89), ang);
        final p = _polar(m, r * 0.74, ang - math.pi / n * 0.92);
        final q = _polar(m, r * 0.74, ang + math.pi / n * 0.92);
        final ray = Path()
          ..moveTo(p.dx, p.dy)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(q.dx, q.dy)
          ..close();
        c.drawPath(
          ray,
          Paint()
            ..shader = RadialGradient(
              colors: long
                  ? [a, Color.lerp(a, Colors.white, 0.35)!]
                  : [Color.lerp(b, a, 0.25)!, b],
              stops: const [0.74, 1],
            ).createShader(whole),
        );
      }
      return;
    }
    // Aro esmaltado que separa la portada de los rayos.
    c.drawCircle(
      m,
      r * 0.745,
      _objMetal(whole, Color.lerp(a, Colors.white, 0.3)!, contrast: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.05,
    );
    c.drawPath(cut, _line(Colors.black, r * 0.01, 0.3));
  }

  // ── Laureles ──
  void _laurels(Canvas c, Offset m, double r, Rect box, Path cut) {
    final gold = o.color;
    final whole = Rect.fromCircle(center: m, radius: r);
    if (layer == _Layer.back) {
      _objShadow(c, _objCircle(m, r * 0.78), r, a: 0.5);
      // Corona: dos ramas que nacen abajo y casi se tocan arriba.
      for (final dir in [-1.0, 1.0]) {
        c.drawArc(
          Rect.fromCircle(center: m, radius: r * 0.86),
          math.pi / 2 - dir * 0.06,
          -dir * 2.75,
          false,
          _line(Color.lerp(gold, Colors.black, 0.3)!, r * 0.014),
        );
        const n = 17;
        for (var i = 0; i < n; i++) {
          final ang = math.pi / 2 - dir * (0.16 + i * 0.16);
          final tangent = ang - dir * math.pi / 2;
          final at = _polar(m, r * 0.86, ang);
          final len = r * (0.17 - 0.045 * i / n);
          _objLeaf(c, at, len, tangent - dir * 0.5, gold);
          _objLeaf(
            c,
            at,
            len * 0.92,
            tangent + dir * 0.55,
            Color.lerp(gold, Colors.black, 0.14)!,
          );
        }
      }
      return;
    }
    // Marco de moneda: dos cantos y un cordón de perlas.
    c.drawCircle(
      m,
      r * 0.74,
      _objMetal(whole, gold)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.075,
    );
    for (var i = 0; i < 72; i++) {
      c.drawCircle(
        _polar(m, r * 0.74, i * math.pi / 36),
        r * 0.011,
        _fill(Color.lerp(gold, Colors.white, 0.55)!),
      );
    }
    c.drawCircle(m, r * 0.778, _line(Colors.black, r * 0.006, 0.4));
    c.drawCircle(m, r * 0.702, _line(Colors.black, r * 0.01, 0.45));
  }

  // ── Burbuja ──
  void _orb(Canvas c, Offset m, double r, Rect box, Path cut) {
    if (layer == _Layer.back) {
      _objShadow(
        c,
        _objCircle(m, r * 0.93),
        r,
        a: 0.3,
        tint: const Color(0xFF05405C),
      );
      c.drawCircle(m, r * 0.95, _fill(Colors.white, 0.9));
      return;
    }
    c.drawPath(
      cut,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withValues(alpha: 0),
            Color.lerp(o.color, Colors.black, 0.5)!.withValues(alpha: 0.5),
          ],
          stops: const [0.8, 1],
        ).createShader(box),
    );
    // Luz que rebota abajo.
    c.drawArc(
      box.deflate(r * 0.06),
      math.pi * 0.22,
      math.pi * 0.56,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = r * 0.05
        ..color = Colors.white.withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.02),
    );
    // Brillo superior: medialuna que respeta el centro de la imagen.
    final gloss = Path.combine(
      PathOperation.difference,
      _objCircle(m, r * 0.86),
      Path()..addOval(
        Rect.fromCenter(
          center: m + Offset(0, r * 0.5),
          width: r * 2.5,
          height: r * 2.2,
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
            Colors.white.withValues(alpha: 0.8),
            Colors.white.withValues(alpha: 0.18),
          ],
        ).createShader(gloss.getBounds()),
    );
    c.drawCircle(
      m,
      r * 0.925,
      _objMetal(box, const Color(0xFFCFE9F5), contrast: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.05,
    );
    c.drawCircle(m, r * 0.95, _line(o.color, r * 0.008, 0.45));
  }

  // ── Papel ──
  void _paper(Canvas c, Offset m, double r, Rect box) {
    if (layer == _Layer.back) {
      final mat = const _TornBorder().getOuterPath(
        Rect.fromCircle(center: m, radius: r * 0.93),
      );
      _objShadow(c, mat, r, a: 0.3, tint: const Color(0xFF3B2F16));
      c.drawPath(
        mat,
        _objTone(
          Rect.fromCircle(center: m, radius: r),
          const Color(0xFFFFFDF5),
          const Color(0xFFF1E8D2),
        ),
      );
      // Hendidura de la plancha alrededor de la estampa.
      c.drawRect(
        box.inflate(r * 0.035),
        _line(const Color(0xFFB9AB86), r * 0.006, 0.7),
      );
      return;
    }
    // Una ramita prensada, abajo a la izquierda.
    final from = Offset(m.dx - r * 0.9, m.dy + r * 0.98);
    Offset at(double k) => Offset(
      from.dx + r * 0.42 * k * k + r * 0.02 * k,
      from.dy - r * 0.78 * k + r * 0.1 * k * k,
    );
    final stem = Path()..moveTo(from.dx, from.dy);
    for (var i = 1; i <= 12; i++) {
      stem.lineTo(at(i / 12).dx, at(i / 12).dy);
    }
    final green = o.color, soft = o.second;
    c.drawPath(
      stem.shift(Offset(r * 0.012, r * 0.02)),
      _line(Colors.black, r * 0.016, 0.16),
    );
    c.drawPath(stem, _line(Color.lerp(green, Colors.black, 0.2)!, r * 0.014));
    for (var i = 1; i <= 7; i++) {
      final q = at(i / 7.4);
      final len = r * (0.2 - i * 0.013);
      final dir = -math.pi / 2 + 0.12 * i;
      _objLeaf(c, q, len, dir - 0.85, i.isEven ? soft : green);
      _objLeaf(c, q, len, dir + 0.85, i.isEven ? green : soft);
    }
    _objLeaf(c, at(1), r * 0.12, -0.8, soft);
  }

  // ── Figuras ──
  void _bauhaus(Canvas c, double w, Rect box) {
    const ink = Color(0xFF1B1B1B), red = Color(0xFFD0342C);
    const yellow = Color(0xFFF2B705), blue = Color(0xFF1F4E9E);
    const paper = Color(0xFFFBF8EE);
    final g = w * 0.02; // filete entre módulos
    final all = Rect.fromLTWH(0, 0, w, w);
    if (layer == _Layer.front) {
      c.drawRect(box.inflate(g / 2), _line(ink, g)..strokeCap = StrokeCap.butt);
      return;
    }
    _objShadow(c, Path()..addRect(all), w / 2, a: 0.26);
    c.drawRect(all, _fill(ink));
    final x0 = box.right + g, x1 = w - g, col = x1 - x0;
    final y0 = box.top, y1 = box.bottom;
    // Columna derecha: medio círculo, cuadrado y listones.
    final a1 = Rect.fromLTRB(x0, y0, x1, y0 + col * 2);
    c.drawRect(a1, _fill(paper));
    c
      ..save()
      ..clipRect(a1)
      ..drawCircle(Offset(x0, a1.center.dy), col, _fill(yellow))
      ..restore();
    final a2 = Rect.fromLTRB(x0, a1.bottom + g, x1, a1.bottom + g + col);
    c.drawRect(a2, _fill(red));
    final a3 = Rect.fromLTRB(x0, a2.bottom + g, x1, y1);
    c.drawRect(a3, _fill(paper));
    final n = 5, step = a3.height / (n * 2 - 1);
    for (var i = 0; i < n; i++) {
      c.drawRect(
        Rect.fromLTWH(x0, a3.top + i * step * 2, col, step),
        _fill(ink),
      );
    }
    // Fila de abajo: triángulos, círculo y barra.
    final t0 = box.bottom + g, t1 = w - g, h = t1 - t0;
    final b1 = Rect.fromLTRB(box.left, t0, box.left + h * 2, t1);
    c.drawRect(b1, _fill(blue));
    for (var i = 0; i < 2; i++) {
      c.drawPath(
        Path()..addPolygon([
          Offset(b1.left + i * h, t1),
          Offset(b1.left + (i + 1) * h, t1),
          Offset(b1.left + (i + 1) * h, t0),
        ], true),
        _fill(paper),
      );
    }
    final b2 = Rect.fromLTRB(b1.right + g, t0, b1.right + g + h, t1);
    c.drawRect(b2, _fill(paper));
    c.drawCircle(b2.center, h * 0.36, _fill(red));
    c.drawRect(Rect.fromLTRB(b2.right + g, t0, box.right, t1), _fill(yellow));
    final b4 = Rect.fromLTRB(x0, t0, x1, t1);
    c.drawRect(b4, _fill(blue));
    c.drawArc(
      Rect.fromCircle(center: b4.bottomRight, radius: col),
      math.pi,
      math.pi / 2,
      true,
      _fill(paper),
    );
  }

  // ── Invernadero ──
  void _greenhouse(Canvas c, double w, Rect box) {
    final r = w / 2;
    Path arch(double grow) {
      final q = box.inflate(grow);
      return Path()..addRRect(
        RRect.fromRectAndCorners(
          q,
          topLeft: Radius.elliptical(q.width / 2, w * 0.3 + grow),
          topRight: Radius.elliptical(q.width / 2, w * 0.3 + grow),
        ),
      );
    }

    const wood = Color(0xFF8A6239);
    if (layer == _Layer.back) {
      _objShadow(c, arch(r * 0.07), r, a: 0.55);
      return;
    }
    // Vidrio: dos reflejos en diagonal, suaves.
    c
      ..save()
      ..clipPath(arch(0));
    for (final (x, k) in [(0.12, 0.16), (0.36, 0.06)]) {
      c.drawPath(
        Path()..addPolygon([
          Offset(box.left + box.width * (x + 0.34), box.top),
          Offset(box.left + box.width * (x + 0.34 + k), box.top),
          Offset(box.left + box.width * (x - 0.3 + k), box.bottom),
          Offset(box.left + box.width * (x - 0.3), box.bottom),
        ], true),
        _fill(Colors.white, 0.07),
      );
    }
    c.restore();
    final frame = _objCut(arch(r * 0.07), arch(0));
    c.drawPath(
      frame,
      _objTone(
        box,
        Color.lerp(wood, Colors.white, 0.22)!,
        Color.lerp(wood, Colors.black, 0.45)!,
      ),
    );
    c.drawPath(arch(r * 0.07), _line(Colors.black, r * 0.008, 0.4));
    c.drawPath(arch(r * 0.035), _line(Colors.black, r * 0.006, 0.25));
    c.drawPath(arch(0), _line(Colors.black, r * 0.012, 0.45));
    // Zócalo.
    final sill = RRect.fromLTRBR(
      box.left - r * 0.12,
      box.bottom + r * 0.02,
      box.right + r * 0.12,
      box.bottom + r * 0.13,
      Radius.circular(r * 0.02),
    );
    c.drawRRect(
      sill.shift(Offset(r * 0.01, r * 0.025)),
      _fill(Colors.black, 0.35),
    );
    c.drawRRect(
      sill,
      _objTone(
        sill.outerRect,
        Color.lerp(wood, Colors.white, 0.28)!,
        Color.lerp(wood, Colors.black, 0.35)!,
      ),
    );
    // Dos matas de helecho apoyadas en el zócalo.
    for (final (x, dir, k) in [(box.left, -1.0, 1.0), (box.right, 1.0, 0.82)]) {
      final foot = Offset(x + dir * r * 0.02, box.bottom + r * 0.03);
      for (final (bend, len) in [(-0.62, 0.5), (0.5, 0.44), (-0.1, 0.62)]) {
        final tone = Color.lerp(
          o.color,
          const Color(0xFF1F5C3A),
          bend == -0.1 ? 0.25 : 0.6,
        )!;
        const n = 9;
        for (var i = 1; i <= n; i++) {
          final f = i / n;
          final ang = -math.pi / 2 + bend * (0.4 + f);
          final q = foot + _polar(Offset.zero, r * len * k * f, ang);
          final l = r * 0.17 * k * (1.08 - f * 0.8);
          _objLeaf(c, q, l, ang - 0.95, tone);
          _objLeaf(c, q, l, ang + 0.95, tone);
        }
      }
    }
  }

  // ── Fotograma ──
  void _film(Canvas c, double w, Rect box) {
    final strip = Rect.fromLTRB(0, 0, w, w);
    if (layer == _Layer.back) {
      final p = Path()
        ..fillType = PathFillType.evenOdd
        ..addRRect(RRect.fromRectAndRadius(strip, Radius.circular(w * 0.008)));
      // Ocho perforaciones por cuadro, redondeadas como en el 35 mm.
      final step = w / 8;
      for (var i = 0; i < 8; i++) {
        for (final x in [w * 0.055, w * 0.945]) {
          p.addRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset(x, step * (i + 0.5)),
                width: w * 0.052,
                height: w * 0.07,
              ),
              Radius.circular(w * 0.014),
            ),
          );
        }
      }
      _objShadow(c, Path()..addRect(strip), w / 2, a: 0.6);
      // Luz que pasa por las perforaciones, como sobre una mesa de montaje.
      c.drawRect(strip.deflate(w * 0.02), _fill(const Color(0xFFCFCBC0)));
      c.drawPath(
        p,
        _objTone(strip, const Color(0xFF33302D), const Color(0xFF100F0E)),
      );
      // Los cuadros vecinos asoman arriba y abajo.
      for (final q in [
        Rect.fromLTRB(box.left, 0, box.right, box.top - w * 0.035),
        Rect.fromLTRB(box.left, box.bottom + w * 0.035, box.right, w),
      ]) {
        c.drawRect(
          q,
          _objTone(q, const Color(0xFF6B6965), const Color(0xFF3C3A38)),
        );
      }
      // Números de borde de la película.
      for (final (txt, y) in [('24', 0.3), ('24A', 0.72)]) {
        final tp = TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
            text: txt,
            style: TextStyle(
              fontFamily: 'ShareTechMono',
              fontSize: w * 0.026,
              color: const Color(0xFFD9A441),
            ),
          ),
        )..layout();
        c
          ..save()
          ..translate(w * 0.103, w * y)
          ..rotate(math.pi / 2);
        tp.paint(c, Offset(0, -tp.height / 2));
        c.restore();
        tp.dispose();
      }
      return;
    }
    c.drawRect(box, _line(Colors.black, w * 0.008, 0.8));
    // Brillo del acetato, en una esquina.
    c
      ..save()
      ..clipRect(box)
      ..drawPath(
        Path()..addPolygon([
          box.topLeft,
          Offset(box.left + box.width * 0.5, box.top),
          Offset(box.left, box.top + box.height * 0.62),
        ], true),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.center,
            colors: [
              Colors.white.withValues(alpha: 0.2),
              Colors.white.withValues(alpha: 0.02),
            ],
          ).createShader(box),
      )
      ..restore();
  }

  // ── Holograma ──
  void _hologram(Canvas c, double r, Rect box, Path cut) {
    final a = o.color;
    Path plate(double grow) => BeveledRectangleBorder(
      borderRadius: BorderRadius.only(
        topLeft: Radius.circular(r * 0.14 + grow * 0.6),
        bottomRight: Radius.circular(r * 0.14 + grow * 0.6),
      ),
    ).getOuterPath(box.inflate(grow));
    if (layer == _Layer.back) {
      c.drawPath(
        plate(r * 0.08),
        Paint()
          ..color = a.withValues(alpha: 0.4)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.09),
      );
      c.drawPath(
        plate(r * 0.09),
        _objTone(
          box,
          Color.lerp(const Color(0xFF0B1420), a, 0.2)!,
          const Color(0xFF05080F),
        ),
      );
      c.drawPath(plate(r * 0.09), _line(a, r * 0.01, 0.9));
      return;
    }
    // Barrido fino de emisor y filo de vidrio.
    c
      ..save()
      ..clipPath(cut);
    for (var y = box.top; y < box.bottom; y += 4) {
      c.drawRect(Rect.fromLTWH(box.left, y, box.width, 1), _fill(a, 0.1));
    }
    c.drawPath(
      Path()..addPolygon([
        box.topLeft,
        Offset(box.left + box.width * 0.44, box.top),
        Offset(box.left, box.top + box.height * 0.6),
      ], true),
      _fill(Colors.white, 0.08),
    );
    c.restore();
    c.drawPath(cut, _line(a, r * 0.008, 0.6));
    // Escuadras gruesas en las dos esquinas rectas del marco.
    final q = box.inflate(r * 0.09);
    for (final (p, sx, sy) in [(q.topRight, -1, 1), (q.bottomLeft, 1, -1)]) {
      c.drawPath(
        Path()
          ..moveTo(p.dx + sx * r * 0.28, p.dy)
          ..lineTo(p.dx, p.dy)
          ..lineTo(p.dx, p.dy + sy * r * 0.28),
        _line(a, r * 0.028)..strokeCap = StrokeCap.butt,
      );
    }
  }

  // ── Terminal ──
  void _terminal(Canvas c, double w, Rect box) {
    if (layer != _Layer.back) return;
    final a = o.color;
    final win = Rect.fromLTRB(
      w * 0.01,
      w * 0.01,
      w * 0.99,
      box.bottom + w * 0.02,
    );
    c.drawRect(
      win,
      Paint()
        ..color = a.withValues(alpha: 0.22)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.03),
    );
    c.drawRect(win, _fill(const Color(0xFF021006)));
    c.drawRect(win, _line(a, 1.5)..strokeCap = StrokeCap.butt);
    final y = (win.top + box.top) / 2;
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: 'portada.img',
        style: TextStyle(
          fontFamily: 'ShareTechMono',
          fontSize: w * 0.04,
          color: a,
        ),
      ),
    )..layout();
    tp.paint(c, Offset(box.left, y - tp.height / 2));
    tp.dispose();
    // Botones de ventana: minimizar, agrandar, cerrar.
    final u = w * 0.028;
    final p = _line(a, 1.5)..strokeCap = StrokeCap.butt;
    final x = box.right - u;
    c
      ..drawLine(Offset(x - u * 4, y + u / 2), Offset(x - u * 3, y + u / 2), p)
      ..drawRect(Rect.fromLTWH(x - u * 2, y - u / 2, u, u), p)
      ..drawLine(Offset(x, y - u / 2), Offset(x + u, y + u / 2), p)
      ..drawLine(Offset(x + u, y - u / 2), Offset(x, y + u / 2), p);
  }

  /// Glifos inventados: un trazo vertical con una o dos ramas.
  static Path _rune(int i, double r) {
    final p = Path()
      ..moveTo(0, -r)
      ..lineTo(0, r);
    switch (i % 5) {
      case 0:
        p
          ..moveTo(0, -r)
          ..lineTo(r * 0.8, -r * 0.3)
          ..lineTo(0, r * 0.2);
      case 1:
        p
          ..moveTo(-r * 0.7, -r * 0.4)
          ..lineTo(0, r * 0.1)
          ..lineTo(r * 0.7, -r * 0.4);
      case 2:
        p
          ..moveTo(0, -r * 0.5)
          ..lineTo(r * 0.8, 0)
          ..moveTo(0, r * 0.1)
          ..lineTo(r * 0.8, r * 0.6);
      case 3:
        p
          ..moveTo(-r * 0.7, 0)
          ..lineTo(0, -r * 0.7)
          ..lineTo(r * 0.7, 0)
          ..lineTo(0, r * 0.7)
          ..close();
      case _:
        p
          ..moveTo(-r * 0.7, r * 0.8)
          ..lineTo(r * 0.7, -r * 0.8);
    }
    return p;
  }

  @override
  bool shouldRepaint(_CorePainter old) =>
      old.t != t || old.layer != layer || old.o != o;
}

/// Piñón chico que engrana con la corona del Steampunk.
class _PinionPainter extends CustomPainter {
  _PinionPainter(this.o);
  final SkinOpts o;

  @override
  void paint(Canvas c, Size s) {
    final m = s.center(Offset.zero), r = s.width / 2;
    final brass = Color.lerp(o.second, o.color, 0.35)!;
    final box = Rect.fromCircle(center: m, radius: r);
    var body = _CorePainter._teeth(m, r * 0.98, r * 0.74, 12);
    for (var i = 0; i < 5; i++) {
      body = _objCut(
        body,
        _objCircle(_polar(m, r * 0.45, i * 2 * math.pi / 5), r * 0.13),
      );
    }
    _objShadow(c, body, r, a: 0.5);
    c.drawPath(
      body,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(brass, Colors.white, 0.2)!,
            brass,
            Color.lerp(brass, Colors.black, 0.4)!,
          ],
          stops: const [0.1, 0.65, 1],
        ).createShader(box),
    );
    c.drawCircle(m, r * 0.66, _line(Colors.black, r * 0.025, 0.35));
    _objScrew(c, m, r * 0.17, Color.lerp(brass, Colors.white, 0.3)!, 0.7);
  }

  @override
  bool shouldRepaint(_PinionPainter old) => old.o != o;
}
