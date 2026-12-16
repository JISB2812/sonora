import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/library.dart';
import '../core/models.dart';
import '../core/player_controller.dart';

class TransportControls extends StatelessWidget {
  const TransportControls({
    super.key,
    this.big = false,
    this.autofocusPlay = false,
  });
  final bool big;
  final bool autofocusPlay;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerController>();
    final s = big ? 40.0 : 26.0;
    final busy = p.loading || p.buffering;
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
        SizedBox(
          width: s * 1.8,
          height: s * 1.8,
          child: busy && p.current != null
              ? Padding(
                  padding: EdgeInsets.all(s * 0.4),
                  child: const CircularProgressIndicator(strokeWidth: 3),
                )
              : IconButton.filled(
                  autofocus: autofocusPlay,
                  tooltip: p.playing ? 'Pausa' : 'Reproducir',
                  iconSize: s,
                  onPressed: p.current == null ? null : p.togglePlay,
                  icon: Icon(
                    p.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                ),
        ),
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
  const SeekBar({super.key});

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
    return Row(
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
          child: Slider(
            value: pos,
            max: total > 0 ? total : 1,
            onChanged: total > 0 ? (v) => setState(() => _drag = v) : null,
            onChangeEnd: (v) {
              p.seek(Duration(milliseconds: v.toInt()));
              setState(() => _drag = null);
            },
          ),
        ),
        SizedBox(width: 48, child: Text(fmtDuration(p.duration), style: style)),
      ],
    );
  }
}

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
    return IconButton(
      tooltip: fav ? 'Quitar de favoritos' : 'Añadir a favoritos',
      onPressed: () {
        lib.toggleFavorite(widget.track);
        if (!fav) {
          _c.forward(from: 0);
          return;
        }
        final m = ScaffoldMessenger.maybeOf(context);
        m?.hideCurrentSnackBar();
        m?.showSnackBar(
          SnackBar(
            content: const Text('Quitada de favoritos'),
            action: SnackBarAction(
              label: 'Deshacer',
              onPressed: () {
                if (!lib.isFavorite(widget.track)) {
                  lib.toggleFavorite(widget.track);
                }
              },
            ),
          ),
        );
      },
      icon: ScaleTransition(
        scale: _scale,
        child: Icon(
          fav ? Icons.favorite : Icons.favorite_border,
          color: fav ? Theme.of(context).colorScheme.primary : null,
        ),
      ),
    );
  }
}

class VolumeControl extends StatelessWidget {
  const VolumeControl({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerController>();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(p.volume == 0 ? Icons.volume_off : Icons.volume_up, size: 20),
        SizedBox(
          width: 120,
          child: Slider(value: p.volume, max: 100, onChanged: p.setVolume),
        ),
      ],
    );
  }
}
