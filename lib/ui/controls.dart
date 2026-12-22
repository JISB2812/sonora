import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/chapters.dart';
import '../core/library.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import 'kit/undo.dart';
import 'kit/components.dart';
import 'player_skins.dart';

class TransportControls extends StatelessWidget {
  const TransportControls({
    super.key,
    this.big = false,
    this.autofocusPlay = false,
  });
  final bool big;
  final bool autofocusPlay;

  Widget _play(PlayerController p, double s, SkinLook? look) =>
      IconButton.filled(
        autofocus: autofocusPlay,
        tooltip: p.playing ? 'Pausa' : 'Reproducir',
        iconSize: s,
        style: look == null
            ? null
            : ButtonStyle(
                shape: WidgetStatePropertyAll(skinPlayShape(look.fx.play)),
              ),
        onPressed: p.current == null ? null : p.togglePlay,
        icon: PlayPauseIcon(playing: p.playing),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerController>();
    final s = big ? 40.0 : 26.0;
    final busy = p.loading || p.buffering;
    final look = SkinLook.of(context);
    final play = _play(p, s, look);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (big)
          IconButton(
            tooltip: 'Aleatorio',
            isSelected: p.shuffle,
            onPressed: p.toggleShuffle,
            icon: const Icon(Icons.shuffle),
          ),
        IconButton(
          tooltip: 'Anterior',
          iconSize: s,
          onPressed: p.current == null ? null : p.previous,
          icon: const Icon(Icons.skip_previous_rounded),
        ),
        // Lugar para el adorno del botón (rayos, laureles…).
        if (big && look != null) const SizedBox(width: 8),
        SizedBox(
          width: s * 1.8,
          height: s * 1.8,
          child: busy && p.current != null
              ? Padding(
                  padding: EdgeInsets.all(s * 0.4),
                  child: const CircularProgressIndicator(strokeWidth: 3),
                )
              : big && look != null
              ? SkinPlayFrame(look: look, child: play)
              : play,
        ),
        if (big && look != null) const SizedBox(width: 8),
        IconButton(
          tooltip: 'Siguiente',
          iconSize: s,
          onPressed: p.current == null ? null : p.next,
          icon: const Icon(Icons.skip_next_rounded),
        ),
        if (big)
          IconButton(
            tooltip: 'Repetir',
            isSelected: p.repeat != LoopMode.off,
            onPressed: p.cycleRepeat,
            icon: Icon(
              p.repeat == LoopMode.one ? Icons.repeat_one : Icons.repeat,
            ),
          ),
      ],
    );
  }
}

class SeekBar extends StatefulWidget {
  const SeekBar({super.key, this.chapters = false});

  /// Muestra marcas y el capítulo actual (reproductor completo).
  final bool chapters;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerController>();
    final total = p.duration.inMilliseconds.toDouble();
    final pos = (_drag ?? p.position.inMilliseconds.toDouble()).clamp(
      0.0,
      total > 0 ? total : 1.0,
    );
    final style = Theme.of(context).textTheme.bodySmall;
    final look = SkinLook.of(context);
    final chaps = widget.chapters ? p.chapters : const <Chapter>[];
    final bar = Row(
      children: [
        SizedBox(
          width: 48,
          child: Text(
            fmtDuration(Duration(milliseconds: pos.toInt())),
            style: style,
            textAlign: TextAlign.right,
          ),
        ),
        Expanded(
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (chaps.length > 1 && total > 0)
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ChapterTicks([
                      for (final c in chaps.skip(1))
                        c.start.inMilliseconds / total,
                    ], Theme.of(context).colorScheme.onSurface),
                  ),
                ),
              if (look != null && look.fx.seek != SeekStyle.linea)
                Positioned.fill(
                  child: SkinSeekTrack(
                    look: look,
                    value: total > 0 ? pos / total : 0,
                    seconds: pos / 1000,
                    seed: p.current?.id.hashCode ?? 0,
                  ),
                ),
              SliderTheme(
                data: look == null || look.fx.seek == SeekStyle.linea
                    ? SliderTheme.of(context)
                    : const SliderThemeData(
                        // El estilo dibuja el riel; el Slider queda para
                        // tocar, el control remoto y el lector de pantalla.
                        activeTrackColor: Colors.transparent,
                        inactiveTrackColor: Colors.transparent,
                        disabledActiveTrackColor: Colors.transparent,
                        disabledInactiveTrackColor: Colors.transparent,
                        thumbColor: Colors.transparent,
                        disabledThumbColor: Colors.transparent,
                        thumbShape: RoundSliderThumbShape(elevation: 0),
                      ),
                child: Slider(
                  value: pos,
                  max: total > 0 ? total : 1,
                  onChanged: total > 0
                      ? (v) => setState(() => _drag = v)
                      : null,
                  onChangeEnd: (v) {
                    p.seek(Duration(milliseconds: v.toInt()));
                    setState(() => _drag = null);
                  },
                ),
              ),
            ],
          ),
        ),
        SizedBox(width: 48, child: Text(fmtDuration(p.duration), style: style)),
      ],
    );
    if (chaps.isEmpty) return bar;
    final i = chapterAt(chaps, Duration(milliseconds: pos.toInt()));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        bar,
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Capítulo anterior',
              visualDensity: VisualDensity.compact,
              onPressed: () => p.seekChapter(-1),
              icon: const Icon(Icons.skip_previous_outlined, size: 20),
            ),
            Flexible(
              child: TextButton.icon(
                onPressed: () => showChaptersSheet(context),
                icon: const Icon(Icons.list, size: 18),
                label: Text(
                  i < 0
                      ? 'Capítulos'
                      : '${i + 1}/${chaps.length} · ${chaps[i].title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Capítulo siguiente',
              visualDensity: VisualDensity.compact,
              onPressed: i >= chaps.length - 1 ? null : () => p.seekChapter(1),
              icon: const Icon(Icons.skip_next_outlined, size: 20),
            ),
          ],
        ),
      ],
    );
  }
}

/// Rayitas sobre la barra donde empieza cada capítulo.
class _ChapterTicks extends CustomPainter {
  _ChapterTicks(this.at, this.color);
  final List<double> at;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // El Slider deja 24 px de margen a cada lado del riel.
    const pad = 24.0;
    final w = size.width - pad * 2;
    final paint = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..strokeWidth = 2;
    final cy = size.height / 2;
    for (final f in at) {
      final x = pad + w * f.clamp(0.0, 1.0);
      canvas.drawLine(Offset(x, cy - 7), Offset(x, cy + 7), paint);
    }
  }

  @override
  bool shouldRepaint(_ChapterTicks old) => old.at != at || old.color != color;
}

/// Lista de capítulos: tocar uno salta a ese momento.
Future<void> showChaptersSheet(BuildContext context) => showModalBottomSheet(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (ctx) {
    final p = ctx.watch<PlayerController>();
    final l = p.chapters;
    final cur = chapterAt(l, p.position);
    final accent = Theme.of(ctx).colorScheme.primary;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(ctx).height * 0.7,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Capítulos',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: l.length,
              itemBuilder: (_, k) => ListTile(
                autofocus: k == cur,
                selected: k == cur,
                leading: Text(
                  fmtDuration(l[k].start),
                  style: TextStyle(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: k == cur ? accent : null,
                  ),
                ),
                title: Text(l[k].title),
                trailing: k == cur
                    ? Icon(Icons.graphic_eq, color: accent)
                    : null,
                onTap: () {
                  p.seek(l[k].start);
                  Navigator.pop(ctx);
                },
              ),
            ),
          ),
        ],
      ),
    );
  },
);

class FavoriteButton extends StatefulWidget {
  const FavoriteButton(this.track, {super.key});
  final Track track;

  @override
  State<FavoriteButton> createState() => _FavoriteButtonState();
}

/// Corazón con rebote al marcar favorito.
class _FavoriteButtonState extends State<FavoriteButton>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final _scale = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.4), weight: 35),
    TweenSequenceItem(tween: Tween(begin: 1.4, end: 0.9), weight: 30),
    TweenSequenceItem(tween: Tween(begin: 0.9, end: 1.0), weight: 35),
  ]).animate(CurvedAnimation(parent: _c, curve: Curves.easeOut));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final fav = lib.isFavorite(widget.track);
    final look = SkinLook.of(context);
    return IconButton(
      tooltip: fav ? 'Quitar de favoritos' : 'Añadir a favoritos',
      onPressed: () {
        lib.toggleFavorite(widget.track);
        if (!fav) {
          _c.forward(from: 0);
          return;
        }
        final t = widget.track;
        Undo.push('Quitada de favoritos', () {
          if (!lib.isFavorite(t)) lib.toggleFavorite(t);
        }, messenger: ScaffoldMessenger.maybeOf(context));
      },
      // Corazón con partículas al marcar (plan 2 · 03.30).
      icon: CustomPaint(
        painter: _Burst(_c, Theme.of(context).colorScheme.primary),
        child: ScaleTransition(
          scale: _scale,
          child: look != null
              ? SkinHeart(look: look, filled: fav)
              : Icon(
                  fav ? Icons.favorite : Icons.favorite_border,
                  color: fav ? Theme.of(context).colorScheme.primary : null,
                ),
        ),
      ),
    );
  }
}

/// 8 puntos que salen del centro y se desvanecen mientras corre [anim].
class _Burst extends CustomPainter {
  _Burst(this.anim, this.color) : super(repaint: anim);
  final Animation<double> anim;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = anim.value;
    if (t == 0 || t == 1) return;
    final c = size.center(Offset.zero);
    final paint = Paint()..color = color.withValues(alpha: 1 - t);
    for (var i = 0; i < 8; i++) {
      final ang = i * math.pi / 4;
      final r = size.width * (0.3 + 0.6 * t);
      canvas.drawCircle(
        c + Offset(math.cos(ang), math.sin(ang)) * r,
        2.5 * (1 - t) + 0.5,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Burst old) => false;
}

class VolumeControl extends StatelessWidget {
  const VolumeControl({super.key, this.sliderWidth = 120});
  final double sliderWidth;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerController>();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(p.volume == 0 ? Icons.volume_off : Icons.volume_up, size: 20),
        SizedBox(
          width: sliderWidth,
          child: Slider(value: p.volume, max: 100, onChanged: p.setVolume),
        ),
      ],
    );
  }
}

/// Calificar rápido (plan 2 · 01.53): 👍/👎 que ajustan radios y sugerencias.
/// «No me gusta» además pasa a la siguiente.
class RatingButtons extends StatelessWidget {
  const RatingButtons(this.track, {super.key});

  final Track track;

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final r = lib.ratingOf(track.id);
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: r > 0 ? 'Quitar «me gusta»' : 'Me gusta',
          isSelected: r > 0,
          color: r > 0 ? scheme.primary : null,
          onPressed: () => lib.rate(track, r > 0 ? 0 : 1),
          icon: Icon(r > 0 ? Icons.thumb_up : Icons.thumb_up_outlined),
        ),
        IconButton(
          tooltip: r < 0 ? 'Quitar «no me gusta»' : 'No me gusta',
          isSelected: r < 0,
          onPressed: () {
            if (r < 0) {
              lib.rate(track, 0);
              return;
            }
            lib.rate(track, -1);
            final p = context.read<PlayerController>();
            if (p.current?.id == track.id && p.hasNext) p.next();
            Undo.push('Menos canciones como «${track.title}»', () {
              lib.rate(track, 0);
            });
          },
          icon: Icon(r < 0 ? Icons.thumb_down : Icons.thumb_down_outlined),
        ),
      ],
    );
  }
}
