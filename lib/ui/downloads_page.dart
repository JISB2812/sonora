import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/downloads.dart';
import '../core/player_controller.dart';
import 'widgets.dart';

String fmtBytes(int b) {
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  if (b < 1024 * 1024 * 1024) {
    return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  return '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final dl = context.watch<Downloads>();
    final player = context.read<PlayerController>();
    final tracks = List.of(dl.tracks);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Descargas',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Text(
                      '${tracks.length} canciones · ${fmtBytes(dl.totalBytes)} · suenan sin internet',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (dl.autoCount > 0)
                      Text(
                        '${dl.autoCount} guardadas solas por ser las que más escuchás',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              if (tracks.isNotEmpty)
                FilledButton.icon(
                  onPressed: () => player.playList(tracks),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Reproducir'),
                ),
            ],
          ),
        ),
        Expanded(
          child: tracks.isEmpty
              ? EmptyState(
                  Icons.download_for_offline_outlined,
                  'Usá ⋮ → Descargar en cualquier canción',
                  actionLabel: 'Buscar música',
                  onAction: () => EmptyState.goSearch(context),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  itemCount: tracks.length,
                  itemBuilder: (_, i) => TrackTile(
                    track: tracks[i],
                    onTap: () => player.playList(tracks, start: i),
                  ),
                ),
        ),
      ],
    );
  }
}
