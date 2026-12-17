import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../core/library.dart';
import '../core/models.dart';
import '../core/music_source.dart';
import '../core/player_controller.dart';
import 'album_page.dart';
import 'widgets.dart';

void openArtist(BuildContext context, String artist) {
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => ArtistPage(artist: artist)));
}

/// Página de artista: populares, lo tuyo de ese artista, radio y "Seguir".
class ArtistPage extends StatefulWidget {
  const ArtistPage({super.key, required this.artist});
  final String artist;

  @override
  State<ArtistPage> createState() => _ArtistPageState();
}

class _ArtistPageState extends State<ArtistPage> {
  late Future<List<Track>> _top = _load();

  /// ¿La canción es de este artista? (los resultados traen colaboraciones).
  bool _isBy(Track t) =>
      t.artist.toLowerCase().contains(widget.artist.toLowerCase());

  Future<List<Track>> _load() async {
    final all = await context.read<MusicSource>().shelf(widget.artist);
    final mine = all.where(_isBy).toList();
    return mine.length >= 5 ? mine : all;
  }

  Future<void> _radio(List<Track> top) async {
    final p = context.read<PlayerController>();
    final src = context.read<MusicSource>();
    if (top.isEmpty) return;
    final rel = await src.relatedCached(top.first);
    await p.playList([top.first, ...rel.where((t) => t.id != top.first.id)]);
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final yours = [
      ...lib.favorites.where(_isBy),
      ...lib.history.where((t) => _isBy(t) && !lib.favorites.contains(t)),
    ].take(10).toList();
    final plays = lib.artistPlays[widget.artist] ?? 0;
    final following = lib.isFollowing(widget.artist);

    return Scaffold(
      appBar: AppBar(title: Text(widget.artist)),
      body: FutureBuilder<List<Track>>(
        future: _top,
        builder: (context, snap) {
          final top = snap.data ?? const <Track>[];
          final cover = top.isNotEmpty
              ? top.first
              : (yours.isNotEmpty ? yours.first : null);
          return RefreshIndicator(
            onRefresh: () async {
              setState(() => _top = _load());
              await _top.catchError((_) => <Track>[]);
            },
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                const SizedBox(height: 12),
                Center(
                  child: CircleAvatar(
                    radius: 64,
                    backgroundColor: placeholderColor(
                      widget.artist,
                      Theme.of(context).brightness,
                    ),
                    foregroundImage: cover == null
                        ? null
                        : CachedNetImage.of(cover.thumb),
                    child: Text(
                      widget.artist.isEmpty
                          ? '?'
                          : widget.artist.characters.first.toUpperCase(),
                      style: const TextStyle(fontSize: 40),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  widget.artist,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                if (plays > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      plays == 1
                          ? 'Lo escuchaste 1 vez'
                          : 'Lo escuchaste $plays veces',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: top.isEmpty
                          ? null
                          : () =>
                                context.read<PlayerController>().playList(top),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Reproducir'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: top.isEmpty
                          ? null
                          : () => context.read<PlayerController>().playList(
                              List.of(top)..shuffle(),
                            ),
                      icon: const Icon(Icons.shuffle),
                      label: const Text('Aleatorio'),
                    ),
                    OutlinedButton.icon(
                      onPressed: top.isEmpty ? null : () => _radio(top),
                      icon: const Icon(Icons.radio),
                      label: const Text('Radio del artista'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => lib.toggleFollow(widget.artist),
                      icon: Icon(following ? Icons.check : Icons.person_add),
                      label: Text(following ? 'Siguiendo' : 'Seguir'),
                    ),
                  ],
                ),
                if (context.read<MusicSource>().albumsSupported)
                  AlbumShelf(query: widget.artist),
                if (yours.isNotEmpty) ...[
                  _title(context, 'Lo tuyo de ${widget.artist}'),
                  for (final (i, t) in yours.indexed)
                    TrackTile(
                      track: t,
                      onTap: () => context.read<PlayerController>().playList(
                        yours,
                        start: i,
                      ),
                    ),
                ],
                _title(context, 'Canciones populares'),
                if (snap.connectionState != ConnectionState.done)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snap.hasError || top.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        const Text('No pudimos cargar sus canciones.'),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => setState(() => _top = _load()),
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  )
                else
                  for (final (i, t) in top.indexed)
                    Stagger(
                      key: ValueKey('a-${t.id}'),
                      index: i,
                      child: TrackTile(
                        track: t,
                        onTap: () => context.read<PlayerController>().playList(
                          top,
                          start: i,
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );
}
