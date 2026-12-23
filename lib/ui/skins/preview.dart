part of '../player_skins.dart';

// Vista previa viva del estilo y miniaturas de la galería.

/// Tema con el que se dibuja un estilo en miniatura. «Original» usa el
/// aspecto base de la app ([base]), nunca el del estilo activo.
class SkinSample {
  SkinSample._(this.opts, this.theme);

  factory SkinSample.of(BuildContext context, SkinOpts opts, Settings s) {
    final original = opts.skin.id == 'original';
    final brightness = switch (s.themeMode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      ThemeMode.system => MediaQuery.platformBrightnessOf(context),
    };
    final o = original
        ? SkinOpts(opts.skin, {...?s.skinOpts['original'], 'color': s.accent})
        : opts;
    final key = (
      o,
      s.pureBlack,
      original ? brightness : null,
      original ? s.style : null,
    );
    // Armar un tema cuesta: se guarda hasta que cambie algo.
    if (_cache.length > 120) _cache.clear();
    return _cache.putIfAbsent(
      key,
      () => SkinSample._(
        o,
        original
            ? buildTheme(
                brightness,
                seed: o.color,
                style: s.style,
                pureBlack: s.pureBlack && brightness == Brightness.dark,
              )
            : buildTheme(
                o.light ? Brightness.light : Brightness.dark,
                skin: o,
                pureBlack: s.pureBlack && !o.light,
              ),
      ),
    );
  }

  static final _cache = <Object, SkinSample>{};

  final SkinOpts opts;
  final ThemeData theme;

  bool get original => opts.skin.id == 'original';

  /// Letra de los títulos del estilo.
  TextStyle title(double size) => TextStyle(
    fontFamily: opts.skin.fx.titleFont ?? opts.skin.font ?? 'Roboto',
    fontSize: size * opts.skin.fx.titleScale,
    fontWeight: opts.skin.fx.titleFont == null ? FontWeight.w700 : null,
    height: 1.2,
    letterSpacing: opts.skin.upper ? 0.8 : 0,
    color: Color.lerp(theme.colorScheme.onSurface, opts.color, 0.1),
  );

  TextStyle body(double size) => TextStyle(
    fontFamily: opts.skin.font ?? 'Roboto',
    fontSize: size,
    height: 1.25,
    color: theme.colorScheme.onSurfaceVariant,
  );

  String up(String v) => opts.skin.upper ? v.toUpperCase() : v;
}

// ── Vista previa viva ──

/// Qué se está probando en la vista previa.
enum SkinPreviewMode { estilo, app }

/// Una mini Sonora con el estilo [opts]: fondo, objeto central, letra,
/// barra, botón y una fila de lista, todos con sus piezas de verdad.
///
/// Alta (teléfono en TV y PC) o apaisada (arriba de todo en el celular). La
/// apaisada se achica hasta [minHeight] sin perder portada ni título.
class SkinPreview extends StatelessWidget {
  const SkinPreview(
    this.opts, {
    super.key,
    this.mode = SkinPreviewMode.estilo,
    this.radius = 24,
  });
  final SkinOpts opts;
  final SkinPreviewMode mode;
  final double radius;

  static const minHeight = 128.0, maxHeight = 272.0;

  static const _demo = Track(id: '', title: 'Tu canción', artist: 'Tu artista');
  static const _demo2 = Track(
    id: '',
    title: 'La que sigue',
    artist: 'Otro artista',
  );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final (now, next) = context.select<PlayerController, (Track, Track)>(
      (p) => (
        p.current ?? _demo,
        p.queue.elementAtOrNull(p.index + 1) ?? p.queue.firstOrNull ?? _demo2,
      ),
    );
    final look = SkinSample.of(context, opts, s);
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      image: true,
      label: 'Vista previa del estilo ${opts.skin.name}',
      child: ExcludeSemantics(
        child: ExcludeFocus(
          child: IgnorePointer(
            child: DecoratedBox(
              // Borde por fuera: no se come las esquinas del dibujo.
              decoration: ShapeDecoration(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(radius),
                  side: BorderSide(
                    color: cs.onSurface.withValues(alpha: 0.18),
                    strokeAlign: BorderSide.strokeAlignOutside,
                  ),
                ),
                shadows: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  switchInCurve: Curves.easeOutCubic,
                  layoutBuilder: (child, old) =>
                      Stack(fit: StackFit.expand, children: [...old, ?child]),
                  child: RepaintBoundary(
                    key: ValueKey(opts.skin.id),
                    child: Theme(
                      data: look.theme,
                      child: MediaQuery.withNoTextScaling(
                        child: LayoutBuilder(
                          builder: (context, box) =>
                              box.maxHeight > box.maxWidth * 1.2
                              ? _tall(context, box, look, s, now, next)
                              : _wide(context, box, look, s, now, next),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _background(SkinSample l, Settings s, Track now, double height) {
    final bg = l.theme.scaffoldBackgroundColor;
    // En «General» se ve el velo que elige «Fondo animado».
    final veil = mode == SkinPreviewMode.app
        ? (l.opts.light ? s.skinDim * 0.7 : s.skinDim)
        : null;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: bg),
        // Al achicarse la tarjeta, el fondo se recorta: no se vuelve a pintar.
        OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: height,
          maxHeight: height,
          child: l.original
              ? Backdrop(now)
              : RepaintBoundary(child: SkinBackground(l.opts)),
        ),
        if (veil != null && !l.original)
          ColoredBox(
            color: (l.opts.light ? Colors.white : Colors.black).withValues(
              alpha: veil,
            ),
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.35, 0.75],
                colors: [
                  for (final k in const [0.0, 0.1, 0.62])
                    bg.withValues(alpha: l.original ? 0 : k),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Portada (o disco, o letra) según el diseño del reproductor.
  Widget _cover(SkinSample l, Settings s, Track now) {
    if (mode == SkinPreviewMode.app && s.playerLayout == 'letra') {
      final cs = l.theme.colorScheme;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, line) in const [
              'La letra va acá',
              'línea por línea',
              'mientras suena',
            ].indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  line,
                  style: l
                      .title(34)
                      .copyWith(
                        color: i == 1
                            ? cs.primary
                            : cs.onSurface.withValues(alpha: 0.6),
                      ),
                ),
              ),
          ],
        ),
      );
    }
    final disco =
        mode == SkinPreviewMode.app &&
        s.playerLayout == 'disco' &&
        l.opts.core != SkinCore.vinilo;
    return SkinCover(
      disco
          ? SkinOpts(PlayerSkin.byId('tocadiscos'), {
              'color': l.opts.color.toARGB32(),
              'variant': 2,
              'motion': l.opts.motion,
            })
          : l.opts,
      now,
      300,
    );
  }

  Widget _play(SkinSample l, double size) {
    final cs = l.theme.colorScheme;
    return SkinPlayFrame(
      look: SkinLook(l.opts),
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: cs.primary,
            shape: skinPlayShape(l.opts.skin.fx.play),
          ),
          child: Icon(
            Icons.play_arrow_rounded,
            size: size * 0.6,
            color: cs.onPrimary,
          ),
        ),
      ),
    );
  }

  Widget _seek(SkinSample l) =>
      SkinSeekTrack(look: SkinLook(l.opts), value: 0.42, seconds: 76, seed: 3);

  /// Fila de lista con la tarjeta, la etiqueta y el corazón del estilo.
  Widget _row(SkinSample l, Track t) {
    final cs = l.theme.colorScheme;
    final look = SkinLook(l.opts);
    final tag = look.tag(1, 12);
    final shape =
        l.theme.cardTheme.shape ??
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: l.theme.cardTheme.color ?? cs.surfaceContainerHigh,
        shape: shape,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(
                math.min(l.opts.skin.fx.radius, 10),
              ),
              child: SizedBox.square(
                dimension: 40,
                child: Image(
                  image: CachedNetImage.of(t.thumb),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ColoredBox(
                    color: cs.primaryContainer,
                    child: Icon(
                      Icons.music_note,
                      size: 20,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: l
                        .body(14)
                        .copyWith(
                          color: cs.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  Text(
                    t.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: l.body(12),
                  ),
                ],
              ),
            ),
            if (tag != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(tag, style: l.body(12).copyWith(color: cs.primary)),
              ),
            SkinHeart(look: look, filled: true, size: 20),
          ],
        ),
      ),
    );
  }

  /// Teléfono completo, dibujado a 360 de ancho y achicado al lugar.
  Widget _tall(
    BuildContext context,
    BoxConstraints box,
    SkinSample l,
    Settings s,
    Track now,
    Track next,
  ) {
    const w = 360.0;
    final h = w * box.maxHeight / box.maxWidth;
    final cs = l.theme.colorScheme;
    return FittedBox(
      fit: BoxFit.fill,
      child: SizedBox(
        width: w,
        height: h,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _background(l, s, now, h),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
              child: Column(
                children: [
                  Expanded(
                    child: FittedBox(
                      child: SizedBox.square(
                        dimension: 300,
                        child: Center(child: _cover(l, s, now)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l.up(now.title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: l.title(27),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    now.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: l.body(16),
                  ),
                  if (!l.original && l.opts.viz) ...[
                    const SizedBox(height: 10),
                    SkinBars(l.opts, height: 26),
                  ],
                  SizedBox(height: 44, child: _seek(l)),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.skip_previous_rounded,
                        size: 36,
                        color: cs.onSurface,
                      ),
                      const SizedBox(width: 30),
                      _play(l, 62),
                      const SizedBox(width: 30),
                      Icon(
                        Icons.skip_next_rounded,
                        size: 36,
                        color: cs.onSurface,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  SizedBox(height: 60, child: _row(l, next)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Tarjeta apaisada. Al achicarse, primero se van la fila y los controles.
  Widget _wide(
    BuildContext context,
    BoxConstraints box,
    SkinSample l,
    Settings s,
    Track now,
    Track next,
  ) {
    final p = ((box.maxHeight - minHeight) / (maxHeight - minHeight)).clamp(
      0.0,
      1.0,
    );
    final art = ui.lerpDouble(100, 124, p)!;
    // Aparecen recién cuando ya hay lugar para ellos.
    final showRow = Curves.easeIn.transform(((p - 0.55) / 0.45).clamp(0, 1));
    Widget fade(double top, double height, Widget child) => Positioned(
      left: 14,
      right: 14,
      top: top,
      height: height,
      child: Opacity(opacity: showRow, child: child),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        _background(l, s, now, math.max(maxHeight, box.maxHeight)),
        // El texto va a la derecha: ahí el fondo se calma.
        if (!l.original)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                stops: const [0.25, 0.5],
                colors: [
                  for (final k in const [0.0, 0.6])
                    l.theme.scaffoldBackgroundColor.withValues(alpha: k),
                ],
              ),
            ),
          ),
        Positioned(
          left: 14,
          top: 14,
          width: art,
          height: art,
          child: FittedBox(
            child: SizedBox.square(
              dimension: 300,
              child: Center(child: _cover(l, s, now)),
            ),
          ),
        ),
        Positioned(
          left: 14 + art + 16,
          right: 16,
          top: 14,
          height: art,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.up(now.title),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: l.title(21),
              ),
              const SizedBox(height: 3),
              Text(
                now.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: l.body(14),
              ),
              if (!l.original && l.opts.viz) ...[
                const SizedBox(height: 8),
                SkinBars(l.opts, height: 20),
              ],
            ],
          ),
        ),
        if (showRow > 0) ...[
          fade(
            146,
            48,
            Row(
              children: [
                const SizedBox(width: 6),
                _play(l, 40),
                const SizedBox(width: 2),
                Expanded(child: _seek(l)),
              ],
            ),
          ),
          fade(202, 56, _row(l, next)),
        ],
      ],
    );
  }
}

// ── Miniaturas ──

/// Qué parte del estilo muestra una miniatura.
enum SkinThumbKind { pantalla, fondo, objeto }

/// Miniatura quieta de un estilo. Se dibuja una sola vez y queda como imagen:
/// recorrer la galería no vuelve a pintar 34 fondos.
class SkinThumb extends StatefulWidget {
  const SkinThumb(
    this.opts, {
    super.key,
    this.kind = SkinThumbKind.pantalla,
    this.title = 'Tu canción',
  });
  final SkinOpts opts;
  final SkinThumbKind kind;
  final String title;

  @override
  State<SkinThumb> createState() => _SkinThumbState();
}

class _SkinThumbState extends State<SkinThumb> {
  ui.Image? _img;
  Object? _key;

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  /// Pasa el dibujo a imagen; mientras tanto se ve el dibujo directo.
  Future<void> _capture(
    _ThumbPainter p,
    Size size,
    double dpr,
    Object k,
  ) async {
    final rec = ui.PictureRecorder();
    p.paint(Canvas(rec)..scale(dpr), size);
    final pic = rec.endRecording();
    try {
      final img = await pic.toImage(
        (size.width * dpr).ceil(),
        (size.height * dpr).ceil(),
      );
      if (!mounted || _key != k) return img.dispose();
      setState(() => _img = img);
    } catch (_) {
      // Sin memoria para la imagen: queda el dibujo directo.
    } finally {
      pic.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final look = SkinSample.of(context, widget.opts, s);
    final dpr = math.min(MediaQuery.devicePixelRatioOf(context), 3.0);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final painter = _ThumbPainter(look, widget.kind, widget.title);
        final key = (look, widget.kind, size, dpr);
        if (key != _key && !size.isEmpty) {
          _key = key;
          _img?.dispose();
          _img = null;
          _capture(painter, size, dpr, key);
        }
        return RepaintBoundary(
          child: _img == null
              ? CustomPaint(painter: painter, size: size)
              : RawImage(
                  image: _img,
                  width: size.width,
                  height: size.height,
                  fit: BoxFit.fill,
                ),
        );
      },
    );
  }
}

class _ThumbPainter extends CustomPainter {
  _ThumbPainter(this.l, this.kind, this.title);
  final SkinSample l;
  final SkinThumbKind kind;
  final String title;

  /// Ancho con el que se dibuja; después se achica a la miniatura, así el
  /// fondo mantiene la proporción que tiene en un teléfono.
  static const _w = 220.0;

  @override
  void paint(Canvas c, Size box) {
    final o = l.opts;
    final k = box.width / _w;
    final s = Size(_w, box.height / k);
    c.save();
    c.clipRect(Offset.zero & box);
    c.scale(k);
    _background(c, s);
    switch (kind) {
      case SkinThumbKind.fondo:
        break;
      case SkinThumbKind.objeto:
        _object(c, Rect.fromCircle(center: s.center(Offset.zero), radius: 86));
      case SkinThumbKind.pantalla:
        final veil = Offset.zero & s;
        final bg = l.theme.scaffoldBackgroundColor;
        if (!l.original) {
          c.drawRect(
            veil,
            Paint()
              ..shader = ui.Gradient.linear(
                veil.topCenter,
                veil.bottomCenter,
                [
                  for (final a in const [0.0, 0.1, 0.62])
                    bg.withValues(alpha: a),
                ],
                const [0, 0.35, 0.75],
              ),
          );
        }
        // Reparte el alto: portada, dos líneas, barra y botón.
        final art = math.min(150.0, s.height * 0.44);
        final top = (s.height - art - 178) / 2 + 2;
        _object(c, Rect.fromLTWH((_w - art) / 2, top, art, art));
        var y = top + art + 14;
        y += _text(c, l.up(title), l.title(25), y);
        _text(c, 'Tu artista', l.body(15), y + 1);
        final low = top + art + 66;
        c.save();
        c.translate(0, low);
        _SeekPainter(
          o,
          l.theme.colorScheme,
          0.42,
          0,
          3,
        ).paint(c, const Size(_w, 40));
        c.restore();
        _play(c, Offset(_w / 2, low + 76));
    }
    c.restore();
  }

  void _background(Canvas c, Size s) {
    if (!l.original) {
      // Siempre con alto de teléfono: en una muestra apaisada se ve el centro.
      final h = math.max(s.height, _w * 1.5);
      c.save();
      c.translate(0, (s.height - h) / 2);
      _BgPainter(l.opts, 5).paint(c, Size(s.width, h));
      return c.restore();
    }
    // Original: el color de la portada baja hasta el fondo de la app.
    final bg = l.theme.scaffoldBackgroundColor;
    c.drawRect(Offset.zero & s, _fill(bg));
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(s.width * 0.3, s.height),
          [_artA.withValues(alpha: 0.62), _artA.withValues(alpha: 0)],
        ),
    );
  }

  /// Los dos colores de la portada de muestra: vecinos, del propio estilo.
  Color get _artA => l.opts.color;
  Color get _artB {
    final b = l.opts.skin.fx.second;
    if (b != null) return b;
    final h = HSLColor.fromColor(_artA);
    return h.withHue((h.hue + (l.original ? 305 : 42)) % 360).toColor();
  }

  /// Portada de muestra: un sol bajo sobre dos lomas.
  void _art(Canvas c, Rect r) {
    final dark = l.opts.light ? 0.15 : 0.4;
    c.save();
    c.clipRect(r);
    c.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(r.topLeft, r.bottomRight, [
          Color.lerp(_artB, Colors.black, dark)!,
          Color.lerp(_artA, Colors.black, dark + 0.12)!,
        ]),
    );
    c.drawCircle(
      r.topLeft + Offset(r.width * 0.6, r.height * 0.44),
      r.width * 0.23,
      _fill(Color.lerp(_artA, Colors.white, 0.55)!),
    );
    for (final (base, amp, mix) in const [
      (0.62, 0.12, 0.5),
      (0.78, -0.1, 0.72),
    ]) {
      c.drawPath(
        Path()
          ..moveTo(r.left, r.top + r.height * base)
          ..cubicTo(
            r.left + r.width * 0.33,
            r.top + r.height * (base - amp),
            r.left + r.width * 0.66,
            r.top + r.height * (base + amp),
            r.right,
            r.top + r.height * (base - amp * 0.3),
          )
          ..lineTo(r.right, r.bottom)
          ..lineTo(r.left, r.bottom)
          ..close(),
        _fill(Color.lerp(_artA, Colors.black, mix)!),
      );
    }
    c.restore();
  }

  void _shadow(Canvas c, Path p, [double a = 0.35]) => c.drawPath(
    p.shift(const Offset(0, 5)),
    Paint()
      ..color = Colors.black.withValues(alpha: a)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
  );

  /// Portada recortada con [clip], con su sombra.
  void _cut(Canvas c, Rect r, Path clip, {bool shadow = true}) {
    if (shadow) _shadow(c, clip);
    c.save();
    c.clipPath(clip);
    _art(c, r);
    c.restore();
  }

  static Path _shaped(ShapeBorder s, Rect r) => s.getOuterPath(r);

  /// Objeto central del estilo dentro de [r].
  void _object(Canvas c, Rect r) {
    final o = l.opts, m = r.center, d = r.width;
    Rect at(double k) =>
        Rect.fromCenter(center: m, width: d * k, height: d * k);
    Path round(Rect q, double rad) =>
        Path()..addRRect(RRect.fromRectAndRadius(q, Radius.circular(rad)));
    switch (o.core) {
      case SkinCore.portada || SkinCore.boya:
        final rad = o.core == SkinCore.boya ? d * 0.11 : d * 0.055;
        _cut(c, at(0.9), round(at(0.9), rad));
      case SkinCore.limpia:
        _cut(c, at(0.86), Path()..addRect(at(0.86)));
      case SkinCore.vinilo:
        final disc = Path()..addOval(at(0.98));
        _shadow(c, disc);
        c.drawPath(disc, _fill(const Color(0xFF101012)));
        for (var k = 0.46; k < 0.94; k += 0.08) {
          c.drawCircle(m, d * k / 2, _line(Colors.white, 0.8, 0.12));
        }
        for (final a in [-0.9, 2.24]) {
          c.drawArc(
            at(0.68),
            a,
            0.55,
            false,
            _line(Colors.white, d * 0.24, 0.07)..strokeCap = StrokeCap.butt,
          );
        }
        _cut(c, at(0.4), Path()..addOval(at(0.4)), shadow: false);
        c.drawCircle(m, d * 0.025, _fill(const Color(0xFF101012)));
        final pivot = m + Offset(d * 0.47, -d * 0.42);
        final tip = m + Offset(d * 0.29, d * 0.2);
        c.drawLine(pivot, tip, _line(const Color(0xFFD5D5D8), d * 0.022));
        c.drawCircle(pivot, d * 0.045, _fill(const Color(0xFFB0B0B4)));
        c.drawCircle(tip, d * 0.035, _fill(o.color));
      case SkinCore.casete:
        final q = Rect.fromCenter(center: m, width: d, height: d * 0.65);
        final body = round(q, d * 0.05);
        _shadow(c, body);
        c.drawPath(body, _fill(const Color(0xFF1C1C24)));
        c.drawPath(body, _line(o.color, 2));
        final label = Rect.fromLTWH(
          q.left + d * 0.06,
          q.top + d * 0.05,
          d * 0.88,
          d * 0.32,
        );
        _cut(c, label, round(label, d * 0.02), shadow: false);
        for (final x in [-0.2, 0.2]) {
          final p = Offset(m.dx + d * x, q.bottom - d * 0.14);
          c.drawCircle(p, d * 0.085, _fill(const Color(0xFFEDEDED)));
          c.drawCircle(p, d * 0.04, _fill(const Color(0xFF1C1C24)));
        }
      case SkinCore.planeta:
        c.drawCircle(
          m,
          d * 0.37,
          Paint()
            ..color = o.color.withValues(alpha: 0.5)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
        );
        void ring(double from) {
          c.save();
          c.translate(m.dx, m.dy);
          c.rotate(-0.35);
          c.drawArc(
            Rect.fromCenter(center: Offset.zero, width: d, height: d * 0.3),
            from,
            math.pi,
            false,
            _line(Color.lerp(o.color, Colors.white, 0.4)!, 2.6, 0.9),
          );
          c.restore();
        }

        ring(math.pi);
        _cut(c, at(0.66), Path()..addOval(at(0.66)), shadow: false);
        ring(0);
      case SkinCore.holograma:
        for (final (k, a) in const [(1.0, 0.45), (0.9, 0.9)]) {
          for (var i = 0; i < 4; i++) {
            c.drawArc(
              at(k),
              i * math.pi / 2 + (k == 1 ? 0.3 : 0.9),
              0.8,
              false,
              _line(o.color, 2, a),
            );
          }
        }
        _cut(
          c,
          at(0.66),
          _shaped(
            BeveledRectangleBorder(
              borderRadius: BorderRadius.circular(d * 0.06),
            ),
            at(0.66),
          ),
          shadow: false,
        );
      case SkinCore.sakura:
        final f = round(at(0.9), d * 0.12);
        _shadow(c, f, 0.25);
        c.drawPath(f, _fill(Colors.white));
        _cut(c, at(0.84), round(at(0.84), d * 0.095), shadow: false);
      case SkinCore.poster:
        c.save();
        c.translate(m.dx, m.dy);
        c.rotate(-0.05);
        c.translate(-m.dx, -m.dy);
        final f = Path()..addRect(at(0.9));
        _shadow(c, f, 0.5);
        c.drawPath(f, _fill(const Color(0xFFF2EFE6)));
        _cut(c, at(0.82), Path()..addRect(at(0.82)), shadow: false);
        c.restore();
      case SkinCore.pixel:
        c.drawRect(at(0.84).shift(Offset(d * 0.04, d * 0.04)), _fill(o.color));
        c.drawRect(at(0.88), _fill(o.color));
        if (o.variant == 0) {
          _pixels(c, at(0.8));
        } else {
          _art(c, at(0.8));
        }
      default:
        // Los demás ya tienen su dibujo de atrás y de adelante.
        final (double k, ShapeBorder shape) = switch (o.core) {
          SkinCore.cd => (0.92, const CircleBorder()),
          SkinCore.runas => (0.52, const StarBorder.polygon(sides: 6)),
          SkinCore.estallido => (0.62, const CircleBorder()),
          SkinCore.atomo => (0.5, const CircleBorder()),
          SkinCore.engranajes => (0.56, const CircleBorder()),
          SkinCore.lava || SkinCore.sol => (0.6, const CircleBorder()),
          SkinCore.laureles => (
            0.62,
            const StarBorder.polygon(sides: 8, rotation: 22.5),
          ),
          SkinCore.papel => (0.72, const RoundedRectangleBorder()),
          SkinCore.burbuja => (0.76, const CircleBorder()),
          SkinCore.geometria => (0.6, const RoundedRectangleBorder()),
          SkinCore.invernadero => (
            0.7,
            const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(400)),
            ),
          ),
          SkinCore.fotograma => (0.74, const RoundedRectangleBorder()),
          SkinCore.abanico => (
            0.62,
            BeveledRectangleBorder(
              borderRadius: BorderRadius.circular(d * 0.1),
            ),
          ),
          _ => (0.84, const RoundedRectangleBorder()),
        };
        // Se dibuja a 300, su tamaño real, para que los trazos no engorden.
        const real = 300.0;
        c.save();
        c.translate(r.left, r.top);
        c.scale(d / real);
        const box = Size.square(real);
        _CorePainter(o, 0, false, front: false).paint(c, box);
        c.save();
        final q = Rect.fromCircle(
          center: box.center(Offset.zero),
          radius: real * k / 2,
        );
        if (o.core == SkinCore.fotograma) {
          // Recortado: el filtro también pinta lo transparente de la capa.
          c.clipRect(q);
          c.saveLayer(
            q,
            Paint()
              ..colorFilter = const ColorFilter.mode(
                Colors.grey,
                BlendMode.saturation,
              ),
          );
        }
        _cut(c, q, _shaped(shape, q), shadow: false);
        if (o.core == SkinCore.fotograma) c.restore();
        c.restore();
        _CorePainter(o, 0, false, front: true).paint(c, box);
        c.restore();
    }
  }

  /// La misma portada en cuadraditos.
  void _pixels(Canvas c, Rect r) {
    const n = 12;
    final u = r.width / n;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final sun = math.pow(x - 6.7, 2) + math.pow(y - 4.8, 2) < 7.5;
        final hill = y > 7.4 + 1.2 * math.sin(x * 0.55);
        final near = y > 9.6 - 1.1 * math.sin(x * 0.6);
        c.drawRect(
          Rect.fromLTWH(r.left + x * u, r.top + y * u, u + 0.4, u + 0.4),
          _fill(
            near
                ? Color.lerp(_artA, Colors.black, 0.75)!
                : hill
                ? Color.lerp(_artA, Colors.black, 0.52)!
                : sun
                ? Color.lerp(_artB, Colors.white, 0.4)!
                : Color.lerp(_artB, Colors.black, 0.5 + y * 0.03)!,
          ),
        );
      }
    }
  }

  double _text(Canvas c, String text, TextStyle style, double y) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    // Letras anchas: se achica entero antes que cortarlo.
    final k = math.min(1.0, (_w - 28) / p.width);
    c.save();
    c.translate((_w - p.width * k) / 2, y);
    c.scale(k);
    p.paint(c, Offset.zero);
    c.restore();
    final h = p.height * k;
    p.dispose();
    return h;
  }

  void _play(Canvas c, Offset m) {
    final cs = l.theme.colorScheme;
    const r = 25.0;
    final q = Rect.fromCircle(center: m, radius: r);
    void frame(bool front) {
      c.save();
      c.translate(q.left, q.top);
      _PlayPainter(l.opts, cs, front).paint(c, q.size);
      c.restore();
    }

    frame(false);
    c.drawPath(
      _shaped(skinPlayShape(l.opts.skin.fx.play), q),
      _fill(cs.primary),
    );
    Path tri(Offset at, double u, double dir) => Path()
      ..moveTo(at.dx - u * 0.75 * dir, at.dy - u)
      ..lineTo(at.dx - u * 0.75 * dir, at.dy + u)
      ..lineTo(at.dx + u * 0.95 * dir, at.dy)
      ..close();
    c.drawPath(tri(m, 9, 1), _fill(cs.onPrimary));
    frame(true);
    for (final dir in [-1.0, 1.0]) {
      final p = m + Offset(58 * dir, 0);
      c.drawPath(tri(p, 7, dir), _fill(cs.onSurface));
      c.drawRect(
        Rect.fromCenter(
          center: p + Offset(8.5 * dir, 0),
          width: 2.6,
          height: 14,
        ),
        _fill(cs.onSurface),
      );
    }
  }

  @override
  bool shouldRepaint(_ThumbPainter old) =>
      old.l != l || old.kind != kind || old.title != title;
}

// ── Piezas para elegir ──

/// Muestra elegible: el aro va separado del dibujo, con tilde si está
/// elegida y más fuerte con el foco del control remoto.
class SkinPick extends StatefulWidget {
  const SkinPick({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
    this.hint,
    this.width,
    this.height,
    this.radius = 14,
    this.showLabel = true,
    this.autofocus = false,
    this.on,
  });
  final String label;
  final String? hint;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  /// Color liso de la muestra: la tilde va en blanco o negro encima.
  final Color? on;

  /// Tamaño del dibujo; sin [height] ocupa el alto que sobra.
  final double? width, height;
  final double radius;
  final bool showLabel, autofocus;

  /// Aire entre el dibujo y el aro.
  static const gap = 5.0;

  /// Alto de las dos líneas del nombre.
  static double labelHeight(BuildContext context) =>
      6 + MediaQuery.textScalerOf(context).scale(13) * 1.25 * 2 + 2;

  @override
  State<SkinPick> createState() => _SkinPickState();
}

class _SkinPickState extends State<SkinPick> {
  bool _focus = false, _hover = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final cs = Theme.of(context).colorScheme;
    final ring = _focus
        ? context.tokens.focusColor
        : w.selected
        ? cs.primary
        : _hover
        ? cs.onSurface.withValues(alpha: 0.35)
        : Colors.transparent;
    final art = AnimatedContainer(
      duration: SonoraTokens.fast,
      width: w.width == null ? null : w.width! + SkinPick.gap * 2,
      height: w.height == null ? null : w.height! + SkinPick.gap * 2,
      padding: const EdgeInsets.all(SkinPick.gap),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(w.radius + SkinPick.gap),
        border: Border.all(color: ring, width: _focus ? 3 : 2.5),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(w.radius),
              border: Border.all(
                color: cs.onSurface.withValues(alpha: 0.14),
                strokeAlign: BorderSide.strokeAlignOutside,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(w.radius),
              child: w.child,
            ),
          ),
          if (w.selected && w.on != null)
            Icon(
              Icons.check_rounded,
              size: 22,
              color: w.on!.computeLuminance() > 0.35
                  ? Colors.black
                  : Colors.white,
            )
          else if (w.selected)
            Align(
              alignment: Alignment.topRight,
              child: Container(
                margin: const EdgeInsets.all(6),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: cs.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.onPrimary, width: 1.5),
                ),
                child: Icon(Icons.check, size: 14, color: cs.onPrimary),
              ),
            ),
        ],
      ),
    );
    final tile = SizedBox(
      width: w.width == null ? null : w.width! + SkinPick.gap * 2,
      child: Column(
        mainAxisSize: w.height == null ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (w.height == null) Expanded(child: art) else art,
          if (w.showLabel) ...[
            const SizedBox(height: 6),
            SizedBox(
              height: w.height == null
                  ? SkinPick.labelHeight(context) - 6
                  : null,
              child: Text(
                w.label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.25,
                  letterSpacing: 0,
                  color: w.selected ? cs.primary : cs.onSurface,
                  fontWeight: w.selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ],
      ),
    );
    return Semantics(
      button: true,
      selected: w.selected,
      label: w.hint == null ? w.label : '${w.label}. ${w.hint}',
      excludeSemantics: true,
      onTap: w.onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(w.radius + SkinPick.gap),
        focusColor: Colors.transparent,
        hoverColor: Colors.transparent,
        autofocus: w.autofocus,
        onTap: w.onTap,
        onFocusChange: (v) => setState(() => _focus = v),
        onHover: (v) => setState(() => _hover = v),
        child: AnimatedScale(
          scale: _focus ? 1.04 : 1,
          duration: SonoraTokens.fast,
          child: tile,
        ),
      ),
    );
  }
}

/// Un estilo en la galería: mini pantalla, nombre completo y selección.
class SkinTile extends StatelessWidget {
  const SkinTile(
    this.skin,
    this.opts, {
    required this.selected,
    required this.onTap,
    this.autofocus = false,
    super.key,
  });
  final PlayerSkin skin;
  final SkinOpts opts;
  final bool selected, autofocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SkinPick(
    label: skin.name,
    hint: skin.description,
    selected: selected,
    autofocus: autofocus,
    onTap: onTap,
    child: SkinThumb(opts),
  );
}

/// Muestra quieta del visualizador del estilo.
class SkinVizSample extends StatelessWidget {
  const SkinVizSample(this.opts, {super.key});
  final SkinOpts opts;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _VizPainter(opts, Theme.of(context).colorScheme, 4.2, true),
  );
}
