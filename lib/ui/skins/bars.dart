part of '../player_skins.dart';

// Barras que bailan y otros adornos.
/// Barras que bailan con la música (simuladas: el audio no se analiza).
class SkinBars extends StatelessWidget {
  const SkinBars(this.opts, {super.key, this.height = 36});
  final SkinOpts opts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final playing = context.select<PlayerController, bool>((p) => p.playing);
    return SkinClock(
      speed: _speed(opts) == 0 ? 0 : 1,
      fps: _fps(opts),
      builder: (context, t) => CustomPaint(
        size: Size(double.infinity, height),
        painter: _VizPainter(
          opts,
          Theme.of(context).colorScheme,
          playing ? t : 0,
          playing,
        ),
      ),
    );
  }
}

/// Elegir y ajustar el estilo sin salir del reproductor.
Future<void> showSkinSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 720),
  builder: (ctx) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.86,
    maxChildSize: 0.95,
    builder: (ctx, scroll) => SkinPicker(controller: scroll),
  ),
);
