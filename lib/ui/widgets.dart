import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'playlists_page.dart' show addToPlaylistSheet;

import '../core/downloads.dart';
import '../core/library.dart';
import '../core/models.dart';
import '../core/player_controller.dart';

class Artwork extends StatelessWidget {
  const Artwork(this.track, {super.key, this.size = 48, this.high = false});
  final Track track;
  final double size;
  final bool high;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      color: Colors.grey.withValues(alpha: 0.15),
      child: Icon(Icons.music_note, size: size * 0.5, color: Colors.grey),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size > 100 ? 16 : 6),
      child: SizedBox(
        width: size,
        height: size,
        child: Image.network(
          high ? track.thumbHigh : track.thumb,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => high
              ? Image.network(
                  track.thumb,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => fallback,
                )
              : fallback,
        ),
      ),
    );
  }
}

/// Fila de canción. [onTap] reproduce; el menú añade a la cola o favoritos.
class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.onTap,
    this.autofocus = false,
  });
  final Track track;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final lib = context.watch<Library>();
    final dl = context.watch<Downloads>();
    final isCurrent = player.current == track;
    return ListTile(
      autofocus: autofocus,
      selected: isCurrent,
      leading: Artwork(track),
      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        track.artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Anillo de progreso que se convierte en check al terminar.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: dl.isDownloading(track)
                ? Padding(
                    key: const ValueKey('dl'),
                    padding: const EdgeInsets.only(right: 8),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        value: dl.progress[track.id],
                      ),
                    ),
                  )
                : dl.isDownloaded(track)
                ? const Padding(
                    key: ValueKey('ok'),
                    padding: EdgeInsets.only(right: 8),
                    child: Icon(
                      Icons.download_done,
                      size: 18,
                      semanticLabel: 'Descargada',
                    ),
                  )
                : const SizedBox(key: ValueKey('none')),
          ),
          if (track.durationSec > 0)
            Text(
              fmtDuration(track.duration),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          PopupMenuButton<String>(
            tooltip: 'Opciones',
            onSelected: (v) {
              final p = context.read<PlayerController>();
              switch (v) {
                case 'next':
                  p.playNext(track);
                case 'queue':
                  p.addToQueue(track);
                case 'fav':
                  lib.toggleFavorite(track);
                case 'list':
                  addToPlaylistSheet(context, track);
                case 'dl':
                  dl.download(track);
                case 'undl':
                  dl.remove(track);
                case 'link':
                  copyTrackLink(context, track);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'next',
                child: Text('Reproducir a continuación'),
              ),
              const PopupMenuItem(
                value: 'queue',
                child: Text('Añadir a la cola'),
              ),
              const PopupMenuItem(
                value: 'list',
                child: Text('Añadir a una lista'),
              ),
              const PopupMenuItem(value: 'link', child: Text('Copiar enlace')),
              PopupMenuItem(
                value: 'fav',
                child: Text(
                  lib.isFavorite(track)
                      ? 'Quitar de favoritos'
                      : 'Añadir a favoritos',
                ),
              ),
              if (dl.supported && !dl.isDownloading(track))
                PopupMenuItem(
                  value: dl.isDownloaded(track) ? 'undl' : 'dl',
                  child: Text(
                    dl.isDownloaded(track)
                        ? 'Borrar descarga'
                        : 'Descargar para escuchar sin conexión',
                  ),
                ),
            ],
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 56, color: Colors.grey.withValues(alpha: 0.5)),
        const SizedBox(height: 12),
        Text(
          text,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

/// Copia el enlace de YouTube Music de la canción.
void copyTrackLink(BuildContext context, Track t) {
  final url = t.isSong
      ? 'https://music.youtube.com/watch?v=${t.id}'
      : (t.url ?? '');
  if (url.isEmpty) return;
  Clipboard.setData(ClipboardData(text: url));
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('Enlace copiado')));
}

/// Envoltura que encoge un poco al presionar y crece al recibir foco (TV),
/// respetando "Quitar animaciones" del sistema.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child});
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final scale = still ? 1.0 : (_down ? 0.96 : (_focus ? 1.04 : 1.0));
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (f) => setState(() => _focus = f),
      child: Listener(
        onPointerDown: (_) => setState(() => _down = true),
        onPointerUp: (_) => setState(() => _down = false),
        onPointerCancel: (_) => setState(() => _down = false),
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Indicador animado de "sonando" (tres barras). Quieto si está en pausa
/// o si el sistema pide quitar animaciones.
class PlayingBars extends StatefulWidget {
  const PlayingBars({super.key, this.size = 16, this.color});
  final double size;
  final Color? color;

  @override
  State<PlayingBars> createState() => _PlayingBarsState();
}

class _PlayingBarsState extends State<PlayingBars>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playing = context.select<PlayerController, bool>((p) => p.playing);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (playing && !still) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    final s = widget.size;
    return Semantics(
      label: 'Sonando',
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => SizedBox(
          width: s,
          height: s,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final ph in const [0.0, 0.33, 0.66])
                Container(
                  width: s / 4.5,
                  height:
                      s *
                      (0.3 +
                          0.7 *
                              (0.5 +
                                      0.5 *
                                          math.sin(
                                            2 * math.pi * (_c.value + ph),
                                          ))
                                  .abs()),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
