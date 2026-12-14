import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
      color: Colors.white10,
      child: Icon(Icons.music_note, size: size * 0.5, color: Colors.white38),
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
              PopupMenuItem(
                value: 'fav',
                child: Text(
                  lib.isFavorite(track)
                      ? 'Quitar de favoritos'
                      : 'Añadir a favoritos',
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
        Icon(icon, size: 56, color: Colors.white24),
        const SizedBox(height: 12),
        Text(text, style: const TextStyle(color: Colors.white54)),
      ],
    ),
  );
}
