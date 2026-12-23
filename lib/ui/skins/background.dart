part of '../player_skins.dart';

// Reloj de animación y fondos animados de cada estilo.
/// Reloj de animación compartido por fondo, portada y barras.
class SkinClock extends StatefulWidget {
  const SkinClock({
    super.key,
    required this.builder,
    this.speed = 1,
    this.fps = 0,
  });
  final Widget Function(BuildContext context, double t) builder;
  final double speed;

  /// Cuadros por segundo; 0 = todos los que dé la pantalla.
  final int fps;

  @override
  State<SkinClock> createState() => _SkinClockState();
}

class _SkinClockState extends State<SkinClock>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(hours: 1),
  )..repeat();

  // El reloj no vuelve a cero al terminar la hora: así nada salta.
  double _base = 0, _last = 0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        widget.speed == 0;
    if (still) {
      _c.stop();
      return widget.builder(context, 0);
    }
    if (!_c.isAnimating) _c.repeat();
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        if (_c.value < _last) _base += 3600;
        _last = _c.value;
        var sec = _base + _c.value * 3600;
        if (widget.fps > 0) sec = (sec * widget.fps).floor() / widget.fps;
        return widget.builder(context, sec * widget.speed);
      },
    );
  }
}

double _speed(SkinOpts o) => switch (o.motion) {
  0 => 0,
  2 => 1.8,
  _ => 1,
};

/// Cuadros por segundo: 12 en «Cuadro a cuadro» y 30 para fondos en la TV,
/// que suele tener poca potencia.
int _fps(SkinOpts o, {bool background = false}) => o.motion == 3
    ? 12
    : background && DeviceInfo.form == DeviceForm.tv
    ? 30
    : 0;

/// Fondo animado del estilo: una capa quieta, que se dibuja una sola vez, y
/// otra que se mueve.
class SkinBackground extends StatelessWidget {
  const SkinBackground(this.opts, {this.calm, super.key});
  final SkinOpts opts;

  /// Versión tranquila para ir detrás de listas y textos: solo atmósfera y
  /// dibujo apoyado en los bordes. Con null se deduce: el fondo de toda la
  /// app va por detrás del Scaffold; el del reproductor, adentro.
  final bool? calm;

  @override
  Widget build(BuildContext context) {
    final scene = _scenes[opts.skin.id];
    if (scene == null) return const SizedBox.expand();
    final quiet = calm ?? Scaffold.maybeOf(context) == null;
    final fps = _fps(opts, background: true);
    final still = RepaintBoundary(
      child: CustomPaint(
        isComplex: true,
        painter: _ScenePainter(opts, calm: quiet),
        child: const SizedBox.expand(),
      ),
    );
    if (!scene.moves(calm: quiet)) return still;
    return Stack(
      fit: StackFit.expand,
      children: [
        still,
        RepaintBoundary(
          child: SkinClock(
            speed: _speed(opts),
            // Detrás de las listas alcanza con 30 cuadros: gasta menos batería.
            fps: quiet && fps == 0 ? 30 : fps,
            builder: (context, t) => CustomPaint(
              painter: _ScenePainter(opts, t: t, calm: quiet),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ],
    );
  }
}

/// Una de las dos capas: la quieta ([t] nulo) o la que se mueve.
class _ScenePainter extends CustomPainter {
  _ScenePainter(this.o, {this.t, this.calm = false});
  final SkinOpts o;
  final double? t;
  final bool calm;

  @override
  void paint(Canvas c, Size s) {
    if (s.isEmpty) return;
    final scene = _scenes[o.skin.id]!;
    final g = _Geo(s, calm: calm);
    c
      ..save()
      ..clipRect(g.r);
    final time = t;
    time == null ? scene.still(c, g, o) : scene.motion?.call(c, g, o, time);
    c.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.t != t || old.o != o || old.calm != calm;
}

/// Las dos capas juntas en un instante fijo, para miniaturas.
class _BgPainter extends CustomPainter {
  _BgPainter(this.o, this.t);
  final SkinOpts o;
  final double t;

  @override
  void paint(Canvas c, Size s) {
    if (!_scenes.containsKey(o.skin.id)) return;
    _ScenePainter(o).paint(c, s);
    _ScenePainter(o, t: t).paint(c, s);
  }

  /// Halo suave: cae de a poco, sin borde visible.
  static void _glow(
    Canvas c,
    Offset at,
    double radius,
    Color color,
    double a,
  ) => c.drawCircle(
    at,
    radius,
    Paint()
      ..shader = RadialGradient(
        colors: [
          for (final k in const [1.0, 0.72, 0.36, 0.11, 0.0])
            color.withValues(alpha: (a * k).clamp(0, 1)),
        ],
        stops: const [0, 0.22, 0.48, 0.75, 1],
      ).createShader(Rect.fromCircle(center: at, radius: radius)),
  );

  @override
  bool shouldRepaint(_BgPainter old) => old.t != t || old.o != o;
}
