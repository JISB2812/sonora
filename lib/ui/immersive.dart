import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../core/models.dart';
import '../core/player_controller.dart';

/// Colores sacados de una portada (se guardan por canción).
class CoverPalette {
  const CoverPalette(this.colors);
  final List<Color> colors;

  static final Map<String, CoverPalette> _cache = {};

  static CoverPalette? cached(String id) => _cache[id];

  static Future<CoverPalette> of(Track t) async {
    final hit = _cache[t.id];
    if (hit != null) return hit;
    final provider = CachedNetImage.of(t.thumb);
    final scheme = await ColorScheme.fromImageProvider(
      provider: provider,
      brightness: Brightness.dark,
    );
    final p = CoverPalette([
      scheme.primary,
      scheme.tertiary,
      scheme.secondary,
      scheme.primaryContainer,
    ]);
    _cache[t.id] = p;
    return p;
  }
}

/// Fondo inmersivo: la portada muy difuminada girando despacio y manchas de
/// sus colores que se mueven y laten con la música.
class ImmersiveBackground extends StatefulWidget {
  const ImmersiveBackground(this.track, {super.key});
  final Track track;

  @override
  State<ImmersiveBackground> createState() => _ImmersiveBackgroundState();
}

class _ImmersiveBackgroundState extends State<ImmersiveBackground>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 60),
  )..repeat();
  CoverPalette? _pal;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ImmersiveBackground old) {
    super.didUpdateWidget(old);
    if (old.track.id != widget.track.id) _load();
  }

  Future<void> _load() async {
    final id = widget.track.id;
    final hit = CoverPalette.cached(id);
    if (hit != null) {
      setState(() => _pal = hit);
      return;
    }
    try {
      final p = await CoverPalette.of(widget.track);
      if (mounted && widget.track.id == id) setState(() => _pal = p);
    } catch (_) {}
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playing = context.select<PlayerController, bool>((p) => p.playing);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
    final colors =
        _pal?.colors ??
        const [
          Color(0xFF7B2FF7),
          Color(0xFFFF5A5F),
          Color(0xFF2F80ED),
          Color(0xFF111111),
        ];
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Colors.black),
        AnimatedBuilder(
          animation: _c,
          builder: (_, child) => Transform.rotate(
            angle: _c.value * 2 * math.pi,
            child: Transform.scale(scale: 2.2, child: child),
          ),
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 40, sigmaY: 40),
            child: Opacity(
              opacity: 0.55,
              child: Image(
                // Imagen chica: el desenfoque es barato y se ve igual.
                image: ResizeImage(
                  CachedNetImage.of(widget.track.thumb),
                  width: 64,
                ),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox(),
              ),
            ),
          ),
        ),
        AnimatedBuilder(
          animation: _c,
          builder: (_, _) =>
              CustomPaint(painter: _BlobPainter(colors, _c.value, playing)),
        ),
        // Oscurece abajo para que se lean los controles.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x80000000),
                Color(0x40000000),
                Color(0xB3000000),
                Color(0xD9000000),
              ],
              stops: [0, 0.3, 0.6, 1],
            ),
          ),
        ),
      ],
    );
  }
}

class _BlobPainter extends CustomPainter {
  _BlobPainter(this.colors, this.v, this.playing);
  final List<Color> colors;
  final double v;
  final bool playing;

  @override
  void paint(Canvas canvas, Size s) {
    final a = v * 2 * math.pi;
    final r = math.max(s.width, s.height);
    for (var i = 0; i < 4; i++) {
      final k = i + 1.0;
      final c = Offset(
        s.width * (0.5 + 0.38 * math.sin(a * k * 0.9 + i * 1.7)),
        s.height * (0.5 + 0.38 * math.cos(a * (5 - k) * 0.7 + i)),
      );
      // Latido suave mientras suena.
      final beat = playing ? 1 + 0.08 * math.sin(a * 60 + i * 2) : 1.0;
      final rad = r * (0.35 + 0.08 * i) * beat;
      final col = colors[i % colors.length];
      canvas.drawCircle(
        c,
        rad,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(
            colors: [col.withValues(alpha: 0.45), col.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: c, radius: rad)),
      );
    }
  }

  @override
  bool shouldRepaint(_BlobPainter old) =>
      old.v != v || old.colors != colors || old.playing != playing;
}
