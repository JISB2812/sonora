import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../core/library.dart';
import '../core/models.dart';
import '../core/music_source.dart';
import '../core/player_controller.dart';
import '../core/playlist_tools.dart' show artistMatches;
import 'album_page.dart';
import 'widgets.dart';
import 'kit/components.dart';

void openArtist(BuildContext context, String artist, {String? browseId}) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ArtistPage(artist: artist, browseId: browseId),
    ),
  );
}

/// Precarga de la página de un artista (plan 2 · 04.36): al enfocarlo con
/// el control o pasar el mouse encima un momento, se pide en segundo plano
/// para que al abrirlo ya esté. Solo con foco o mouse, nunca al desplazar.
class ArtistPrefetch {
  ArtistPrefetch._();

  static const wait = Duration(milliseconds: 450);
  static const maxPerSession = 40;
  static final _done = <String>{};
  static Timer? _timer;

  @visibleForTesting
  static int get count => _done.length;

  @visibleForTesting
  static void reset() {
    _timer?.cancel();
    _done.clear();
  }

  /// Para usar en `onFocusChange` / `onHover` de la tarjeta.
  static void onFocus(
    BuildContext context,
    bool focused,
    String name, {
    String? browseId,
  }) {
    _timer?.cancel();
    if (!focused) return;
    final key = browseId ?? name.toLowerCase();
    if (_done.contains(key) || _done.length >= maxPerSession) return;
    final src = context.read<MusicSource>();
    _timer = Timer(wait, () {
      _done.add(key);
      unawaited(
        loadArtistData(
          src,
          name,
          browseId: browseId,
        ).then((_) {}, onError: (_) => _done.remove(key)),
      );
    });
  }
}

/// Busca la página de YouTube Music del artista (por id o por nombre).
Future<ArtistData?> loadArtistData(
  MusicSource src,
  String name, {
  String? browseId,
}) async {
  if (!src.artistsSupported) return null;
  var id = browseId;
  if (id == null) {
    final found = await src.searchArtists(name);
    id =
        found.where((a) => artistMatches(name, a.name)).firstOrNull?.id ??
        found.firstOrNull?.id;
  }
  if (id == null) return null;
  return src.artist(id);
}

/// Página de artista: foto, reproducir, populares, álbumes, sencillos,
/// artistas parecidos, lo tuyo y "Seguir".
class ArtistPage extends StatefulWidget {
  const ArtistPage({super.key, required this.artist, this.browseId});
  final String artist;
  final String? browseId;

  @override
  State<ArtistPage> createState() => _ArtistPageState();
}

class _ArtistPageState extends State<ArtistPage> {
  late Future<ArtistData?> _data = _loadData();
  late Future<List<Track>> _top = _load();
  bool _allSongs = false;

  String get _name => widget.artist;

  /// ¿La canción es de este artista? (los resultados traen colaboraciones).
  bool _isBy(Track t) => t.artist.toLowerCase().contains(_name.toLowerCase());

  Future<ArtistData?> _loadData() => loadArtistData(
    context.read<MusicSource>(),
    _name,
    browseId: widget.browseId,
  ).catchError((_) => null);

  Future<List<Track>> _load() async {
    final src = context.read<MusicSource>();
    final d = await _data;
    if (d != null && d.songs.isNotEmpty) return d.songs;
    final all = await src.shelf(_name);
    final mine = all.where(_isBy).toList();
    return mine.length >= 5 ? mine : all;
  }

  Future<void> _showAll(ArtistData d) async {
    final id = d.songsBrowseId;
    if (id == null) return setState(() => _allSongs = true);
    final src = context.read<MusicSource>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final all = await src.playlistSongs(id, d.info.name);
      if (!mounted) return;
      setState(() {
        _top = Future.value(all.isEmpty ? d.songs : all);
        _allSongs = true;
      });
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudieron cargar todas.')),
      );
    }
  }

  Future<void> _radio(List<Track> top) async {
    final p = context.read<PlayerController>();
    final src = context.read<MusicSource>();
    if (top.isEmpty) return;
    final rel = await src.relatedCached(top.first);
    await p.playList([top.first, ...rel.where((t) => t.id != top.first.id)]);
  }

  Future<void> _refresh() async {
    setState(() {
      _data = _loadData();
      _top = _load();
      _allSongs = false;
    });
    await _top.catchError((_) => <Track>[]);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ArtistData?>(
      future: _data,
      builder: (context, dsnap) => FutureBuilder<List<Track>>(
        future: _top,
        builder: (context, snap) => _page(context, dsnap.data, snap),
      ),
    );
  }

  Widget _page(
    BuildContext context,
    ArtistData? d,
    AsyncSnapshot<List<Track>> snap,
  ) {
    final lib = context.watch<Library>();
    final scheme = Theme.of(context).colorScheme;
    final yours = [
      ...lib.favorites.where(_isBy),
      ...lib.history.where((t) => _isBy(t) && !lib.favorites.contains(t)),
    ].take(10).toList();
    final plays = lib.artistPlays[_name] ?? 0;
    final following = lib.isFollowing(_name);
    final top = snap.data ?? const <Track>[];
    final shown = _allSongs ? top : top.take(5).toList();
    final photo =
        d?.info.thumb ??
        (top.isNotEmpty
            ? top.first.thumbHigh
            : (yours.isNotEmpty ? yours.first.thumbHigh : null));
    final player = context.read<PlayerController>();
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: (width * 0.75).clamp(220.0, 380.0),
              flexibleSpace: FlexibleSpaceBar(
                title: Text(
                  _name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                background: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (photo != null)
                      Image(
                        image: CachedNetImage.of(photo),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox(),
                      )
                    else
                      ColoredBox(
                        color: placeholderColor(
                          _name,
                          Theme.of(context).brightness,
                        ),
                      ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            scheme.surface.withValues(alpha: 0.95),
                          ],
                          stops: const [0.45, 1],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverList.list(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Text(
                    [
                      if (d != null && d.info.subtitle.isNotEmpty)
                        d.info.subtitle,
                      if (plays > 0)
                        plays == 1
                            ? 'Lo escuchaste 1 vez'
                            : 'Lo escuchaste $plays veces',
                    ].join(' · '),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                  child: Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => lib.toggleFollow(_name),
                        icon: Icon(following ? Icons.check : Icons.person_add),
                        label: Text(following ? 'Siguiendo' : 'Seguir'),
                      ),
                      IconButton(
                        tooltip: 'Radio del artista',
                        onPressed: top.isEmpty ? null : () => _radio(top),
                        icon: const Icon(Icons.radio),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Aleatorio',
                        onPressed: top.isEmpty
                            ? null
                            : () => player.playList(List.of(top)..shuffle()),
                        icon: const Icon(Icons.shuffle),
                      ),
                      const SizedBox(width: 4),
                      FloatingActionButton(
                        heroTag: null,
                        tooltip: 'Reproducir',
                        shape: const CircleBorder(),
                        onPressed: top.isEmpty
                            ? null
                            : () => player.playList(top),
                        child: const Icon(Icons.play_arrow, size: 32),
                      ),
                    ],
                  ),
                ),
                _title(context, 'Populares'),
                if (snap.connectionState != ConnectionState.done)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: SonoraLoader()),
                  )
                else if (snap.hasError || top.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        const Text('No pudimos cargar sus canciones.'),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _refresh,
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  )
                else ...[
                  for (final (i, t) in shown.indexed)
                    Stagger(
                      key: ValueKey('a-${t.id}'),
                      index: i,
                      child: TrackTile(
                        track: t,
                        onTap: () => player.playList(top, start: i),
                      ),
                    ),
                  if (!_allSongs &&
                      (top.length > 5 || d?.songsBrowseId != null))
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => d == null
                            ? setState(() => _allSongs = true)
                            : _showAll(d),
                        child: const Text('Ver todas sus canciones'),
                      ),
                    ),
                ],
                if (d != null) ...[
                  AlbumRow(title: 'Álbumes', albums: d.albums),
                  AlbumRow(title: 'Sencillos y EP', albums: d.singles),
                ] else if (context.read<MusicSource>().albumsSupported)
                  AlbumShelf(query: _name),
                if (d != null && d.related.isNotEmpty) ...[
                  _title(context, 'Fans también escuchan'),
                  ArtistRow(artists: d.related),
                ],
                if (yours.isNotEmpty) ...[
                  _title(context, 'Lo tuyo de $_name'),
                  for (final (i, t) in yours.indexed)
                    TrackTile(
                      track: t,
                      onTap: () => player.playList(yours, start: i),
                    ),
                ],
                if (d?.description != null) ...[
                  _title(context, 'Acerca de'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      d!.description!,
                      maxLines: 8,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
  );
}

/// Fila horizontal de artistas (círculos) que abre su página.
class ArtistRow extends StatelessWidget {
  const ArtistRow({super.key, required this.artists});
  final List<ArtistInfo> artists;

  @override
  Widget build(BuildContext context) {
    final followed = context.select<Library, Set<String>>(
      (l) => l.followed.toSet(),
    );
    return SizedBox(
      height: 150,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: artists.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final a = artists[i];
          return InkWell(
            borderRadius: BorderRadius.circular(60),
            onFocusChange: (f) =>
                ArtistPrefetch.onFocus(context, f, a.name, browseId: a.id),
            onHover: (f) =>
                ArtistPrefetch.onFocus(context, f, a.name, browseId: a.id),
            onTap: () => openArtist(context, a.name, browseId: a.id),
            child: SizedBox(
              width: 110,
              child: Column(
                children: [
                  ArtistRing(
                    on: followed.contains(a.name),
                    child: CircleAvatar(
                      radius: 46,
                      backgroundColor: placeholderColor(
                        a.name,
                        Theme.of(context).brightness,
                      ),
                      foregroundImage: a.thumb == null
                          ? null
                          : CachedNetImage.of(a.thumb!),
                      child: Text(
                        a.name.isEmpty ? '?' : a.name.characters.first,
                        style: const TextStyle(fontSize: 28),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    a.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Anillo degradado alrededor de un artista que seguís (plan 2 · 02.34).
class ArtistRing extends StatelessWidget {
  const ArtistRing({super.key, required this.on, required this.child});
  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: on
            ? SweepGradient(
                colors: [
                  scheme.primary,
                  scheme.tertiary,
                  scheme.secondary,
                  scheme.primary,
                ],
              )
            : null,
      ),
      child: Container(
        padding: const EdgeInsets.all(1),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? scheme.surface : Colors.transparent,
        ),
        child: child,
      ),
    );
  }
}

class ArtistCard extends StatelessWidget {
  const ArtistCard({super.key, required this.artist});
  final ArtistInfo artist;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lib = context.watch<Library>();
    final following = lib.isFollowing(artist.name);
    Future<void> play({bool shuffle = false}) async {
      final p = context.read<PlayerController>();
      final d = await context.read<MusicSource>().artist(artist.id);
      if (d.songs.isEmpty) return;
      await p.playList(shuffle ? (List.of(d.songs)..shuffle()) : d.songs);
    }

    return Card(
      margin: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      color: scheme.surfaceContainerHigh,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onFocusChange: (f) => ArtistPrefetch.onFocus(
          context,
          f,
          artist.name,
          browseId: artist.id,
        ),
        onHover: (f) => ArtistPrefetch.onFocus(
          context,
          f,
          artist.name,
          browseId: artist.id,
        ),
        onTap: () => openArtist(context, artist.name, browseId: artist.id),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: placeholderColor(
                  artist.name,
                  Theme.of(context).brightness,
                ),
                foregroundImage: artist.thumb == null
                    ? null
                    : CachedNetImage.of(artist.thumb!),
                child: Text(
                  artist.name.isEmpty ? '?' : artist.name.characters.first,
                  style: const TextStyle(fontSize: 28),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      artist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      artist.subtitle.isEmpty ? 'Artista' : artist.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        FilledButton.icon(
                          onPressed: play,
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Reproducir'),
                        ),
                        IconButton(
                          tooltip: 'Aleatorio',
                          onPressed: () => play(shuffle: true),
                          icon: const Icon(Icons.shuffle),
                        ),
                        IconButton(
                          tooltip: following ? 'Siguiendo' : 'Seguir',
                          isSelected: following,
                          onPressed: () => lib.toggleFollow(artist.name),
                          icon: Icon(
                            following ? Icons.check : Icons.person_add_alt,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
