import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../core/library.dart';
import '../core/models.dart';
import '../core/music_source.dart';
import '../core/player_controller.dart';
import 'artist_page.dart';
import 'widgets.dart';
import 'kit/components.dart';

/// [cover]: marca de la portada tocada; viaja de la tarjeta a la página
/// (plan 2 · 03.24).
void openAlbum(BuildContext context, Album album, {Object? cover}) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => AlbumPage(album: album, cover: cover),
    ),
  );
}

/// Página de álbum: canciones en orden, reproducir todo, aleatorio y
/// guardar como lista.
class AlbumPage extends StatefulWidget {
  const AlbumPage({super.key, required this.album, this.cover});
  final Album album;
  final Object? cover;

  @override
  State<AlbumPage> createState() => _AlbumPageState();
}

class _AlbumPageState extends State<AlbumPage> {
  late Future<(Album, List<Track>)> _data = _load();

  Future<(Album, List<Track>)> _load() =>
      context.read<MusicSource>().album(widget.album.id);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.album.title)),
      body: FutureBuilder<(Album, List<Track>)>(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('No pudimos abrir este álbum.'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => setState(() => _data = _load()),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            );
          }
          final a = snap.data?.$1 ?? widget.album;
          final tracks = snap.data?.$2 ?? const <Track>[];
          final total = tracks.fold<int>(0, (s, t) => s + t.durationSec);
          final p = context.read<PlayerController>();
          final thumb = a.thumb ?? widget.album.thumb;
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              const SizedBox(height: 16),
              Center(
                child: CoverHero(
                  tag: widget.cover,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox.square(
                      dimension: 200,
                      child: thumb == null
                          ? ColoredBox(
                              color: placeholderColor(
                                a.title,
                                Theme.of(context).brightness,
                              ),
                              child: const Icon(Icons.album, size: 80),
                            )
                          : Image(
                              image: CachedNetImage.of(thumb),
                              fit: BoxFit.cover,
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  a.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: a.artist.isEmpty
                      ? null
                      : () => openArtist(context, a.artist),
                  child: Text(a.artist),
                ),
              ),
              Text(
                [
                  'Álbum',
                  ?a.year,
                  if (tracks.isNotEmpty) '${tracks.length} canciones',
                  if (total > 0) '${(total / 60).round()} min',
                ].join(' · '),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: tracks.isEmpty
                        ? null
                        : () => p.playList(List.of(tracks)),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Reproducir todo'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: tracks.isEmpty
                        ? null
                        : () => p.playList(List.of(tracks)..shuffle()),
                    icon: const Icon(Icons.shuffle),
                    label: const Text('Aleatorio'),
                  ),
                  OutlinedButton.icon(
                    onPressed: tracks.isEmpty
                        ? null
                        : () {
                            context.read<Library>().createPlaylist(
                              a.title,
                              tracks: List.of(tracks),
                              source: 'Álbum',
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Guardado en tus listas: ${a.title}',
                                ),
                              ),
                            );
                          },
                    icon: const Icon(Icons.playlist_add),
                    label: const Text('Guardar como lista'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (snap.connectionState != ConnectionState.done)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: SonoraLoader()),
                ),
              for (var i = 0; i < tracks.length; i++)
                ListTile(
                  leading: SizedBox(
                    width: 28,
                    child: Text(
                      '${i + 1}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  title: Text(
                    tracks[i].title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    tracks[i].artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: tracks[i].durationSec > 0
                      ? Text(fmtDuration(tracks[i].duration))
                      : null,
                  onTap: () => p.playList(List.of(tracks), start: i),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Fila horizontal de álbumes (página de artista).
class AlbumShelf extends StatefulWidget {
  const AlbumShelf({super.key, required this.query});
  final String query;

  @override
  State<AlbumShelf> createState() => _AlbumShelfState();
}

class _AlbumShelfState extends State<AlbumShelf> {
  late final Future<List<Album>> _albums = context
      .read<MusicSource>()
      .albums(widget.query)
      .catchError((_) => <Album>[]);

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Album>>(
    future: _albums,
    builder: (context, snap) =>
        AlbumRow(title: 'Álbumes', albums: snap.data ?? const []),
  );
}

/// Fila horizontal de álbumes con título.
class AlbumRow extends StatelessWidget {
  const AlbumRow({super.key, required this.title, required this.albums});
  final String title;
  final List<Album> albums;

  @override
  Widget build(BuildContext context) {
    final l = albums;
    if (l.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        SizedBox(
          height: 200,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: l.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final a = l[i];
              final tag = ('album', title, i, a.id);
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => openAlbum(context, a, cover: tag),
                child: SizedBox(
                  width: 140,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CoverHero(
                        tag: tag,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox.square(
                            dimension: 140,
                            child: a.thumb == null
                                ? const ColoredBox(
                                    color: Colors.black26,
                                    child: Icon(Icons.album, size: 48),
                                  )
                                : Image(
                                    image: CachedNetImage.of(a.thumb!),
                                    fit: BoxFit.cover,
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        a.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        a.year ?? a.artist,
                        maxLines: 1,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
