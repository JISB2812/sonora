import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/chapters.dart';
import '../core/device_form.dart';
import '../core/library.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import 'kit/undo.dart';
import 'kit/components.dart';
import 'kit/tokens.dart';
import 'player_skins.dart';
import 'kit/watch_player.dart';

class TransportControls extends StatelessWidget {
  const TransportControls({
    super.key,
    this.big = false,
    this.autofocusPlay = false,
  });
  final bool big;
  final bool autofocusPlay;

  Widget _play(BuildContext context, PlayerController p, double s) {
    final look = SkinLook.of(context);
    final scheme = Theme.of(context).colorScheme;
    final busy = (p.loading || p.buffering) && p.current != null;
    // En el reproductor grande el cuerpo del botón lo dibuja el estilo.
    final drawn = big && look != null;
    return IconButton.filled(
      autofocus: autofocusPlay,
      tooltip: p.playing ? 'Pausa' : 'Reproducir',
      iconSize: s,
      style: ButtonStyle(
        shape: look == null
            ? null
            : WidgetStatePropertyAll(skinPlayShape(look.fx.play)),
        backgroundColor: drawn
            ? const WidgetStatePropertyAll(Colors.transparent)
            : null,
        foregroundColor: drawn
            ? WidgetStatePropertyAll(scheme.onPrimary)
            : null,
        side: WidgetStateProperty.resolveWith(
          // Solo con control remoto o teclado: en el celular molesta.
          (st) =>
              st.contains(WidgetState.focused) &&
                  FocusManager.instance.highlightMode ==
                      FocusHighlightMode.traditional
              ? BorderSide(color: scheme.onSurface, width: 3)
              : null,
        ),
      ),
      onPressed: p.current == null ? null : p.togglePlay,
      // Cargando: el botón sigue en su lugar (y con el foco de la TV).
      icon: busy
          ? SizedBox.square(
              dimension: s,
              child: Padding(
                padding: EdgeInsets.all(s * 0.12),
                child: CircularProgressIndicator(
                  strokeWidth: big ? 3.5 : 2.5,
                  color: scheme.onPrimary,
                  semanticsLabel: 'Cargando',
                ),
              ),
            )
          : PlayPauseIcon(playing: p.playing),
    );
  }

  /// Aleatorio y repetir: encendidos llevan color y un punto debajo.
  Widget _toggle(
    BuildContext context, {
    required String tooltip,
    required bool on,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    final color = Theme.of(context).colorScheme.primary;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        IconButton(
          tooltip: tooltip,
          isSelected: on,
          onPressed: onPressed,
          icon: Icon(icon, color: on ? color : null),
        ),
        if (on)
          Positioned(
            bottom: 5,
            child: Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = watchPlayer(context);
    final s = big ? 40.0 : 26.0;
    final look = SkinLook.of(context);
    final play = _play(context, p, s);
    return Row(
      mainAxisSize: big ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (big)
          _toggle(
            context,
            tooltip: 'Aleatorio',
            on: p.shuffle,
            onPressed: p.toggleShuffle,
            icon: Icons.shuffle_rounded,
          ),
        IconButton(
          tooltip: 'Anterior',
          iconSize: s,
          onPressed: p.current == null ? null : p.previous,
          icon: const Icon(Icons.skip_previous_rounded),
        ),
        _PressScale(
          enabled: big,
          child: SizedBox.square(
            dimension: big ? 76 : s * 1.8,
            child: big && look != null
                ? SkinPlayFrame(look: look, child: play)
                : play,
          ),
        ),
        IconButton(
          tooltip: 'Siguiente',
          iconSize: s,
          onPressed: p.current == null ? null : p.next,
          icon: const Icon(Icons.skip_next_rounded),
        ),
        if (big)
          _toggle(
            context,
            tooltip: 'Repetir',
            on: p.repeat != LoopMode.off,
            onPressed: p.cycleRepeat,
            icon: p.repeat == LoopMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
          ),
      ],
    );
  }
}

/// Se hunde apenas al presionar.
class _PressScale extends StatefulWidget {
  const _PressScale({required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down && !context.reduceMotion ? 0.93 : 1,
        duration: SonoraTokens.fast,
        curve: Curves.easeOut,
        child: widget.child,
      ),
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
    // Lo ya cargado, en gris (plan 2 · 03.54).
    final loaded = p.buffered.inMilliseconds.toDouble().clamp(
      pos,
      total > pos ? total : pos,
    );
    final theme = Theme.of(context);
    final full = widget.chapters;
    // Cifras del mismo ancho: el tiempo no baila al avanzar.
    final style = theme.textTheme.bodySmall?.copyWith(
      fontSize: !full
          ? null
          : DeviceInfo.form == DeviceForm.tv
          ? 16
          : 13,
      color: full ? theme.colorScheme.onSurfaceVariant : null,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final look = SkinLook.of(context);
    final drawn = look != null && look.fx.seek != SeekStyle.linea;
    final chaps = widget.chapters ? p.chapters : const <Chapter>[];
    final now = Text(
      fmtDuration(Duration(milliseconds: pos.toInt())),
      style: style,
      maxLines: 1,
    );
    final end = Text(fmtDuration(p.duration), style: style, maxLines: 1);
    final track = Stack(
      alignment: Alignment.center,
      children: [
        if (chaps.length > 1 && total > 0)
          Positioned.fill(
            child: CustomPaint(
              painter: _ChapterTicks([
                for (final c in chaps.skip(1)) c.start.inMilliseconds / total,
              ], theme.colorScheme.onSurface),
            ),
          ),
        if (drawn)
          Positioned.fill(
            child: SkinSeekTrack(
              look: look,
              value: total > 0 ? pos / total : 0,
              seconds: pos / 1000,
              seed: p.current?.id.hashCode ?? 0,
              loaded: total > 0 ? loaded / total : 0,
            ),
          ),
        SliderTheme(
          data: !drawn
              ? SliderTheme.of(context).copyWith(
                  trackHeight: full ? 5 : null,
                  activeTrackColor: theme.colorScheme.primary,
                  inactiveTrackColor: theme.colorScheme.onSurface.withValues(
                    alpha: 0.22,
                  ),
                  secondaryActiveTrackColor: theme.colorScheme.onSurface
                      .withValues(alpha: 0.34),
                  thumbColor: theme.colorScheme.primary,
                  // El Slider dibuja con el mismo margen que los estilos.
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 24,
                  ),
                )
              : SliderThemeData(
                  // El estilo dibuja el riel; el Slider queda para tocar,
                  // el control remoto y el lector de pantalla.
                  activeTrackColor: Colors.transparent,
                  inactiveTrackColor: Colors.transparent,
                  disabledActiveTrackColor: Colors.transparent,
                  secondaryActiveTrackColor: Colors.transparent,
                  disabledSecondaryActiveTrackColor: Colors.transparent,
                  disabledInactiveTrackColor: Colors.transparent,
                  thumbColor: Colors.transparent,
                  disabledThumbColor: Colors.transparent,
                  // Presionado o con el foco de la TV: halo del estilo.
                  overlayColor: theme.colorScheme.primary.withValues(
                    alpha: 0.28,
                  ),
                  thumbShape: SliderComponentShape.noThumb,
                ),
          child: Slider(
            value: pos,
            secondaryTrackValue: total > 0 ? loaded : null,
            max: total > 0 ? total : 1,
            semanticFormatterCallback: (v) =>
                fmtDuration(Duration(milliseconds: v.toInt())),
            onChanged: total > 0 ? (v) => setState(() => _drag = v) : null,
            onChangeEnd: (v) {
              p.seek(Duration(milliseconds: v.toInt()));
              setState(() => _drag = null);
            },
          ),
        ),
      ],
    );
    final Widget bar = full
        // Grande: la barra ocupa todo el ancho y los tiempos van debajo.
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              track,
              Transform.translate(
                offset: const Offset(0, -4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [now, end],
                  ),
                ),
              ),
            ],
          )
        : Row(
            children: [
              SizedBox(
                width: 48,
                child: Align(alignment: Alignment.centerRight, child: now),
              ),
              Expanded(child: track),
              SizedBox(width: 48, child: end),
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
  const FavoriteButton(this.track, {super.key, this.size = 24});
  final Track track;
  final double size;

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
              ? SkinHeart(look: look, filled: fav, size: widget.size)
              : Icon(
                  fav ? Icons.favorite : Icons.favorite_border,
                  size: widget.size,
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
    final p = watchPlayer(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          p.volume == 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
          size: 20,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        SizedBox(
          width: sliderWidth,
          child: Slider(
            value: p.volume,
            max: 100,
            semanticFormatterCallback: (v) => 'Volumen ${v.round()} %',
            onChanged: p.setVolume,
          ),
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
