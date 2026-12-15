import 'package:flutter/material.dart';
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
          if (dl.isDownloading(track))
            Padding(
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
          else if (dl.isDownloaded(track))
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: Icon(Icons.download_done, size: 18),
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
