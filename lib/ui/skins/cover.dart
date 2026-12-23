part of '../player_skins.dart';

// Portada según el estilo: vinilo, casete, póster, papel… Los objetos en
// capas (CD, planeta, engranajes) están en cores.dart.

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
    final s = size;
    final img = CachedNetImage.of(track.thumbHigh);
    Widget image({FilterQuality q = FilterQuality.medium, int? pixel}) => Image(
      image: pixel == null ? img : ResizeImage(img, width: pixel),
      fit: BoxFit.cover,
      filterQuality: q,
      gaplessPlayback: true,
      width: s,
      height: s,
      errorBuilder: (_, _, _) => Image(
        image: CachedNetImage.of(track.thumb),
        fit: BoxFit.cover,
        filterQuality: q,
        width: s,
        height: s,
        // Sin portada: color con una nota (como en el resto de la app).
        errorBuilder: (_, _, _) => Container(
          width: s,
          height: s,
          color: Color.lerp(o.color, Colors.black, 0.45),
          alignment: Alignment.center,
          child: Icon(
            Icons.music_note,
            size: math.min(s * 0.3, 96),
            color: Colors.white70,
          ),
        ),
      ),
    );
    return switch (o.core) {
      SkinCore.vinilo when o.skin.id == 'vinilo' => _Sleeve(
        o,
        image(),
        s,
        playing,
      ),
      SkinCore.vinilo => _Turntable(o, image(), s, playing),
      SkinCore.casete => _Cassette(o, image(), s, playing),
      SkinCore.sakura => _Framed(
        size: s,
        painter: _BlossomPainter(o),
        inset: 0.045,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(s * 0.06),
        ),
        child: image(),
      ),
      SkinCore.poster => _poster(o, image()),
      SkinCore.boya => _PlayClock(
        o,
        playing: playing,
        builder: (_, t, child) => Transform.translate(
          offset: Offset(0, s * 0.012 * math.sin(t * 1.3)),
          child: Transform.rotate(
            angle: 0.008 * math.sin(t * 0.9),
            child: child,
          ),
        ),
        child: _Framed(
          size: s,
          painter: _GlassPainter(o),
          inset: 0.035,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(s * 0.1),
          ),
          child: image(),
        ),
      ),
      // Minimal: la foto sola. Zen: estampa con paspartú.
      SkinCore.limpia => _Framed(
        size: s,
        painter: _MatPainter(o, matted: o.skin.id == 'zen'),
        inset: o.skin.id == 'zen' ? 0.12 : 0.03,
        shape: const RoundedRectangleBorder(),
        child: image(),
      ),
      SkinCore.pixel => _Framed(
        size: s,
        painter: _PixelFramePainter(o),
        inset: 0.075,
        shape: const RoundedRectangleBorder(),
        child: o.variant == 0
            ? image(q: FilterQuality.none, pixel: 64)
            : image(),
      ),
      SkinCore.portada => _Framed(
        size: s,
        painter: _EdgePainter(o),
        inset: 0.03,
        shape: SkinLook.shapeOf(
          o.skin.fx,
          radius: math.max(o.skin.fx.radius, s * 0.045),
        ),
        child: image(),
      ),
      _ => _CoreCover(o, image(), s, playing),
    };
  }

  /// Lámina pegada con cinta. Grunge: la misma, fotocopiada.
  Widget _poster(SkinOpts o, Widget image) {
    final xerox = o.skin.id == 'grunge';
    return Transform.rotate(
      angle: xerox ? -0.03 : 0.022,
      child: _Framed(
        size: size,
        painter: _PosterPainter(o, xerox: xerox),
        inset: 0.075,
        shape: const RoundedRectangleBorder(),
        child: xerox
            ? ColorFiltered(
                colorFilter: const ColorFilter.matrix([
                  0.42, 0.86, 0.16, 0, -46, //
                  0.42, 0.86, 0.16, 0, -46,
                  0.41, 0.84, 0.15, 0, -50,
                  0, 0, 0, 1, 0,
                ]),
                child: image,
              )
            : image,
      ),
    );
  }
}

/// Portada con un marco quieto: el mismo pintor hace el fondo (sombra y
/// cuerpo) y el frente (brillos y adornos).
abstract class _FramePainter extends CustomPainter {
  _FramePainter(this.o);
  final SkinOpts o;

  void back(Canvas c, Size s, Rect art, Path cut) {}
  void front(Canvas c, Size s, Rect art, Path cut) {}

  @override
  void paint(Canvas c, Size s) {}

  @override
  bool shouldRepaint(_FramePainter old) => old.o != o;
}

class _FrameSide extends CustomPainter {
  _FrameSide(this.p, this.inset, this.shape, {required this.isFront});
  final _FramePainter p;
  final double inset;
  final ShapeBorder shape;
  final bool isFront;

  @override
  void paint(Canvas c, Size s) {
    final art = (Offset.zero & s).deflate(s.width * inset);
    final cut = shape.getOuterPath(art);
    isFront ? p.front(c, s, art, cut) : p.back(c, s, art, cut);
  }

  @override
  bool shouldRepaint(_FrameSide old) =>
      old.p.o != p.o ||
      old.inset != inset ||
      old.p.runtimeType != p.runtimeType;
}

class _Framed extends StatelessWidget {
  const _Framed({
    required this.size,
    required this.painter,
    required this.inset,
    required this.shape,
    required this.child,
  });
  final double size, inset;
  final _FramePainter painter;
  final ShapeBorder shape;
  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _FrameSide(painter, inset, shape, isFront: false),
        foregroundPainter: _FrameSide(painter, inset, shape, isFront: true),
        child: Padding(
          padding: EdgeInsets.all(size * inset),
          child: ClipPath(
            clipper: ShapeBorderClipper(shape: shape),
            child: child,
          ),
        ),
      ),
    ),
  );
}

/// Portada simple: sombra, un halo del color del estilo y filo de luz.
class _EdgePainter extends _FramePainter {
  _EdgePainter(super.o);

  @override
  void back(Canvas c, Size s, Rect art, Path cut) {
    final r = s.width / 2;
    if (!o.light && o.skin.id != 'original') {
      c.drawPath(
        cut,
        Paint()
          ..color = o.color.withValues(alpha: 0.3)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.12),
      );
    }
    _objShadow(c, cut, r, a: o.light ? 0.28 : 0.5);
  }

  @override
  void front(Canvas c, Size s, Rect art, Path cut) {
    final fx = o.skin.fx;
    if (fx.border > 1) {
      // Filo de neón en dos colores.
      c.drawPath(
        cut,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.width * 0.009
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [o.second, o.color],
          ).createShader(art),
      );
      return;
    }
    _objBevel(c, cut, s.width * 0.005, light: 0.45);
  }
}

/// Papel sin marco (Minimal) o estampa con paspartú y listón fino (Zen).
class _MatPainter extends _FramePainter {
  _MatPainter(super.o, {required this.matted});
  final bool matted;

  @override
  void back(Canvas c, Size s, Rect art, Path cut) {
    final r = s.width / 2;
    if (!matted) {
      _objShadow(c, cut, r, a: 0.26);
      return;
    }
    final all = (Offset.zero & s).deflate(s.width * 0.02);
    _objShadow(c, Path()..addRect(all), r, a: 0.2, tint: o.color);
    c.drawRect(
      all,
      _objTone(all, const Color(0xFFFFFFFC), const Color(0xFFF4F1E8)),
    );
    c.drawRect(
      all.deflate(s.width * 0.004),
      _line(Color.lerp(o.color, const Color(0xFFB08A5E), 0.6)!, s.width * 0.009)
        ..strokeCap = StrokeCap.butt,
    );
    // Bisel del paspartú: sombra arriba, luz abajo.
    c.drawRect(art.inflate(s.width * 0.008), _fill(const Color(0xFFDAD4C5)));
    c.drawRect(
      art.inflate(s.width * 0.008).translate(s.width * 0.003, s.width * 0.004),
      _fill(Colors.white),
    );
  }

  @override
  void front(Canvas c, Size s, Rect art, Path cut) {
    if (matted) return;
    _objBevel(c, cut, 1, light: 0.35);
  }
}

/// Marco de arcade: escalones de píxeles con luz y sombra planas.
class _PixelFramePainter extends _FramePainter {
  _PixelFramePainter(super.o);

  Path _steps(Rect r, double u) => Path()
    ..addRect(Rect.fromLTRB(r.left + u, r.top, r.right - u, r.bottom))
    ..addRect(Rect.fromLTRB(r.left, r.top + u, r.right, r.bottom - u));

  @override
  void back(Canvas c, Size s, Rect art, Path cut) {
    final u = s.width / 64;
    final all = art.inflate(u * 3.4);
    c.drawPath(
      _steps(all.shift(Offset(u * 1.4, u * 1.4)), u),
      _fill(Colors.black, 0.55),
    );
    c.drawPath(_steps(all, u), _fill(const Color(0xFF05040C)));
    c.drawPath(
      _steps(all.deflate(u * 0.7), u),
      _fill(Color.lerp(o.color, Colors.black, 0.45)!),
    );
    // Luz: solo arriba y a la izquierda.
    final lit = all.deflate(u * 0.7);
    final p = _fill(Color.lerp(o.color, Colors.white, 0.35)!);
    c.drawRect(
      Rect.fromLTRB(lit.left + u, lit.top, lit.right - u, lit.top + u),
      p,
    );
    c.drawRect(
      Rect.fromLTRB(lit.left, lit.top + u, lit.left + u, lit.bottom - u),
      p,
    );
    c.drawRect(lit.deflate(u), _fill(o.color));
    c.drawRect(art.inflate(u * 0.8), _fill(const Color(0xFF05040C)));
  }
}

/// Borde de vidrio mojado (Océano).
class _GlassPainter extends _FramePainter {
  _GlassPainter(super.o);

  @override
  void back(Canvas c, Size s, Rect art, Path cut) {
    final r = s.width / 2;
    final rim = RRect.fromRectAndRadius(
      art.inflate(s.width * 0.022),
      Radius.circular(s.width * 0.12),
    );
    _objShadow(
      c,
      Path()..addRRect(rim),
      r,
      a: 0.42,
      tint: const Color(0xFF00121F),
    );
    c.drawRRect(
      rim,
      _objTone(
        art,
        Color.lerp(o.second, Colors.white, 0.5)!.withValues(alpha: 0.85),
        o.color.withValues(alpha: 0.35),
      ),
    );
  }

  @override
  void front(Canvas c, Size s, Rect art, Path cut) {
    c
      ..save()
      ..clipPath(cut);
    c.drawPath(
      cut,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.2),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0, 0.3],
        ).createShader(art),
    );
    // Línea de flotación: el agua sube apenas sobre el borde de abajo.
    for (final (k, al, ph) in [(0.075, 0.3, 0.0), (0.045, 0.45, 1.8)]) {
      final p = Path()..moveTo(art.left, art.bottom);
      for (var i = 0; i <= 24; i++) {
        p.lineTo(
          art.left + art.width * i / 24,
          art.bottom -
              art.height * k -
              art.height * 0.01 * math.sin(i * 0.62 + ph),
        );
      }
      c.drawPath(
        p
          ..lineTo(art.right, art.bottom)
          ..close(),
        _fill(o.color, al),
      );
    }
    c.restore();
    _objBevel(c, cut, s.width * 0.008, light: 0.8);
  }
}

/// Marco blanco con una rama de cerezo apoyada en la esquina.
class _BlossomPainter extends _FramePainter {
  _BlossomPainter(super.o);

  @override
  void back(Canvas c, Size s, Rect art, Path cut) {
    final frame = RRect.fromRectAndRadius(
      (Offset.zero & s).deflate(s.width * 0.012),
      Radius.circular(s.width * 0.085),
    );
    _objShadow(
      c,
      Path()..addRRect(frame),
      s.width / 2,
      a: 0.36,
      tint: Color.lerp(o.color, const Color(0xFF3A1030), 0.6),
    );
    c.drawRRect(
      frame,
      _objTone(Offset.zero & s, Colors.white, const Color(0xFFFFE9F3)),
    );
  }

  @override
  void front(Canvas c, Size s, Rect art, Path cut) {
    final w = s.width;
    _objBevel(c, cut, w * 0.004, light: 0.5);
    // Rama que entra desde arriba a la derecha.
    final p0 = Offset(w * 1.0, w * 0.13), p1 = Offset(w * 0.8, w * 0.02);
    final p2 = Offset(w * 0.62, w * 0.075);
    Offset at(double k) =>
        p0 * ((1 - k) * (1 - k)) + p1 * (2 * k * (1 - k)) + p2 * (k * k);
    for (var i = 0; i < 16; i++) {
      c.drawLine(
        at(i / 16),
        at((i + 1) / 16),
        _line(const Color(0xFF6B4038), w * (0.016 - 0.009 * i / 16)),
      );
    }
    for (final (k, size, turn, dx, dy) in [
      (0.98, 0.042, 0.3, -0.01, 0.012),
      (0.72, 0.062, 0.9, 0.0, 0.03),
      (0.46, 0.05, 0.1, 0.01, -0.022),
      (0.24, 0.07, 1.4, -0.01, 0.035),
      (0.05, 0.048, 0.6, -0.02, -0.02),
    ]) {
      _blossom(c, at(k) + Offset(dx, dy) * w, size * w, turn);
    }
  }

  void _blossom(Canvas c, Offset at, double r, double turn) {
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turn);
    final petal = Path()
      ..moveTo(0, 0)
      ..cubicTo(-r * 0.62, -r * 0.35, -r * 0.5, -r * 1.02, -r * 0.12, -r)
      ..lineTo(0, -r * 0.84)
      ..lineTo(r * 0.12, -r)
      ..cubicTo(r * 0.5, -r * 1.02, r * 0.62, -r * 0.35, 0, 0);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          Color.lerp(o.color, Colors.white, 0.25)!,
          const Color(0xFFFFEAF3),
        ],
        stops: const [0.05, 0.8],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: r));
    c.drawCircle(
      Offset(r * 0.06, r * 0.12),
      r * 0.8,
      _fill(const Color(0xFF5A1E3C), 0.16),
    );
    for (var i = 0; i < 5; i++) {
      c
        ..save()
        ..rotate(i * 2 * math.pi / 5)
        ..drawPath(petal, paint)
        ..drawPath(petal, _line(o.color, r * 0.03, 0.4))
        ..restore();
    }
    for (var i = 0; i < 5; i++) {
      final q = _polar(Offset.zero, r * 0.34, i * 2 * math.pi / 5 + 0.3);
      c.drawLine(Offset.zero, q, _line(const Color(0xFFC2447A), r * 0.035));
      c.drawCircle(q, r * 0.055, _fill(const Color(0xFFF2B33D)));
    }
    c.restore();
  }
}

/// Lámina de papel con cinta en dos esquinas.
class _PosterPainter extends _FramePainter {
  _PosterPainter(super.o, {required this.xerox});
  final bool xerox;

  @override
  void back(Canvas c, Size s, Rect art, Path cut) {
    final all = (Offset.zero & s).deflate(s.width * 0.03);
    _objShadow(c, Path()..addRect(all), s.width / 2, a: xerox ? 0.32 : 0.6);
    c.drawRect(
      all,
      _objTone(all, const Color(0xFFFBF8EF), const Color(0xFFE2DCCB)),
    );
  }

  @override
  void front(Canvas c, Size s, Rect art, Path cut) {
    final w = s.width;
    if (!xerox) {
      // Pliegues del papel: se dobló en cuatro para guardarlo.
      for (final (a, b, dx, dy) in [
        (art.topCenter, art.bottomCenter, 1.0, 0.0),
        (art.centerLeft, art.centerRight, 0.0, 1.0),
      ]) {
        c.drawLine(
          a,
          b,
          _line(Colors.black, 1, 0.22)..strokeCap = StrokeCap.butt,
        );
        c.drawLine(
          a + Offset(dx, dy),
          b + Offset(dx, dy),
          _line(Colors.white, 1, 0.2)..strokeCap = StrokeCap.butt,
        );
      }
    }
    c.drawRect(art, _line(Colors.black, 1, 0.35));
    // Cinta: negra de escenario en Rock, de papel en Grunge.
    for (final (at, turn) in [
      (Offset(w * 0.09, w * 0.07), -0.78),
      (Offset(w * 0.91, w * 0.93), -0.78),
    ]) {
      c
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(turn);
      final l = w * 0.12, h = w * 0.038;
      final p = Path()..moveTo(-l, -h);
      p.lineTo(l, -h);
      for (var i = 1; i <= 6; i++) {
        p.lineTo(l + (i.isOdd ? -w * 0.007 : 0), -h + 2 * h * i / 6);
      }
      p.lineTo(-l, h);
      for (var i = 1; i <= 6; i++) {
        p.lineTo(-l + (i.isOdd ? w * 0.007 : 0), h - 2 * h * i / 6);
      }
      p.close();
      c.drawPath(
        p.shift(Offset(w * 0.003, w * 0.006)),
        _fill(Colors.black, 0.25),
      );
      final box = Rect.fromLTRB(-l, -h, l, h);
      c.drawPath(
        p,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: xerox
                ? const [Color(0xF2E6D3A2), Color(0xF2D2BB82)]
                : const [Color(0xFF34302F), Color(0xFF171515)],
          ).createShader(box),
      );
      // Trama de la cinta.
      for (var x = -l + w * 0.012; x < l; x += w * 0.012) {
        c.drawLine(
          Offset(x, -h),
          Offset(x, h),
          _line(xerox ? Colors.white : Colors.white, 0.6, xerox ? 0.22 : 0.07),
        );
      }
      c.restore();
    }
  }
}

// ── Vinilo ──

/// Disco con surcos y reflejo. La etiqueta va encima y es lo único que gira:
/// los surcos son iguales en cualquier ángulo.
class _RecordPainter extends CustomPainter {
  _RecordPainter(this.label);

  /// Radio de la etiqueta en proporción al disco.
  final double label;

  @override
  void paint(Canvas c, Size s) {
    final m = s.center(Offset.zero), r = s.width / 2;
    final box = Rect.fromCircle(center: m, radius: r);
    c.drawCircle(
      m,
      r,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF191919), Color(0xFF0C0C0D), Color(0xFF161617)],
          stops: [0.4, 0.93, 1],
        ).createShader(box),
    );
    // Surcos finos, con pistas separadas por una banda lisa.
    final g = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.5, r * 0.0035);
    final from = r * (label + 0.07), to = r * 0.955;
    final step = math.max(1.6, r * 0.0125);
    var i = 0;
    for (var k = from; k < to; k += step, i++) {
      final f = (k - from) / (to - from);
      final gap = [0.24, 0.5, 0.76].any((x) => (f - x).abs() < 0.012);
      g.color = gap
          ? const Color(0xFF050505)
          : Colors.white.withValues(alpha: i.isEven ? 0.1 : 0.045);
      g.strokeWidth = gap ? step * 1.3 : math.max(0.5, r * 0.0035);
      c.drawCircle(m, k, g);
    }
    // Reflejo en «moño», quieto aunque el disco gire.
    const n = Color(0x00FFFFFF);
    c.drawPath(
      _objCut(_objCircle(m, r * 0.965), _objCircle(m, r * (label + 0.04))),
      Paint()
        ..shader = const SweepGradient(
          transform: GradientRotation(-2.7),
          colors: [n, Color(0x3DFFFFFF), n, n, Color(0x24FFFFFF), n, n],
          stops: [0, 0.08, 0.17, 0.5, 0.58, 0.67, 1],
        ).createShader(box),
    );
    c.drawCircle(m, r * 0.992, _line(Colors.white, r * 0.008, 0.16));
  }

  @override
  bool shouldRepaint(_RecordPainter old) => old.label != label;
}

/// Disco completo: vinilo quieto y etiqueta (la portada) que gira.
class _Record extends StatelessWidget {
  const _Record(this.o, this.cover, this.size, this.playing, this.label);
  final SkinOpts o;
  final Widget cover;
  final double size, label;
  final bool playing;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            size: Size.square(size),
            painter: _RecordPainter(label),
          ),
        ),
        _Turn(
          o,
          // 33⅓ vueltas por minuto.
          3.49,
          playing: playing,
          child: ClipOval(
            child: SizedBox.square(dimension: size * label, child: cover),
          ),
        ),
        // Eje de metal.
        CustomPaint(
          size: Size.square(size * label),
          painter: _SpindlePainter(),
        ),
      ],
    ),
  );
}

class _SpindlePainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final m = s.center(Offset.zero), r = s.width / 2;
    c.drawCircle(m, r * 0.995, _line(Colors.black, r * 0.02, 0.6));
    final k = r * 0.055;
    c.drawCircle(
      m + Offset(k * 0.3, k * 0.6),
      k * 1.15,
      _fill(Colors.black, 0.45),
    );
    c.drawCircle(
      m,
      k,
      _objMetal(Rect.fromCircle(center: m, radius: k), const Color(0xFFB9BDC4)),
    );
  }

  @override
  bool shouldRepaint(_SpindlePainter old) => false;
}

/// Bandeja: plato de aluminio, disco y brazo que baja cuando suena.
class _Turntable extends StatelessWidget {
  const _Turntable(this.o, this.cover, this.size, this.playing);
  final SkinOpts o;
  final Widget cover;
  final double size;
  final bool playing;

  /// Centro y diámetro del plato, en proporción al objeto.
  static const center = Offset(0.475, 0.525), platter = 0.95;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    const disc = platter * 0.955;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: _PlatterPainter()),
            ),
          ),
          Positioned(
            left: (center.dx - disc / 2) * size,
            top: (center.dy - disc / 2) * size,
            child: _Record(o, cover, size * disc, playing, 0.52),
          ),
          // Brazo: se apoya en el disco cuando suena.
          Positioned.fill(
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: playing ? 1 : 0),
                duration: Duration(milliseconds: still ? 0 : 700),
                curve: Curves.easeInOut,
                builder: (_, v, _) => RepaintBoundary(
                  child: CustomPaint(painter: _ArmPainter(v, o.color)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlatterPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final m = Offset(_Turntable.center.dx * w, _Turntable.center.dy * w);
    final r = w * _Turntable.platter / 2;
    final p = _objCircle(m, r);
    _objShadow(c, p, r, a: 0.6);
    c.drawPath(
      p,
      _objMetal(Rect.fromCircle(center: m, radius: r), const Color(0xFF9A9DA3)),
    );
    // Puntos del estroboscopio en el canto.
    for (var i = 0; i < 120; i++) {
      c.drawCircle(
        _polar(m, r * 0.978, i * math.pi / 60),
        r * 0.006,
        _fill(const Color(0xFF26282C)),
      );
    }
  }

  @override
  bool shouldRepaint(_PlatterPainter old) => false;
}

class _ArmPainter extends CustomPainter {
  _ArmPainter(this.v, this.color);
  final double v;
  final Color color;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final pivot = Offset(w * 0.915, w * 0.1);
    // Fuera del disco (a la derecha) → púa en los surcos de afuera.
    final ang = 1.45 + v * 0.31;
    final len = w * 0.56;
    // Base.
    final base = Rect.fromCircle(center: pivot, radius: w * 0.068);
    _objShadow(c, Path()..addOval(base), w * 0.12, a: 0.5);
    c.drawOval(base, _objMetal(base, const Color(0xFF7F838A)));
    c.drawOval(base.deflate(w * 0.014), _fill(const Color(0xFF26282C)));

    void arm(Offset shift, {bool shadow = false}) {
      c
        ..save()
        ..translate(pivot.dx + shift.dx, pivot.dy + shift.dy)
        ..rotate(ang);
      final tube = Path()
        ..moveTo(-w * 0.07, 0)
        ..lineTo(len * 0.6, 0)
        ..quadraticBezierTo(len * 0.8, 0, len, w * 0.028);
      final weight = RRect.fromLTRBR(
        -w * 0.105,
        -w * 0.026,
        -w * 0.04,
        w * 0.026,
        Radius.circular(w * 0.008),
      );
      final head = RRect.fromLTRBR(
        -w * 0.006,
        -w * 0.022,
        w * 0.075,
        w * 0.022,
        Radius.circular(w * 0.007),
      );
      if (shadow) {
        final p = _line(Colors.black, w * 0.018, 0.35)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.008);
        c.drawPath(tube, p);
      } else {
        c.drawPath(tube, _line(const Color(0xFF6D7178), w * 0.02));
        c.drawPath(
          tube.shift(Offset(0, w * 0.002)),
          _line(const Color(0xFFD9DCE1), w * 0.012),
        );
        c.drawPath(
          tube.shift(Offset(0, w * 0.003)),
          _line(Colors.white, w * 0.003, 0.9),
        );
        c.drawRRect(
          weight,
          _objMetal(weight.outerRect, const Color(0xFF50545B)),
        );
        c.drawLine(
          Offset(-w * 0.075, -w * 0.026),
          Offset(-w * 0.075, w * 0.026),
          _line(Colors.black, w * 0.004, 0.5),
        );
      }
      // Cápsula y púa.
      c
        ..translate(len, w * 0.028)
        ..rotate(0.36);
      if (shadow) {
        c.drawRRect(head, _fill(Colors.black, 0.35));
      } else {
        c.drawRRect(
          head,
          _objTone(
            head.outerRect,
            Color.lerp(color, Colors.white, 0.3)!,
            Color.lerp(color, Colors.black, 0.35)!,
          ),
        );
        c.drawRRect(head, _line(Colors.black, w * 0.003, 0.5));
        c.drawLine(
          Offset(w * 0.055, w * 0.022),
          Offset(w * 0.055, w * 0.042),
          _line(const Color(0xFFD9DCE1), w * 0.007),
        );
        for (final x in [0.018, 0.04]) {
          c.drawCircle(Offset(w * x, 0), w * 0.005, _fill(Colors.black, 0.55));
        }
      }
      c.restore();
    }

    arm(Offset(w * 0.012, w * (0.032 - 0.014 * v)), shadow: true);
    arm(Offset.zero);
    final cap = Rect.fromCircle(center: pivot, radius: w * 0.03);
    c.drawOval(cap, _objMetal(cap, const Color(0xFFC9CDD3)));
  }

  @override
  bool shouldRepaint(_ArmPainter old) => old.v != v || old.color != color;
}

/// Tapa del LP con el disco asomando: la portada entera y el vinilo girando.
class _Sleeve extends StatelessWidget {
  const _Sleeve(this.o, this.cover, this.size, this.playing);
  final SkinOpts o;
  final Widget cover;
  final double size;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final side = size * 0.82, disc = side * 0.95;
    final top = (size - side) / 2;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: size - disc - size * 0.005,
            top: top + (side - disc) / 2,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: size * 0.04,
                    offset: Offset(size * 0.008, size * 0.025),
                  ),
                ],
              ),
              child: _Record(o, cover, disc, playing, 0.36),
            ),
          ),
          Positioned(
            left: size * 0.005,
            top: top,
            width: side,
            height: side,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _SleevePainter(front: false),
                foregroundPainter: _SleevePainter(front: true),
                child: cover,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SleevePainter extends CustomPainter {
  _SleevePainter({required this.front});
  final bool front;

  @override
  void paint(Canvas c, Size s) {
    final r = Offset.zero & s;
    if (!front) {
      _objShadow(c, Path()..addRect(r), s.width / 2, a: 0.42);
      return;
    }
    // Lomo a la izquierda, boca con sombra a la derecha y luz en el cartón.
    c.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.black.withValues(alpha: 0.35),
            Colors.white.withValues(alpha: 0.28),
            Colors.white.withValues(alpha: 0),
            Colors.black.withValues(alpha: 0),
            Colors.black.withValues(alpha: 0.28),
          ],
          stops: const [0, 0.018, 0.05, 0.94, 1],
        ).createShader(r),
    );
    c.drawPath(
      Path()..addPolygon([
        r.topLeft,
        Offset(s.width * 0.52, 0),
        Offset(0, s.height * 0.7),
      ], true),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.center,
          colors: [
            Colors.white.withValues(alpha: 0.18),
            Colors.white.withValues(alpha: 0.02),
          ],
        ).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_SleevePainter old) => false;
}

// ── Casete ──

/// Casete con la portada impresa en la etiqueta.
class _Cassette extends StatelessWidget {
  const _Cassette(this.o, this.cover, this.size, this.playing);
  final SkinOpts o;
  final Widget cover;
  final double size;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    // 100 × 64 mm, como los de verdad.
    final w = size, h = size * 0.66;
    final reel = h * 0.155;
    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: _ShellPainter(o, front: false)),
            ),
          ),
          Positioned(
            left: w * 0.055,
            top: h * 0.075,
            width: w * 0.89,
            height: h * 0.67,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(h * 0.03),
              child: cover,
            ),
          ),
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: _ShellPainter(o, front: true)),
            ),
          ),
          for (final x in [0.335, 0.665])
            Positioned(
              left: w * x - reel / 2,
              top: h * 0.565 - reel / 2,
              width: reel,
              height: reel,
              child: _Turn(
                o,
                2.4,
                playing: playing,
                child: CustomPaint(painter: _HubPainter()),
              ),
            ),
        ],
      ),
    );
  }
}

class _ShellPainter extends CustomPainter {
  _ShellPainter(this.o, {required this.front});
  final SkinOpts o;
  final bool front;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final body = RRect.fromRectAndRadius(
      Offset.zero & s,
      Radius.circular(h * 0.055),
    );
    if (!front) {
      c.drawRRect(
        body,
        Paint()
          ..color = o.color.withValues(alpha: 0.4)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.09),
      );
      _objShadow(c, Path()..addRRect(body), w / 2, a: 0.55);
      c.drawRRect(
        body,
        _objTone(
          body.outerRect,
          const Color(0xFF45415A),
          const Color(0xFF17151F),
        ),
      );
      _objBevel(c, Path()..addRRect(body), h * 0.012, light: 0.55);
      return;
    }
    final label = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.055, h * 0.075, w * 0.89, h * 0.67),
      Radius.circular(h * 0.03),
    );
    c.drawRRect(label, _line(Colors.black, h * 0.008, 0.45));
    // Franja de color de la etiqueta, bajo la ventana.
    // Ventana: cinta enrollada a los dos lados y el vidrio encima.
    final win = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w / 2, h * 0.565),
        width: w * 0.5,
        height: h * 0.24,
      ),
      Radius.circular(h * 0.12),
    );
    c.drawRRect(win.inflate(h * 0.018), _fill(const Color(0xFF1D1A28)));
    c.drawRRect(win.inflate(h * 0.018), _line(o.color, h * 0.008, 0.9));
    c
      ..save()
      ..clipRRect(win)
      ..drawRRect(win, _fill(const Color(0xFF07060B)));
    for (final (x, k) in [(0.335, 0.3), (0.665, 0.2)]) {
      final at = Offset(w * x, h * 0.565);
      final box = Rect.fromCircle(center: at, radius: h * k);
      c.drawCircle(
        at,
        h * k,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0xFF6A4A3A), Color(0xFF3A261D)],
          ).createShader(box),
      );
      for (var q = h * 0.09; q < h * k; q += h * 0.012) {
        c.drawCircle(at, q, _line(Colors.black, h * 0.003, 0.35));
      }
    }
    c.drawRRect(
      win,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.22),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0, 0.45],
        ).createShader(win.outerRect),
    );
    c.restore();
    // Puente trapezoidal de abajo, con sus agujeros.
    final foot = Path()
      ..addPolygon([
        Offset(w * 0.215, h * 0.805),
        Offset(w * 0.785, h * 0.805),
        Offset(w * 0.825, h),
        Offset(w * 0.175, h),
      ], true);
    c.drawPath(
      foot,
      _objTone(
        foot.getBounds(),
        const Color(0xFF55506E),
        const Color(0xFF242030),
      ),
    );
    _objBevel(c, foot, h * 0.008, light: 0.4);
    for (final (x, y, k) in [
      (0.3, 0.92, 0.022),
      (0.42, 0.9, 0.016),
      (0.58, 0.9, 0.016),
      (0.7, 0.92, 0.022),
    ]) {
      c.drawCircle(Offset(w * x, h * y), h * k, _fill(const Color(0xFF07060B)));
    }
    for (final (i, q) in const [
      Offset(0.03, 0.05),
      Offset(0.97, 0.05),
      Offset(0.03, 0.95),
      Offset(0.97, 0.95),
    ].indexed) {
      _objScrew(
        c,
        Offset(w * q.dx, h * q.dy),
        h * 0.021,
        const Color(0xFF8E8AA3),
        i * 0.9 + 0.3,
      );
    }
  }

  @override
  bool shouldRepaint(_ShellPainter old) => old.o != o;
}

/// Carretel: aro blanco con seis dientes hacia adentro.
class _HubPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final m = s.center(Offset.zero), r = s.width / 2;
    c.drawCircle(m, r, _fill(const Color(0xFFEFECE4)));
    c.drawCircle(m, r, _line(Colors.black, r * 0.06, 0.35));
    c.drawCircle(m, r * 0.66, _fill(const Color(0xFF0B0A10)));
    for (var i = 0; i < 6; i++) {
      c
        ..save()
        ..translate(m.dx, m.dy)
        ..rotate(i * math.pi / 3)
        ..drawRRect(
          RRect.fromLTRBR(
            r * 0.36,
            -r * 0.09,
            r * 0.72,
            r * 0.09,
            Radius.circular(r * 0.04),
          ),
          _fill(const Color(0xFFEFECE4)),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_HubPainter old) => false;
}
