import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/library.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import 'widgets.dart';

class TrackListPage extends StatelessWidget {
  const TrackListPage({
    super.key,
    required this.title,
    required this.tracks,
    required this.empty,
    this.actions = const [],
  });
  final String title;
  final List<Track> tracks;
  final String empty;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              if (tracks.isNotEmpty) ...[
                FilledButton.icon(
                  onPressed: () => player.playList(tracks),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Reproducir'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    if (!player.shuffle) player.toggleShuffle();
                    player.playList(tracks, start: 0);
                  },
                  icon: const Icon(Icons.shuffle),
                  label: const Text('Aleatorio'),
                ),
              ],
              ...actions,
            ],
          ),
        ),
        Expanded(
          child: tracks.isEmpty
              ? EmptyState(Icons.music_off, empty)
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

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context) => TrackListPage(
    title: 'Favoritos',
    tracks: List.of(context.watch<Library>().favorites),
    empty: 'Aún no tienes favoritos',
  );
}

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    return TrackListPage(
      title: 'Historial',
      tracks: List.of(lib.history),
      empty: 'Sin reproducciones todavía',
      actions: [
        IconButton(
          tooltip: 'Borrar historial',
          onPressed: lib.history.isEmpty ? null : lib.clearHistory,
          icon: const Icon(Icons.delete_outline),
        ),
      ],
    );
  }
}
