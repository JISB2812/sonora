part of '../player_skins.dart';

// Escenas de los estilos: tabla, medidas y ayudas de dibujo. Los dibujos
// están en scenes_espacio, scenes_ciudad, scenes_naturaleza y scenes_materia.

/// Una escena: lo quieto (paisaje, papel, tramas) y lo que se mueve.
class _Scene {
  const _Scene(this.still, [this.motion, this.calmMotion = false]);
  final void Function(Canvas c, _Geo g, SkinOpts o) still;
  final void Function(Canvas c, _Geo g, SkinOpts o, double t)? motion;

  /// En la versión tranquila también hay algo para mover.
  final bool calmMotion;

  bool moves({required bool calm}) => motion != null && (!calm || calmMotion);
}

const _scenes = <String, _Scene>{
  'futurista': _Scene(_futuristaStill, _futuristaMotion, true),
  'tocadiscos': _Scene(_tocadiscosStill),
  'anime': _Scene(_animeStill, _animeMotion),
  'rock': _Scene(_rockStill, _rockMotion, true),
  'retro80': _Scene(_retroStill, _retroMotion, true),
  'galaxia': _Scene(_galaxiaStill, _galaxiaMotion, true),
  'oceano': _Scene(_oceanoStill, _oceanoMotion, true),
  'minimal': _Scene(_minimalStill),
  'pixel': _Scene(_pixelStill, _pixelMotion),
  'cyberpunk': _Scene(_cyberStill, _cyberMotion),
  'aurora': _Scene(_auroraStill, _auroraMotion, true),
  'lava': _Scene(_lavaStill, _lavaMotion, true),
  'matrix': _Scene(_matrixStill, _matrixMotion, true),
  'vaporwave': _Scene(_vaporStill, _vaporMotion),
  'vinilo': _Scene(_viniloStill, _viniloMotion),
  'grunge': _Scene(_grungeStill),
  'y2k': _Scene(_y2kStill, _y2kMotion),
  'zen': _Scene(_zenStill, _zenMotion),
  'solar': _Scene(_solarStill, _solarMotion, true),
  'sinfonia': _Scene(_sinfoniaStill, _sinfoniaMotion),
  'club': _Scene(_clubStill, _clubMotion, true),
  'espacial': _Scene(_espacialStill, _espacialMotion, true),
  'animeneon': _Scene(_neonStill, _neonMotion),
  'gremio': _Scene(_gremioStill, _gremioMotion, true),
  'aero': _Scene(_aeroStill, _aeroMotion),
  'bosque': _Scene(_bosqueStill, _bosqueMotion),
  'bauhaus': _Scene(_bauhausStill),
  'terrario': _Scene(_terrarioStill, _terrarioMotion),
  'steampunk': _Scene(_steamStill, _steamMotion, true),
  'noir': _Scene(_noirStill, _noirMotion),
  'gatsby': _Scene(_gatsbyStill, _gatsbyMotion),
  'sistema': _Scene(_sistemaStill, _sistemaMotion, true),
  'shonen': _Scene(_shonenStill, _shonenMotion),
};

/// Medidas de una escena. Todo sale del lado corto, así la composición es la
/// misma en una miniatura, un celular o una TV.
class _Geo {
  _Geo(this.s, {this.calm = false});
  final Size s;
  final bool calm;

  late final double w = s.width, h = s.height, u = math.min(w, h);
  late final Rect r = Offset.zero & s;

  /// Miniatura del selector.
  late final bool thumb = !calm && u < 220;
  late final bool land = w > h * 1.15;
  bool get full => !calm && !thumb;

  /// Grosor de trazo: 1 = un punto en un celular.
  double px(double v) => math.max(0.5, v * (u / 400).clamp(0.45, 2.2));

  /// Elige según dónde se ve.
  T pick<T>({required T full, required T calm, required T thumb, T? land}) =>
      this.calm
      ? calm
      : this.thumb
      ? thumb
      : this.land
      ? land ?? full
      : full;

  /// Centro de la portada: el dibujo se arma alrededor.
  late final Offset focus = thumb
      ? Offset(w * 0.5, h * 0.42)
      : land
      ? Offset(w * 0.22, h * 0.54)
      : Offset(w * 0.5, h * 0.33);

  /// Horizonte de los paisajes: bajo la portada, o al pie si es fondo.
  late final double hy =
      h * pick(full: 0.56, calm: 0.93, thumb: 0.66, land: 0.72);

  /// Cuánto se puede ver algo en ese punto: menos sobre títulos y botones.
  double clear(Offset at) {
    if (thumb) return 1;
    final k = land ? (at.dx / w - 0.38) / 0.12 : (at.dy / h - 0.42) / 0.14;
    return 1 - 0.78 * k.clamp(0.0, 1.0);
  }

  /// Cantidad según la superficie: igual densidad en celular y TV.
  int count(double n) =>
      (n * (w * h / (u * u) / 2).clamp(0.6, 1.6) * (thumb ? 0.6 : 1)).round();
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
  for (var i = 0; i <= rays; i++) {
    final a = math.pi + i * math.pi / rays;
    c.drawLine(_polar(at, r * 0.5, a), _polar(at, r, a), p);
  }
}

Path _diamond(Offset at, double r) => Path()
  ..moveTo(at.dx, at.dy - r)
  ..lineTo(at.dx + r * 0.7, at.dy)
  ..lineTo(at.dx, at.dy + r)
  ..lineTo(at.dx - r * 0.7, at.dy)
  ..close();

Color _mix(Color a, Color b, double k) => Color.lerp(a, b, k)!;

Paint _grad(
  Rect r,
  List<Color> colors, {
  List<double>? stops,
  Alignment from = Alignment.topCenter,
  Alignment to = Alignment.bottomCenter,
}) => Paint()
  ..shader = LinearGradient(
    begin: from,
    end: to,
    colors: colors,
    stops: stops,
  ).createShader(r);

void _sky(Canvas c, _Geo g, List<Color> colors, [List<double>? stops]) =>
    c.drawRect(g.r, _grad(g.r, colors, stops: stops));

/// Relleno con dos tonos vecinos, de arriba (con luz) hacia abajo.
void _body(Canvas c, Path p, Color top, Color bottom, [Rect? r]) =>
    c.drawPath(p, _grad(r ?? p.getBounds(), [top, bottom]));

/// Ruido suave entre -1 y 1.
double _noise(double x, num seed) =>
    (math.sin(x + seed * 1.7) +
        0.5 * math.sin(x * 2.13 + seed * 3.1) +
        0.25 * math.sin(x * 4.37 + seed * 5.3)) /
    1.75;

/// Zona bajo una curva y = f(x), hasta el pie.
Path _under(_Geo g, double Function(double x) f) {
  final step = math.max(1.5, g.w / 180);
  final p = Path()..moveTo(0, g.h + 1);
  for (var x = 0.0; x < g.w + step; x += step) {
    p.lineTo(x, f(x));
  }
  return p
    ..lineTo(g.w + step, g.h + 1)
    ..close();
}

/// Lomas: curva suave a la altura [base] (en puntos).
Path _hills(_Geo g, double base, double amp, double freq, num seed) =>
    _under(g, (x) => base - amp * _noise(x / g.u * freq, seed));

/// Montañas con picos y laderas cóncavas.
Path _peaks(_Geo g, double base, double amp, double freq, num seed) =>
    _under(g, (x) {
      final v = x / g.u * freq + seed;
      double pk(double q) => 1 - math.sin(q).abs();
      return base -
          amp *
              (0.62 * pk(v) * (0.7 + 0.3 * math.sin(v * 0.37 + seed)) +
                  0.26 * pk(v * 2.3 + seed) +
                  0.12 * pk(v * 5.1 + seed * 2));
    });

/// Malla de colores: para telones, luces y humo, sin desenfoques.
void _mesh(
  Canvas c,
  int cols,
  int rows,
  Offset Function(double i, double j) at,
  Color Function(double i, double j) color, [
  BlendMode mode = BlendMode.srcOver,
]) {
  final n = (cols + 1) * (rows + 1);
  final pos = Float32List(n * 2);
  final col = Int32List(n);
  var q = 0;
  for (var j = 0; j <= rows; j++) {
    for (var i = 0; i <= cols; i++, q++) {
      final p = at(i / cols, j / rows);
      pos[q * 2] = p.dx;
      pos[q * 2 + 1] = p.dy;
      col[q] = color(i / cols, j / rows).toARGB32();
    }
  }
  final idx = Uint16List(cols * rows * 6);
  q = 0;
  for (var j = 0; j < rows; j++) {
    for (var i = 0; i < cols; i++) {
      final a = j * (cols + 1) + i, b = a + cols + 1;
      idx.setAll(q, [a, a + 1, b, a + 1, b + 1, b]);
      q += 6;
    }
  }
  final v = ui.Vertices.raw(
    ui.VertexMode.triangles,
    pos,
    colors: col,
    indices: idx,
  );
  c.drawVertices(v, BlendMode.dst, Paint()..blendMode = mode);
  v.dispose();
}

/// Punto de luz redondo con halo tenue.
void _mote(Canvas c, Offset at, double r, Color color, double a) {
  c
    ..drawCircle(at, r * 2.6, _fill(color, a * 0.15))
    ..drawCircle(at, r, _fill(color, a));
}

/// Partículas que caen (o suben con [t] negativo). Entran y salen por fuera
/// de la pantalla, así no hay saltos. Tamaños: muchas chicas, pocas grandes.
void _drift(
  _Geo g,
  double t,
  int n,
  void Function(Offset at, double size, int i, double clear) draw, {
  double speed = 0.05,
  double sway = 0.035,
  int seed = 5,
}) {
  final rnd = math.Random(seed);
  final m = g.u * 0.08, h = g.h + m * 2;
  for (var i = 0; i < n; i++) {
    final x = rnd.nextDouble() * g.w, y0 = rnd.nextDouble() * h;
    final z = math.pow(rnd.nextDouble(), 2.2).toDouble();
    final at = Offset(
      x + g.u * sway * math.sin(t * 0.5 + i * 1.3),
      (y0 + t * speed * g.u * (0.55 + 0.8 * z)) % h - m,
    );
    draw(at, z, i, g.clear(at));
  }
}

/// Cielo de estrellas: muchas tenues, pocas brillantes y con otro tono.
void _stars(
  Canvas c,
  _Geo g,
  int n, {
  double top = 0,
  double bottom = 1,
  double alpha = 1,
  Color tint = const Color(0xFFBFD4FF),
  int seed = 1,
}) {
  final rnd = math.Random(seed);
  // En la app solo brillan arriba, lejos de las listas.
  if (g.calm) {
    bottom = 0.15;
    n = n ~/ 4;
  }
  for (var i = 0; i < n; i++) {
    final x = rnd.nextDouble() * g.w, yk = rnd.nextDouble();
    final z = math.pow(rnd.nextDouble(), 5).toDouble();
    // Se apagan al acercarse al horizonte.
    final a = alpha * (0.22 + 0.78 * z) * (1 - math.pow(yk, 3));
    final at = Offset(x, g.h * (top + (bottom - top) * yk));
    final r = g.px(0.55 + 1.15 * z) * (g.thumb ? 1.1 : 1);
    final col = _mix(Colors.white, tint, rnd.nextDouble());
    z > 0.55
        ? _mote(c, at, r, col, a)
        : c.drawCircle(at, r, _fill(col, a * 0.85));
  }
}

/// Unas pocas estrellas que titilan sobre las quietas.
void _twinkle(
  Canvas c,
  _Geo g,
  double t,
  int n, {
  double bottom = 0.5,
  Color color = Colors.white,
  int seed = 41,
}) {
  final rnd = math.Random(seed);
  for (var i = 0; i < n; i++) {
    final at = Offset(rnd.nextDouble() * g.w, rnd.nextDouble() * g.h * bottom);
    final z = (math.sin(t * (0.5 + rnd.nextDouble() * 0.6) + i * 2) + 1) / 2;
    _mote(c, at, g.px(0.8 + rnd.nextDouble() * 0.9), color, 0.75 * z * z);
  }
}

/// Destello de cuatro puntas con lados cóncavos.
Path _sparkle(Offset at, double r) {
  final p = Path()..moveTo(at.dx, at.dy - r);
  for (var i = 1; i <= 4; i++) {
    final q = _polar(at, r, -math.pi / 2 + i * math.pi / 2);
    p.quadraticBezierTo(at.dx, at.dy, q.dx, q.dy);
  }
  return p..close();
}

/// Oscurece los bordes para que el centro tenga la luz.
void _vignette(Canvas c, _Geo g, Color color, double a, [Offset? at]) {
  final q = at ?? g.focus;
  c.drawRect(
    g.r,
    Paint()
      ..shader = RadialGradient(
        center: Alignment(q.dx / g.w * 2 - 1, q.dy / g.h * 2 - 1),
        radius: math.max(g.w, g.h) / g.u * 0.85,
        colors: [
          color.withValues(alpha: 0),
          color.withValues(alpha: a * 0.25),
          color.withValues(alpha: a),
        ],
        stops: const [0.25, 0.6, 1],
      ).createShader(g.r),
  );
}

/// Nube: copos redondos arriba y base que se deshace.
void _cloud(
  Canvas c,
  Offset at,
  double w,
  Color light,
  Color shade,
  double a, [
  int seed = 1,
]) {
  final rnd = math.Random(seed);
  final p = Path();
  const n = 7;
  for (var i = 0; i < n; i++) {
    final k = i / (n - 1);
    final r = w * (0.075 + 0.12 * math.sin(math.pi * (0.12 + k * 0.76)));
    final e = r * (0.85 + 0.35 * rnd.nextDouble());
    p.addOval(
      Rect.fromCircle(
        center: at + Offset(w * (k - 0.5) * 0.8, -e * 0.55),
        radius: e,
      ),
    );
  }
  p.addRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(center: at, width: w, height: w * 0.12),
      Radius.circular(w * 0.06),
    ),
  );
  c.drawPath(
    p,
    _grad(
      p.getBounds(),
      [
        light.withValues(alpha: a),
        _mix(light, shade, 0.5).withValues(alpha: a * 0.85),
        shade.withValues(alpha: 0),
      ],
      stops: const [0, 0.55, 1],
    ),
  );
}

/// Hojita sumada a un trazado (para dibujar muchas de una sola vez).
void _addLeaf(Path p, Offset at, double len, double ang, [double fat = 0.32]) {
  final tip = _polar(at, len, ang), m = _polar(at, len * 0.42, ang);
  final a = _polar(m, len * fat, ang - math.pi / 2);
  final b = _polar(m, len * fat, ang + math.pi / 2);
  p
    ..moveTo(at.dx, at.dy)
    ..quadraticBezierTo(a.dx, a.dy, tip.dx, tip.dy)
    ..quadraticBezierTo(b.dx, b.dy, at.dx, at.dy);
}

/// Helecho: nervio curvo con hojitas que se achican hacia la punta.
void _fern(
  Canvas c,
  Offset base,
  double len,
  double ang,
  double bend,
  Color light,
  Color dark, {
  int n = 16,
}) {
  final p = Path();
  final tip = _polar(base, len, ang + bend);
  final mid = _polar(base, len * 0.62, ang);
  Offset at(double k) =>
      base * ((1 - k) * (1 - k)) + mid * (2 * k * (1 - k)) + tip * (k * k);
  for (var i = 2; i <= n; i++) {
    final k = i / n;
    final q = at(k);
    final d = (at(math.min(1, k + 0.02)) - at(k - 0.02)).direction;
    final l = len * 0.27 * math.pow(math.sin(math.pi * (0.16 + 0.84 * k)), 0.8);
    _addLeaf(p, q, l + len * 0.02, d - 1.02, 0.17);
    _addLeaf(p, q, l + len * 0.02, d + 1.02, 0.17);
  }
  final r = p.getBounds();
  c
    ..drawPath(p, _grad(r, [light, dark]))
    ..drawPath(
      Path()
        ..moveTo(base.dx, base.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, tip.dx, tip.dy),
      _line(dark, math.max(0.6, len * 0.012)),
    );
}

/// Palmera a contraluz: tronco que se afina y hojas con flecos.
void _palm(Canvas c, Offset base, double tall, double lean, Color color) {
  final top = base + Offset(tall * lean, -tall);
  final mid = base + Offset(tall * lean * 0.15, -tall * 0.55);
  final a = tall * 0.028, b = tall * 0.014;
  c.drawPath(
    Path()
      ..moveTo(base.dx - a, base.dy)
      ..quadraticBezierTo(mid.dx - b * 1.3, mid.dy, top.dx - b, top.dy)
      ..lineTo(top.dx + b, top.dy)
      ..quadraticBezierTo(mid.dx + b * 1.3, mid.dy, base.dx + a, base.dy)
      ..close(),
    _fill(color),
  );
  final leaves = Path(), spines = Path();
  for (final (ang, len) in const [
    (-2.95, 0.36),
    (-2.55, 0.42),
    (-2.1, 0.38),
    (-1.62, 0.32),
    (-1.15, 0.37),
    (-0.68, 0.42),
    (-0.25, 0.37),
    (0.12, 0.28),
    (3.0, 0.27),
  ]) {
    final l = tall * len;
    final m = _polar(top, l * 0.6, ang) - Offset(0, l * 0.16);
    final e = _polar(top, l, ang) + Offset(0, l * 0.42);
    spines
      ..moveTo(top.dx, top.dy)
      ..quadraticBezierTo(m.dx, m.dy, e.dx, e.dy);
    for (var i = 1; i <= 15; i++) {
      final k = i / 15.5;
      final q = top * ((1 - k) * (1 - k)) + m * (2 * k * (1 - k)) + e * (k * k);
      final dir = ((m - top) * (2 * (1 - k)) + (e - m) * (2 * k)).direction;
      final f = l * 0.30 * math.pow(math.sin(math.pi * (0.1 + k * 0.82)), 0.7);
      // Los flecos cuelgan: giran hacia abajo.
      for (final side in const [-0.75, 0.75]) {
        final v = Offset.fromDirection(dir + side) + const Offset(0, 0.45);
        _addLeaf(leaves, q, f.toDouble(), v.direction, 0.09);
      }
    }
  }
  c
    ..drawPath(leaves, _fill(color))
    ..drawPath(spines, _line(color, math.max(0.6, tall * 0.009)));
}

/// Piso en perspectiva: líneas que fugan al horizonte y se pierden.
void _floorRays(Canvas c, _Geo g, double hy, Color color, double a) {
  final r = Rect.fromLTRB(0, hy, g.w, g.h);
  final p = Path();
  final gap = g.u * 0.022;
  final n = (g.w / gap / 2).ceil();
  for (var i = -n; i <= n; i++) {
    final x = g.w / 2 + i * gap;
    p
      ..moveTo(x, hy)
      ..lineTo(g.w / 2 + i * gap * 9, g.h);
  }
  c.drawPath(
    p,
    _grad(
        r,
        [
          color.withValues(alpha: 0),
          color.withValues(alpha: a * 0.55),
          color.withValues(alpha: a),
        ],
        stops: const [0, 0.3, 1],
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = g.px(1),
  );
}

/// Las líneas cruzadas del piso, que avanzan hacia quien mira.
void _floorSteps(Canvas c, _Geo g, double hy, Color color, double a, double t) {
  const n = 13;
  const far = 1 / (0.35 + n * 0.65);
  for (var i = 0; i < n; i++) {
    final z = n - i - (t % 1);
    final y = hy + (g.h - hy) / (0.35 + z * 0.65);
    if (y > g.h + 2) continue;
    final k = ((y - hy) / (g.h - hy)).clamp(0.0, 1.0);
    c.drawLine(
      Offset(0, y),
      Offset(g.w, y),
      _line(color, g.px(0.6 + 0.8 * k), a * ((k - far) * 3.2).clamp(0, 1)),
    );
  }
}

/// Fuego: una malla de calor con lenguas que suben y se deshacen. Sin bordes
/// duros ni desenfoques.
void _fire(
  Canvas c,
  _Geo g,
  double t,
  Color hot,
  Color cool,
  double height, [
  double a = 1,
]) {
  if (a <= 0 || height <= 0) return;
  final cols = (g.w / g.u * 62).round().clamp(48, 130);
  for (var l = 0; l < 3; l++) {
    final tall = height * (1.15 - l * 0.27);
    final f = 5.5 + l * 3.4;
    double tongue(double x) {
      final v = x * f + l * 2.7;
      final n =
          0.5 +
          0.5 *
              (0.62 * math.sin(v + 0.8 * math.sin(t * 0.33 + v * 0.45)) +
                  0.38 * math.sin(v * 2.27 - t * 0.55 + l));
      return 0.16 + 0.84 * math.pow(n, 2.1);
    }

    _mesh(
      c,
      cols,
      7,
      (i, j) {
        final x = (i * 1.12 - 0.06) * g.w / g.u;
        final e = tongue(x);
        // Las puntas se peinan con el aire.
        final lean = j * j * e * 0.13 * math.sin(t * 0.7 + x * 3.1 + l);
        return Offset((x + lean) * g.u, g.h + 1 - tall * e * j);
      },
      (i, j) {
        final x = (i * 1.12 - 0.06) * g.w / g.u;
        final e = tongue(x);
        final core = _mix(hot, cool, math.min(1, j * 1.5 + 0.25 * (2 - l)));
        final body = math.pow(1 - j, 1.25) * (0.55 + 0.45 * e);
        return core.withValues(alpha: (body * a * 0.62).clamp(0, 1));
      },
      BlendMode.plus,
    );
  }
}

/// Tinta que se aclara donde van títulos y botones.
Paint _clearInk(_Geo g, Color color, double a) => g.full
    ? _grad(
        g.r,
        [
          color.withValues(alpha: a),
          color.withValues(alpha: a),
          color.withValues(alpha: a * 0.14),
          color.withValues(alpha: a * 0.14),
        ],
        stops: g.land ? const [0, 0.36, 0.52, 1] : const [0, 0.40, 0.56, 1],
        from: g.land ? Alignment.centerLeft : Alignment.topCenter,
        to: g.land ? Alignment.centerRight : Alignment.bottomCenter,
      )
    : _fill(color, a);

/// Líneas de televisor, muy tenues, para los estilos retro.
void _scanlines(Canvas c, _Geo g, double amount) {
  if (amount <= 0 || !g.full) return;
  final p = Path();
  for (var y = 0.0; y < g.h; y += 4) {
    p.addRect(Rect.fromLTWH(0, y, g.w, 1.4));
  }
  c.drawPath(p, _fill(Colors.black, 0.10 * amount));
}

/// Trama de puntos que crecen según [k] (0 a 1).
void _tone(
  Canvas c,
  _Geo g,
  Paint paint,
  double Function(double x, double y) k, {
  double? step,
}) {
  final d = step ?? g.u * (g.thumb ? 0.05 : 0.026);
  final p = Path();
  var odd = false;
  for (var y = 0.0; y < g.h + d; y += d * 0.866) {
    for (var x = odd ? d / 2 : 0.0; x < g.w + d; x += d) {
      final r = k(x / g.w, y / g.h).clamp(0.0, 1.0) * d * 0.56;
      if (r > d * 0.07) {
        p.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
      }
    }
    odd = !odd;
  }
  c.drawPath(p, paint);
}

/// Fibras y motas de papel, redondas y apenas visibles.
void _paper(Canvas c, _Geo g, Color ink, double a, int seed) {
  final rnd = math.Random(seed);
  for (var l = 0; l < 3; l++) {
    final p = Path();
    for (var i = 0; i < g.count(70); i++) {
      p.addOval(
        Rect.fromCircle(
          center: Offset(rnd.nextDouble() * g.w, rnd.nextDouble() * g.h),
          radius: g.px(0.45 + l * 0.35),
        ),
      );
    }
    c.drawPath(p, _fill(ink, a * (1 - l * 0.28)));
  }
}

/// Vetas de madera a lo largo del eje x.
void _wood(
  Canvas c,
  Rect r,
  double unit,
  Color light,
  Color dark,
  double a, [
  int seed = 3,
]) {
  c
    ..save()
    ..clipRect(r);
  final rnd = math.Random(seed);
  final gap = unit * 0.013;
  final step = math.max(4.0, unit / 32);
  for (var y = -unit * 0.1; y < r.height + unit * 0.1; y += gap) {
    final p = Path();
    final jit = gap * rnd.nextDouble() * 0.8;
    for (var x = 0.0; x <= r.width + step; x += step) {
      final v = x / unit, q = y / unit;
      // El mismo campo para todas: las vetas corren juntas y se abren.
      final yy =
          y +
          jit +
          unit * 0.055 * _noise(v * 1.5 + q * 0.9, seed) +
          unit * 0.02 * math.sin(v * 3.1 - q * 5 + seed);
      x == 0 ? p.moveTo(r.left, r.top + yy) : p.lineTo(r.left + x, r.top + yy);
    }
    final z = rnd.nextDouble();
    c.drawPath(
      p,
      _line(
        z < 0.3 ? light : dark,
        gap * (0.18 + 0.75 * rnd.nextDouble() * z),
        a * (0.25 + 0.75 * z),
      ),
    );
  }
  c.restore();
}
