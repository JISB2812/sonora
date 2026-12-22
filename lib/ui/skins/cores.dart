part of '../player_skins.dart';

// Objetos centrales sumados en v1.42: la portada recortada con una forma,
// más un dibujo detrás y otro delante.

class _CoreCover extends StatelessWidget {
  const _CoreCover(this.o, this.cover, this.size, this.playing, this.t);
  final SkinOpts o;
  final Widget cover;
  final double size;
  final bool playing;
  final double t;

  @override
  Widget build(BuildContext context) {
    // Tamaño de la portada, forma y giro (radianes) de cada objeto.
    final spin = playing ? t : 0.0;
    final (double k, ShapeBorder shape, double turn) = switch (o.core) {
      SkinCore.cd => (0.92, const CircleBorder(), spin * 0.9),
      SkinCore.runas => (0.52, const StarBorder.polygon(sides: 6), 0.0),
      SkinCore.estallido => (0.62, const CircleBorder(), spin * 1.2),
      SkinCore.atomo => (0.5, const CircleBorder(), 0.0),
      SkinCore.lava => (0.6, const CircleBorder(), 0.0),
      SkinCore.engranajes => (0.56, const CircleBorder(), 0.0),
      SkinCore.sol => (0.6, const CircleBorder(), 0.0),
      SkinCore.laureles => (
        0.62,
        const StarBorder.polygon(sides: 8, rotation: 22.5),
        0.0,
      ),
      SkinCore.papel => (0.72, const _TornBorder(), -0.02),
      SkinCore.burbuja => (0.76, const CircleBorder(), 0.0),
      SkinCore.geometria => (0.6, const RoundedRectangleBorder(), 0.0),
      SkinCore.invernadero => (
        0.7,
        const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(400)),
        ),
        0.0,
      ),
      SkinCore.fotograma => (0.74, const RoundedRectangleBorder(), 0.0),
      SkinCore.abanico => (
        0.62,
        BeveledRectangleBorder(borderRadius: BorderRadius.circular(size * 0.1)),
        0.0,
      ),
      _ => (0.84, const RoundedRectangleBorder(), 0.0),
    };
    Widget art = ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: SizedBox.square(dimension: size * k, child: cover),
    );
    if (o.core == SkinCore.fotograma) {
      art = ColorFiltered(colorFilter: _bw, child: art);
    }
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _CorePainter(o, t, playing, front: false),
          ),
          Transform.rotate(angle: turn, child: art),
          IgnorePointer(
            child: CustomPaint(
              size: Size.square(size),
              painter: _CorePainter(o, t, playing, front: true),
            ),
          ),
        ],
      ),
    );
  }
}

/// Blanco y negro con contraste de película.
const _bw = ColorFilter.matrix([
  0.36, 0.72, 0.12, 0, -18, //
  0.36, 0.72, 0.12, 0, -18,
  0.36, 0.72, 0.12, 0, -18,
  0, 0, 0, 1, 0,
]);

/// Borde de papel rasgado a mano.
class _TornBorder extends ShapeBorder {
  const _TornBorder();

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect r, {TextDirection? textDirection}) {
    final rnd = math.Random(19);
    final p = Path();
    const n = 26;
    final d = r.shortestSide * 0.022;
    double j() => rnd.nextDouble() * d;
    p.moveTo(r.left + j(), r.top + j());
    for (var i = 1; i <= n; i++) {
      p.lineTo(r.left + r.width * i / n - j(), r.top + j());
    }
    for (var i = 1; i <= n; i++) {
      p.lineTo(r.right - j(), r.top + r.height * i / n - j());
    }
    for (var i = 1; i <= n; i++) {
      p.lineTo(r.right - r.width * i / n + j(), r.bottom - j());
    }
    for (var i = 1; i < n; i++) {
      p.lineTo(r.left + j(), r.bottom - r.height * i / n + j());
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

class _CorePainter extends CustomPainter {
  _CorePainter(this.o, this.t, this.playing, {required this.front});
  final SkinOpts o;
  final double t;
  final bool playing, front;

  @override
  void paint(Canvas c, Size s) {
    final a = o.color, b = o.second;
    final m = s.center(Offset.zero);
    final r = s.width / 2;
    final sp = playing ? t : t * 0.12;
    // Golpe simulado: el audio no se analiza.
    final beat = playing ? math.pow(1 - (t * 2 % 1), 2).toDouble() : 0.0;
    switch (o.core) {
      case SkinCore.cd:
        if (!front) {
          c.drawCircle(
            m + Offset(0, r * 0.05),
            r * 0.94,
            Paint()
              ..color = Colors.black.withValues(alpha: 0.28)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.08),
          );
          return;
        }
        final rect = Rect.fromCircle(center: m, radius: r * 0.92);
        // Arcoíris del reflejo, que gira más lento que el disco.
        c.drawCircle(
          m,
          r * 0.92,
          Paint()
            ..shader = SweepGradient(
              transform: GradientRotation(sp * 0.5),
              colors: const [
                Color(0x00FFFFFF),
                Color(0x66FF8AD8),
                Color(0x66FFF38A),
                Color(0x668AFFC7),
                Color(0x668AC6FF),
                Color(0x00FFFFFF),
                Color(0x00FFFFFF),
                Color(0x59FFFFFF),
                Color(0x00FFFFFF),
              ],
            ).createShader(rect),
        );
        c.drawCircle(m, r * 0.92, _line(Colors.white, 2, 0.8));
        c.drawCircle(m, r * 0.2, _fill(Colors.white, 0.55));
        c.drawCircle(m, r * 0.2, _line(const Color(0xFF8FA3B8), 1.5));
        c.drawCircle(m, r * 0.075, _fill(const Color(0xFF20242C)));
      case SkinCore.runas:
        if (front) {
          final hex = const StarBorder.polygon(sides: 6)
              .getOuterPath(Rect.fromCircle(center: m, radius: r * 0.52));
          c.drawPath(hex, _line(a, 3));
          c.drawPath(hex, _line(a, 9, 0.22));
          return;
        }
        // Aura y lenguas de fuego alrededor.
        _BgPainter._glow(c, m, r, b, 0.45 + 0.2 * beat);
        for (var i = 0; i < 26; i++) {
          final ang = i * 2 * math.pi / 26;
          final l =
              r *
              (0.04 +
                  0.07 * (math.sin(t * 3 + i * 1.9) + 1) / 2 +
                  0.03 * beat) *
              o.amount;
          final p = _polar(m, r * 0.86, ang - 0.07);
          final q = _polar(m, r * 0.86, ang + 0.07);
          final tip = _polar(m, r * 0.86 + l, ang + 0.05 * math.sin(t * 2 + i));
          c.drawPath(
            Path()
              ..moveTo(p.dx, p.dy)
              ..lineTo(tip.dx, tip.dy)
              ..lineTo(q.dx, q.dy)
              ..close(),
            _fill(b, 0.55),
          );
        }
        // Dos anillos de runas en sentidos opuestos.
        for (final (rr, dir, n) in [(0.80, 0.22, 24), (0.64, -0.3, 16)]) {
          c.drawCircle(m, r * (rr + 0.055), _line(a, 1.6, 0.9));
          c.drawCircle(m, r * (rr - 0.055), _line(a, 1, 0.7));
          for (var i = 0; i < n; i++) {
            final ang = sp * dir + i * 2 * math.pi / n;
            c
              ..save()
              ..translate(
                m.dx + r * rr * math.cos(ang),
                m.dy + r * rr * math.sin(ang),
              )
              ..rotate(ang + math.pi / 2);
            c.drawPath(
              _rune(i, r * 0.034),
              _line(i % 4 == 0 ? Colors.white : a, 1.5, 0.95),
            );
            c.restore();
          }
        }
        for (final flip in [0.0, math.pi]) {
          final tri = Path();
          for (var i = 0; i < 3; i++) {
            final q = _polar(
              m,
              r * 0.585,
              flip - math.pi / 2 + sp * 0.08 + i * 2 * math.pi / 3,
            );
            i == 0 ? tri.moveTo(q.dx, q.dy) : tri.lineTo(q.dx, q.dy);
          }
          c.drawPath(tri..close(), _line(b, 1.2, 0.7));
        }
      case SkinCore.estallido:
        const ink = Color(0xFF141414);
        if (front) {
          c.drawCircle(m, r * 0.62, _line(ink, r * 0.03));
          c.drawCircle(m, r * 0.09, _fill(const Color(0xFFFBF7EC)));
          c.drawCircle(m, r * 0.09, _line(ink, 3));
          // Brillo plano de dibujo animado.
          c.drawArc(
            Rect.fromCircle(center: m, radius: r * 0.5),
            -2.5,
            0.7,
            false,
            _line(Colors.white, r * 0.05, 0.75),
          );
          return;
        }
        for (final (rr, col, off) in [
          (0.99, ink, 0.0),
          (0.95, b, 0.0),
          (0.82, a, 0.13),
          (0.72, const Color(0xFFFFE36B), 0.26),
        ]) {
          const n = 17;
          final p = Path();
          for (var i = 0; i < n * 2; i++) {
            final ang = off + i * math.pi / n + (t * 6).floor() % 2 * 0.05;
            final jag = 0.9 + 0.1 * math.sin(i * 7.3);
            final q = _polar(
              m,
              r * rr * (i.isEven ? jag + 0.04 * beat : 0.78),
              ang,
            );
            i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
          }
          p.close();
          c.drawPath(p, _fill(col));
          if (col != ink) c.drawPath(p, _line(ink, 2.4));
        }
      case SkinCore.atomo:
        if (front) {
          c.drawCircle(m, r * 0.5, _line(a, 2.5));
          return;
        }
        _BgPainter._glow(c, m, r, a, 0.4);
        for (var i = 0; i < 72; i++) {
          final ang = i * math.pi / 36;
          c.drawLine(
            _polar(m, r * 0.98, ang),
            _polar(m, r * (i % 6 == 0 ? 0.91 : 0.95), ang),
            _line(i % 6 == 0 ? b : a, 1.4, 0.7),
          );
        }
        for (var i = 0; i < 3; i++) {
          c
            ..save()
            ..translate(m.dx, m.dy)
            ..rotate(i * math.pi / 3 + 0.25);
          final orbit = Rect.fromCenter(
            center: Offset.zero,
            width: r * 1.78,
            height: r * 0.74,
          );
          c.drawOval(orbit, _line(a, 1.6, 0.75));
          final ang = sp * (0.9 + i * 0.25) + i * 2.1;
          final e = Offset(
            orbit.width / 2 * math.cos(ang),
            orbit.height / 2 * math.sin(ang),
          );
          _BgPainter._glow(c, e, r * 0.09, b, 0.8);
          c.drawCircle(e, r * 0.03, _fill(b));
          c.restore();
        }
      case SkinCore.lava:
        if (front) {
          c.drawCircle(m, r * 0.6, _line(b, 3, 0.8));
          return;
        }
        // Una masa con el borde ondulante y gotas que la orbitan.
        final f = sp * (0.4 + 0.6 * o.amount);
        for (final (k, al) in [(0.92, 0.35), (0.80, 0.85)]) {
          final p = Path();
          for (var i = 0; i <= 60; i++) {
            final ang = i * 2 * math.pi / 60;
            final q = _polar(
              m,
              r *
                  k *
                  (0.93 +
                      0.045 * math.sin(ang * 3 + f) +
                      0.035 * math.sin(ang * 5 - f * 1.4)),
              ang,
            );
            i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
          }
          c.drawPath(
            p..close(),
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  b.withValues(alpha: al),
                  a.withValues(alpha: al),
                ],
              ).createShader(Rect.fromCircle(center: m, radius: r)),
          );
        }
        for (var i = 0; i < 6; i++) {
          c.drawCircle(
            _polar(
              m,
              r * (0.88 + 0.07 * math.sin(f * 0.8 + i * 2)),
              f * 0.35 + i * math.pi / 3,
            ),
            r * (0.045 + 0.02 * (i % 3)),
            _fill(i.isEven ? b : a),
          );
        }
      case SkinCore.engranajes:
        final brass = o.skin.fx.ink ?? a;
        if (front) {
          c.drawCircle(m, r * 0.57, _line(brass, r * 0.045));
          c.drawCircle(m, r * 0.6, _line(b, 1.4));
          for (var i = 0; i < 12; i++) {
            c.drawCircle(
              _polar(m, r * 0.57, i * math.pi / 6),
              r * 0.014,
              _fill(b),
            );
          }
          return;
        }
        _gear(c, m, r * 0.84, 28, sp * 0.18, _fill(brass));
        _gear(c, m, r * 0.72, 22, -sp * 0.1, _fill(a, 0.55));
        for (var i = 0; i < 4; i++) {
          final at = _polar(m, r * 0.94, math.pi / 4 + i * math.pi / 2);
          _gear(c, at, r * 0.2, 11, -sp * 0.6 + i, _fill(i.isEven ? a : b));
          c.drawCircle(at, r * 0.035, _fill(const Color(0xFF2A1C0E)));
        }
      case SkinCore.sol:
        if (front) {
          c.drawCircle(m, r * 0.6, _line(const Color(0xFFFFF1C9), 4));
          return;
        }
        _BgPainter._glow(c, m, r, a, (0.6 * o.amount).clamp(0, 1));
        for (var i = 0; i < 16; i++) {
          final ang = sp * 0.12 + i * math.pi / 8;
          final long = i.isEven;
          final tip = _polar(m, r * ((long ? 0.96 : 0.84) + 0.03 * beat), ang);
          final p = _polar(m, r * 0.65, ang - 0.13);
          final q = _polar(m, r * 0.65, ang + 0.13);
          c.drawPath(
            Path()
              ..moveTo(p.dx, p.dy)
              ..lineTo(tip.dx, tip.dy)
              ..lineTo(q.dx, q.dy)
              ..close(),
            _fill(long ? a : b),
          );
        }
      case SkinCore.laureles:
        final gold = b == a ? a : Color.lerp(a, b, 0.3)!;
        if (front) {
          final oct = const StarBorder.polygon(
            sides: 8,
            rotation: 22.5,
          ).getOuterPath(Rect.fromCircle(center: m, radius: r * 0.62));
          c.drawPath(oct, _line(o.skin.fx.ink ?? a, r * 0.05));
          c.drawPath(oct, _line(b, 1.6));
          return;
        }
        for (final dir in [-1.0, 1.0]) {
          final stem = Path();
          for (var i = 0; i <= 14; i++) {
            final ang = math.pi / 2 - dir * (0.12 + i * 0.185);
            final at = _polar(m, r * 0.82, ang);
            i == 0 ? stem.moveTo(at.dx, at.dy) : stem.lineTo(at.dx, at.dy);
            if (i == 0) continue;
            final sway = 0.05 * math.sin(t * 0.8 + i * 0.6);
            final len = r * (0.17 - i * 0.004);
            final tangent = ang - dir * math.pi / 2;
            _leaf(c, at, len, tangent + dir * 0.55 + sway, _fill(gold));
            _leaf(
              c,
              at,
              len * 0.9,
              tangent - dir * 0.5 + sway,
              _fill(gold, 0.72),
            );
          }
          c.drawPath(stem, _line(gold, 2));
        }
      case SkinCore.papel:
        if (!front) {
          final mat = Rect.fromCircle(center: m, radius: r * 0.78);
          final torn = const _TornBorder().getOuterPath(mat);
          c.drawPath(
            torn.shift(Offset(0, r * 0.03)),
            Paint()
              ..color = Colors.black.withValues(alpha: 0.25)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.05),
          );
          c.drawPath(torn, _fill(const Color(0xFFFCF8EA)));
          return;
        }
        // Ramitas en dos esquinas.
        for (final (x, y, base) in [(-0.78, 0.8, -0.8), (0.8, -0.78, 2.35)]) {
          final from = m + Offset(r * x, r * y);
          for (var i = 0; i < 7; i++) {
            final at = from + _polar(Offset.zero, r * 0.07 * i, base);
            final sway = 0.08 * math.sin(t * 0.9 + i);
            _leaf(
              c,
              at,
              r * (0.2 - i * 0.015),
              base - 0.8 + sway,
              _fill(a, 0.9),
            );
            _leaf(
              c,
              at,
              r * (0.2 - i * 0.015),
              base + 0.8 + sway,
              _fill(b, 0.95),
            );
          }
        }
      case SkinCore.burbuja:
        final br = r * (0.86 + 0.012 * math.sin(t * 1.4));
        if (!front) {
          _BgPainter._glow(c, m, r, Colors.white, 0.7);
          c.drawCircle(m, br, _fill(Colors.white, 0.35));
          return;
        }
        c.drawCircle(m, br, _line(Colors.white, 3, 0.95));
        c.drawCircle(m, r * 0.76, _line(a, 1.2, 0.5));
        // Brillo de vidrio en la mitad de arriba.
        final gloss = Rect.fromCenter(
          center: m - Offset(0, r * 0.36),
          width: r * 1.2,
          height: r * 0.72,
        );
        c.drawOval(
          gloss,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: 0.72),
                Colors.white.withValues(alpha: 0.03),
              ],
            ).createShader(gloss),
        );
        for (var i = 0; i < 5; i++) {
          final at = _polar(
            m,
            r * 0.86,
            0.5 + i * 0.32 + 0.05 * math.sin(t + i),
          );
          c.drawCircle(at, r * (0.03 + 0.012 * i), _fill(Colors.white, 0.6));
          c.drawCircle(at, r * (0.03 + 0.012 * i), _line(a, 1, 0.5));
        }
      case SkinCore.geometria:
        const ink = Color(0xFF1B1B1B);
        if (front) {
          c.drawRect(
            Rect.fromCircle(center: m, radius: r * 0.6),
            _line(ink, r * 0.03),
          );
          return;
        }
        final turn = sp * 0.15;
        c.drawCircle(
          m + Offset(r * 0.5, -r * 0.5),
          r * 0.42,
          _fill(const Color(0xFFF2B705)),
        );
        c
          ..save()
          ..translate(m.dx - r * 0.56, m.dy + r * 0.52)
          ..rotate(turn)
          ..drawRect(
            Rect.fromCenter(
              center: Offset.zero,
              width: r * 0.5,
              height: r * 0.5,
            ),
            _fill(const Color(0xFFD62828)),
          )
          ..restore();
        final tri = Path();
        final at = m + Offset(r * 0.58, r * 0.56);
        for (var i = 0; i < 3; i++) {
          final q = _polar(at, r * 0.36, -turn + i * 2 * math.pi / 3);
          i == 0 ? tri.moveTo(q.dx, q.dy) : tri.lineTo(q.dx, q.dy);
        }
        c.drawPath(tri..close(), _fill(const Color(0xFF1F4E9E)));
        for (var i = 0; i < 5; i++) {
          c.drawRect(
            Rect.fromLTWH(
              m.dx - r * 0.95,
              m.dy - r * (0.8 - i * 0.07),
              r * 0.5,
              r * 0.03,
            ),
            _fill(ink),
          );
        }
      case SkinCore.invernadero:
        final frame = const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(400)),
        ).getOuterPath(Rect.fromCircle(center: m, radius: r * 0.7));
        if (!front) {
          _BgPainter._glow(c, m, r, a, 0.3);
          return;
        }
        c.drawPath(frame, _line(const Color(0xFF6E5233), r * 0.06));
        c.drawPath(frame, _line(b, 1.5));
        for (final x in [-0.8, 0.8]) {
          for (var i = 0; i < 6; i++) {
            final from = m + Offset(r * x, r * (0.78 - i * 0.13));
            final sway = 0.07 * math.sin(t * 0.9 + i + x);
            final len = r * (0.26 - i * 0.03);
            _leaf(c, from, len, -0.5 + sway, _fill(a, 0.9));
            _leaf(
              c,
              from,
              len,
              math.pi + 0.5 - sway,
              _fill(const Color(0xFF3F8F57), 0.95),
            );
          }
        }
      case SkinCore.fotograma:
        final outer = Rect.fromCenter(
          center: m,
          width: r * 1.92,
          height: r * 1.52,
        );
        if (!front) {
          c.drawRRect(
            RRect.fromRectAndRadius(outer, const Radius.circular(4)),
            _fill(const Color(0xFF050505)),
          );
          // Perforaciones que corren a los costados.
          final step = r * 0.2;
          final off = (sp * r * 0.25) % step;
          c
            ..save()
            ..clipRect(outer);
          for (var y = outer.top - step + off; y < outer.bottom; y += step) {
            for (final x in [outer.left + r * 0.045, outer.right - r * 0.135]) {
              c.drawRRect(
                RRect.fromRectAndRadius(
                  Rect.fromLTWH(x, y + step * 0.25, r * 0.09, step * 0.5),
                  const Radius.circular(2),
                ),
                _fill(const Color(0xFFD8D5CC)),
              );
            }
          }
          c.restore();
          return;
        }
        final pic = Rect.fromCircle(center: m, radius: r * 0.74);
        c.drawRect(pic, _line(a, 2));
        // Sombra de persiana sobre la foto.
        c
          ..save()
          ..clipRect(pic);
        for (var y = pic.top - 10; y < pic.bottom; y += r * 0.17) {
          c.drawPath(
            Path()..addPolygon([
              Offset(pic.left, y + r * 0.12),
              Offset(pic.right, y),
              Offset(pic.right, y + r * 0.055),
              Offset(pic.left, y + r * 0.175),
            ], true),
            _fill(Colors.black, 0.34),
          );
        }
        c.restore();
      case SkinCore.abanico:
        final gold = o.skin.fx.ink ?? a;
        final box = Rect.fromCircle(center: m, radius: r * 0.62);
        final shape = BeveledRectangleBorder(
          borderRadius: BorderRadius.circular(s.width * 0.1),
        );
        if (front) {
          c.drawPath(shape.getOuterPath(box), _line(a, 3));
          c.drawPath(shape.getOuterPath(box.inflate(r * 0.05)), _line(b, 1.2));
          return;
        }
        for (final (ang, z) in [
          (0.0, 1.0),
          (math.pi / 2, 0.8),
          (math.pi, 1.0),
          (-math.pi / 2, 0.8),
        ]) {
          c
            ..save()
            ..translate(m.dx, m.dy)
            ..rotate(ang);
          _fan(
            c,
            Offset(0, -r * 0.58),
            r * 0.38 * z,
            _line(z == 1 ? a : gold, 2),
            rays: 8,
          );
          c.restore();
        }
        final z = (math.sin(t * 0.9) + 1) / 2;
        for (final q in [
          Offset(-r * 0.8, -r * 0.8),
          Offset(r * 0.8, -r * 0.8),
          Offset(-r * 0.8, r * 0.8),
          Offset(r * 0.8, r * 0.8),
        ]) {
          c.drawPath(_diamond(m + q, r * (0.08 + 0.015 * z)), _fill(b));
        }
      case SkinCore.brutal:
        final box = Rect.fromCircle(center: m, radius: r * 0.84);
        if (!front) return;
        c.drawRect(box, _line(a, 2));
        // Marcas de corte y una franja que marca el pulso.
        for (final (x, y) in [(-1, -1), (1, -1), (-1, 1), (1, 1)]) {
          final q = m + Offset(r * 0.92 * x, r * 0.92 * y);
          c.drawLine(q, q - Offset(r * 0.14 * x, 0), _line(a, 2));
          c.drawLine(q, q - Offset(0, r * 0.14 * y), _line(a, 2));
        }
        c.drawRect(
          Rect.fromLTWH(box.left, box.bottom - 8, box.width, 8),
          _fill(a, 0.35 + 0.65 * beat),
        );
      default:
        break;
    }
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
      old.t != t || old.playing != playing || old.o != o;
}
