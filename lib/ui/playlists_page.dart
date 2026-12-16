import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/library.dart';
import '../core/models.dart';
import '../core/music_source.dart';
import '../core/player_controller.dart';
import '../core/spotify_import.dart';
import 'library_pages.dart' show TrackListPage;
import 'profiles_page.dart' show askName;
import 'widgets.dart';

/// Listas: inteligentes (automáticas), propias e importadas de Spotify.
class PlaylistsPage extends StatelessWidget {
  const PlaylistsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final smart = <(IconData, String, String, List<Track>)>[
      (
        Icons.local_fire_department,
        'Lo más escuchado',
        'Tus artistas top',
        lib.mostPlayed,
      ),
      (
        Icons.explore,
        'Descubrimientos recientes',
        'Artistas nuevos para ti',
        lib.recentDiscoveries,
      ),
      (
        Icons.favorite,
        'Favoritas',
        '${lib.favorites.length} canciones',
        lib.favorites,
      ),
    ];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () async {
                final n = await askName(context, 'Nueva lista');
                if (n != null) lib.createPlaylist(n);
              },
              icon: const Icon(Icons.add),
              label: const Text('Nueva lista'),
            ),
            FilledButton.tonalIcon(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const ImportPage())),
              icon: const Icon(Icons.download),
              label: const Text('Importar de Spotify'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Listas inteligentes',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final (icon, name, sub, tracks) in smart)
          ListTile(
            leading: CircleAvatar(child: Icon(icon)),
            title: Text(name),
            subtitle: Text(sub),
            enabled: tracks.isNotEmpty,
            onTap: () => _open(context, name, tracks),
          ),
        const SizedBox(height: 12),
        Text('Tus listas', style: Theme.of(context).textTheme.titleMedium),
        if (lib.playlists.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Crea una lista o importa tus playlists de Spotify con su enlace.',
            ),
          ),
        for (final l in lib.playlists)
          ListTile(
            leading: l.tracks.isEmpty
                ? const CircleAvatar(child: Icon(Icons.queue_music))
                : Artwork(l.tracks.first),
            title: Text(l.name),
            subtitle: Text(
              '${l.tracks.length} canciones${l.source != null ? ' · ${l.source}' : ''}',
            ),
            trailing: IconButton(
              icon: const Icon(Icons.play_arrow),
              onPressed: l.tracks.isEmpty
                  ? null
                  : () => context.read<PlayerController>().playList(l.tracks),
            ),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => PlaylistDetailPage(l))),
          ),
      ],
    );
  }

  void _open(BuildContext context, String name, List<Track> tracks) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(),
            body: TrackListPage(
              title: name,
              tracks: List.of(tracks),
              empty: 'Escucha más música para llenar esta lista',
            ),
          ),
        ),
      );
}

class PlaylistDetailPage extends StatelessWidget {
  const PlaylistDetailPage(this.list, {super.key});
  final Playlist list;

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final player = context.read<PlayerController>();
    return Scaffold(
      appBar: AppBar(
        title: Text(list.name),
        actions: [
          IconButton(
            tooltip: 'Cambiar nombre',
            icon: const Icon(Icons.edit),
            onPressed: () async {
              final n = await askName(context, 'Cambiar nombre', list.name);
              if (n != null) lib.renamePlaylist(list, n);
            },
          ),
          IconButton(
            tooltip: 'Borrar lista',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text('¿Borrar la lista "${list.name}"?'),
                  content: const Text(
                    'Las canciones siguen en tu biblioteca. No se puede deshacer.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Borrar lista'),
                    ),
                  ],
                ),
              );
              if (ok == true && context.mounted) {
                lib.deletePlaylist(list);
                Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: list.tracks.isEmpty
          ? const EmptyState(
              Icons.queue_music,
              'Lista vacía. Añade canciones desde el menú ⋮ de cualquier canción.',
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              header: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    FilledButton.icon(
                      onPressed: () => player.playList(list.tracks),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Reproducir'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () {
                        if (!player.shuffle) player.toggleShuffle();
                        player.playList(list.tracks);
                      },
                      icon: const Icon(Icons.shuffle),
                      label: const Text('Aleatorio'),
                    ),
                  ],
                ),
              ),
              itemCount: list.tracks.length,
              onReorder: (a, b) => lib.reorderPlaylist(list, a, b),
              itemBuilder: (_, i) {
                final t = list.tracks[i];
                return Dismissible(
                  key: ValueKey('${list.id}-${t.id}'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    color: Colors.red.withValues(alpha: 0.6),
                    child: const Icon(Icons.delete),
                  ),
                  onDismissed: (_) {
                    lib.removeFromPlaylist(list, t);
                    final m = ScaffoldMessenger.of(context);
                    m.hideCurrentSnackBar();
                    m.showSnackBar(
                      SnackBar(
                        content: Text('Quitaste "${t.title}" de la lista'),
                        action: SnackBarAction(
                          label: 'Deshacer',
                          onPressed: () => lib.insertIntoPlaylist(list, i, t),
                        ),
                      ),
                    );
                  },
                  child: TrackTile(
                    track: t,
                    onTap: () => player.playList(list.tracks, start: i),
                  ),
                );
              },
            ),
    );
  }
}

/// Elige una lista (o crea una) para añadir [track].
Future<void> addToPlaylistSheet(BuildContext context, Track track) async {
  final lib = context.read<Library>();
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => ListView(
      shrinkWrap: true,
      children: [
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text('Nueva lista'),
          onTap: () async {
            Navigator.pop(ctx);
            final n = await askName(context, 'Nueva lista');
            if (n != null) lib.createPlaylist(n, tracks: [track]);
          },
        ),
        for (final l in lib.playlists)
          ListTile(
            leading: const Icon(Icons.queue_music),
            title: Text(l.name),
            subtitle: Text('${l.tracks.length} canciones'),
            onTap: () {
              lib.addToPlaylist(l, track);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('Añadida a "${l.name}"')));
            },
          ),
      ],
    ),
  );
}

/// Importar playlists: enlace público de Spotify o texto/CSV pegado.
class ImportPage extends StatefulWidget {
  const ImportPage({super.key});

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _status;
  double? _progress;

  Future<void> _import() async {
    final input = _ctrl.text.trim();
    if (input.isEmpty || _busy) return;
    final src = context.read<MusicSource>();
    final lib = context.read<Library>();
    setState(() {
      _busy = true;
      _progress = null;
      _status = 'Leyendo la lista…';
    });
    try {
      String name;
      List<SongRef> songs;
      if (SpotifyImport.isSpotifyLink(input)) {
        final l = await SpotifyImport.fetch(input);
        name = l.name;
        songs = l.songs;
      } else {
        name = 'Lista importada';
        songs = SpotifyImport.parseText(input);
      }
      if (songs.isEmpty) throw Exception('No encontré canciones en el texto');
      setState(() => _status = 'Buscando ${songs.length} canciones…');
      final tracks = await SpotifyImport.match(
        src,
        songs,
        onProgress: (d, t) {
          if (mounted) setState(() => _progress = d / t);
        },
      );
      lib.createPlaylist(name, tracks: tracks, source: 'Spotify');
      if (!mounted) return;
      setState(
        () => _status =
            'Listo: "$name" con ${tracks.length} de ${songs.length} canciones.',
      );
    } catch (e) {
      if (mounted) setState(() => _status = 'Error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Importar de Spotify')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Opción 1: en Spotify abre la playlist o álbum › Compartir › Copiar enlace, y pégalo aquí. '
          'La lista debe ser pública (Spotify no deja leer listas privadas sin iniciar sesión).\n\n'
          'Opción 2: pega una canción por línea ("Artista - Canción") o el contenido de un CSV '
          'exportado (por ejemplo con exportify.app).',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _ctrl,
          minLines: 1,
          maxLines: 8,
          decoration: const InputDecoration(
            labelText: 'Enlace de Spotify o lista de canciones',
            hintText: 'https://open.spotify.com/playlist/…',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _import,
          icon: const Icon(Icons.download),
          label: const Text('Importar'),
        ),
        if (_busy) ...[
          const SizedBox(height: 16),
          LinearProgressIndicator(value: _progress),
        ],
        if (_status != null) ...[const SizedBox(height: 12), Text(_status!)],
      ],
    ),
  );
}
