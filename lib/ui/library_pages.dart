import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/library.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import 'track_list_editor.dart';
import 'kit/undo.dart';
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
          padding: const EdgeInsets.fromLTRB(16, 20, 12, 8),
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
                  onPressed: () => player.playList(tracks, from: title),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Reproducir'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    if (!player.shuffle) player.toggleShuffle();
                    player.playList(tracks, start: 0, from: title);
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
                    onTap: () => player.playList(tracks, start: i, from: title),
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
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final again = lib.repeatedFavorites;
    if (again.isEmpty) return const TrackListEditor();
    final n = again.length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.join_full),
              title: Text(
                n == 1
                    ? 'Hay 1 canción repetida'
                    : 'Hay $n canciones repetidas',
              ),
              subtitle: const Text('Es la misma guardada dos veces'),
              trailing: FilledButton.tonal(
                onPressed: () {
                  final gone = lib.removeFavorites({
                    for (final t in again) t.id,
                  });
                  Undo.push(
                    n == 1 ? 'Uniste 1 repetida' : 'Uniste $n repetidas',
                    () => lib.restoreFavorites(gone),
                    messenger: ScaffoldMessenger.maybeOf(context),
                  );
                },
                child: const Text('Unir'),
              ),
            ),
          ),
        ),
        const Expanded(child: TrackListEditor()),
      ],
    );
  }
}

/// Historial: lista simple o por día (plan 2 · 01.31).
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late bool _byDay = context.read<Library>().viewPref('history') == 'day';

  void _toggle() {
    setState(() => _byDay = !_byDay);
    context.read<Library>().setViewPref('history', _byDay ? 'day' : null);
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final actions = [
      IconButton(
        tooltip: _byDay ? 'Ver como lista' : 'Ver por día',
        onPressed: _toggle,
        icon: Icon(_byDay ? Icons.view_list : Icons.calendar_month),
      ),
      IconButton(
        tooltip: 'Borrar historial',
        onPressed: lib.history.isEmpty ? null : lib.clearHistory,
        icon: const Icon(Icons.delete_outline),
      ),
    ];
    if (!_byDay) {
      return TrackListPage(
        title: 'Historial',
        tracks: List.of(lib.history),
        empty: 'Sin reproducciones todavía',
        actions: actions,
      );
    }
    final days = lib.historyByDay();
    final player = context.read<PlayerController>();
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text('Historial', style: theme.textTheme.headlineSmall),
              ),
              ...actions,
            ],
          ),
        ),
        Expanded(
          child: days.isEmpty
              ? const EmptyState(Icons.history, 'Sin reproducciones todavía')
              : CustomScrollView(
                  slivers: [
                    for (final (day, plays) in days) ...[
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _DayHeader(dayLabel(day), plays.length),
                      ),
                      SliverList.builder(
                        itemCount: plays.length,
                        itemBuilder: (_, i) {
                          final (at, t) = plays[i];
                          return TrackTile(
                            track: t,
                            subtitleExtra:
                                '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
                            onTap: () => player.playList(
                              [for (final e in plays) e.$2],
                              start: i,
                              from: dayLabel(day),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

/// «Hoy», «Ayer», «Lunes 15 de diciembre».
String dayLabel(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final diff = today.difference(DateTime(d.year, d.month, d.day)).inDays;
  if (diff == 0) return 'Hoy';
  if (diff == 1) return 'Ayer';
  const days = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];
  const months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  final base = '${days[d.weekday - 1]} ${d.day} de ${months[d.month - 1]}';
  return d.year == n.year ? base : '$base de ${d.year}';
}

class _DayHeader extends SliverPersistentHeaderDelegate {
  _DayHeader(this.label, this.count);
  final String label;
  final int count;

  @override
  double get minExtent => 40;
  @override
  double get maxExtent => 40;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) {
    final t = Theme.of(context);
    return Container(
      color: t.colorScheme.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.centerLeft,
      child: Text(
        '$label · $count ${count == 1 ? 'canción' : 'canciones'}',
        style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }

  @override
  bool shouldRebuild(_DayHeader old) =>
      old.label != label || old.count != count;
}
