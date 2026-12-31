import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../core/library.dart';
import '../core/settings.dart';
import '../core/models.dart';
import '../core/music_source.dart';
import '../core/player_controller.dart';
import '../core/deep_link.dart';
import '../core/deezer_import.dart';
import '../core/spotify_import.dart';
import '../core/weekly_discovery.dart';
import 'library_pages.dart' show TrackListPage;
import 'profiles_page.dart' show askName;
import 'artist_page.dart' show openArtist;
import 'track_list_editor.dart';
import 'kit/surface.dart';
import 'widgets.dart';
import 'kit/undo.dart';

/// Listas: inteligentes (automáticas), propias e importadas de Spotify,
/// más tus artistas seguidos.
class PlaylistsPage extends StatelessWidget {
  const PlaylistsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final smart = <(IconData, String, String, List<Track>)>[
      (
        Icons.local_fire_department,
        'Lo más escuchado',
        'Tus canciones que más repites',
        lib.mostPlayed,
      ),
      (
        Icons.explore,
        'Descubrimientos recientes',
        'Artistas nuevos para ti',
        lib.recentDiscoveries,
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
              onPressed: lib.playlists.length < 2
                  ? null
                  : () => mergeDialog(context, null),
              icon: const Icon(Icons.merge),
              label: const Text('Unir listas'),
            ),
            FilledButton.tonalIcon(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const ImportPage())),
              icon: const Icon(Icons.download),
              label: const Text('Importar lista'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ListTile(
          leading: const IconPlate(Icons.person_add_alt_1),
          title: const Text('Artistas que seguís'),
          subtitle: Text(
            lib.followed.isEmpty
                ? 'Seguí cantantes para verlos primero en tu Inicio'
                : '${lib.followed.length} artistas',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const FollowedArtistsPage()),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Listas inteligentes',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final (icon, name, sub, tracks) in smart)
          ListTile(
            leading: IconPlate(icon),
            title: Text(name),
            subtitle: Text(sub),
            enabled: tracks.isNotEmpty,
            onTap: () => _open(context, name, tracks),
          ),
        ListTile(
          leading: const IconPlate(Icons.auto_awesome),
          title: const Text('Descubrimiento semanal'),
          subtitle: const Text(
            'Canciones que nunca escuchaste, nuevas cada lunes',
          ),
          enabled: lib.totalPlays > 0,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const WeeklyDiscoveryPage()),
          ),
        ),
        if (lib.tags.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Tus etiquetas', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in lib.tags.entries)
                ActionChip(
                  avatar: const Icon(Icons.sell_outlined, size: 18),
                  label: Text('${e.key} (${e.value})'),
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => TagPage(e.key))),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'Tus listas (${lib.playlists.length})',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (lib.playlists.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Creá una lista o importá tus playlists de Spotify con su enlace.',
            ),
          ),
        if (lib.trashedPlaylists() case final trash when trash.isNotEmpty)
          ListTile(
            leading: const IconPlate(Icons.delete_outline),
            title: const Text('Papelera de listas'),
            subtitle: Text(
              trash.length == 1
                  ? '1 lista borrada, se puede recuperar'
                  : '${trash.length} listas borradas, se pueden recuperar',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const TrashPage())),
          ),
        for (final l in lib.sortedPlaylists)
          ListTile(
            leading: PlaylistCover(l.tracks),
            title: Row(
              children: [
                if (l.pinned)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: Icon(
                      Icons.push_pin,
                      size: 16,
                      semanticLabel: 'Fijada',
                    ),
                  ),
                Expanded(
                  child: Text(
                    l.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            subtitle: Text(
              [
                '${l.tracks.length} canciones',
                ?l.source,
                ?l.description,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Reproducir',
                  icon: const Icon(Icons.play_arrow),
                  onPressed: l.tracks.isEmpty
                      ? null
                      : () => context.read<PlayerController>().playList(
                          List.of(l.tracks),
                        ),
                ),
                PlaylistMenu(l),
              ],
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
              empty: 'Escuchá más música para llenar esta lista',
            ),
          ),
        ),
      );
}

/// Menú ⋮ de una lista: editar, fijar, duplicar, unir, quitar repetidas,
/// borrar.
class PlaylistMenu extends StatelessWidget {
  const PlaylistMenu(this.list, {super.key, this.onDeleted});
  final Playlist list;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final lib = context.read<Library>();
    return PopupMenuButton<String>(
      tooltip: 'Opciones de la lista',
      onSelected: (v) async {
        final m = ScaffoldMessenger.of(context);
        switch (v) {
          case 'edit':
            await editPlaylistDialog(context, list);
          case 'pin':
            lib.togglePin(list);
          case 'dup':
            final c = lib.duplicatePlaylist(list);
            m.showSnackBar(SnackBar(content: Text('Creaste "${c.name}"')));
          case 'merge':
            await mergeDialog(context, list);
          case 'dedupe':
            final n = lib.removeDuplicates(list);
            m.showSnackBar(
              SnackBar(
                content: Text(
                  n == 0
                      ? 'No había canciones repetidas'
                      : 'Quitaste $n repetidas',
                ),
              ),
            );
          case 'delete':
            final messenger = ScaffoldMessenger.maybeOf(context);
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(
                  '¿Borrar «${list.name}» (${list.tracks.length} canciones)?',
                ),
                content: const Text(
                  'Las canciones siguen en tu biblioteca. La lista queda '
                  '${Library.trashDays} días en la papelera, por si la querés '
                  'recuperar.',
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
            if (ok == true) {
              lib.deletePlaylist(list);
              onDeleted?.call();
              messenger?.showSnackBar(
                SnackBar(
                  content: Text('«${list.name}» está en la papelera.'),
                  action: SnackBarAction(
                    label: 'Deshacer',
                    onPressed: () => lib.restorePlaylist(list.id),
                  ),
                ),
              );
            }
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'edit',
          child: Text('Editar nombre y descripción'),
        ),
        PopupMenuItem(
          value: 'pin',
          child: Text(list.pinned ? 'Desfijar' : 'Fijar arriba'),
        ),
        const PopupMenuItem(value: 'dup', child: Text('Duplicar')),
        const PopupMenuItem(
          value: 'merge',
          child: Text('Unir otras listas aquí'),
        ),
        const PopupMenuItem(value: 'dedupe', child: Text('Quitar repetidas')),
        const PopupMenuItem(value: 'delete', child: Text('Borrar lista')),
      ],
    );
  }
}

/// Editar nombre y descripción de una lista.
Future<void> editPlaylistDialog(BuildContext context, Playlist l) async {
  final name = TextEditingController(text: l.name);
  final desc = TextEditingController(text: l.description ?? '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Editar lista'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: name,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Nombre'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: desc,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(
              labelText: 'Descripción (opcional)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
  if (ok == true && context.mounted) {
    context.read<Library>().updatePlaylist(
      l,
      name: name.text,
      description: desc.text,
    );
  }
  name.dispose();
  desc.dispose();
}

/// Unir listas: elige cuáles; van a [target] o a una lista nueva.
Future<void> mergeDialog(BuildContext context, Playlist? target) async {
  final lib = context.read<Library>();
  final picked = <Playlist>{};
  var deleteAfter = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(target == null ? 'Unir listas' : 'Unir a "${target.name}"'),
        content: SizedBox(
          width: 400,
          child: ListView(
            shrinkWrap: true,
            children: [
              Text(
                target == null
                    ? 'Elegí dos o más: se crea una lista nueva con todas sus canciones, sin repetir.'
                    : 'Elegí qué listas sumar a esta, sin repetir canciones.',
              ),
              for (final l in lib.playlists)
                if (!identical(l, target))
                  CheckboxListTile(
                    value: picked.contains(l),
                    title: Text(l.name),
                    subtitle: Text('${l.tracks.length} canciones'),
                    onChanged: (v) =>
                        set(() => v == true ? picked.add(l) : picked.remove(l)),
                  ),
              SwitchListTile(
                title: const Text('Borrar las listas unidas'),
                value: deleteAfter,
                onChanged: (v) => set(() => deleteAfter = v),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: picked.length < (target == null ? 2 : 1)
                ? null
                : () => Navigator.pop(ctx, true),
            child: const Text('Unir'),
          ),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final into =
      target ??
      lib.createPlaylist(picked.map((l) => l.name).take(3).join(' + '));
  final n = lib.mergePlaylists(
    into,
    picked.toList(),
    deleteSources: deleteAfter,
  );
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('"${into.name}": se sumaron $n canciones')),
  );
}

class PlaylistDetailPage extends StatelessWidget {
  const PlaylistDetailPage(this.list, {super.key});
  final Playlist list;

  @override
  Widget build(BuildContext context) {
    context.watch<Library>();
    final total = list.tracks.fold<int>(0, (s, t) => s + t.durationSec);
    return Scaffold(
      appBar: AppBar(
        title: Text(list.name),
        actions: [
          IconButton(
            tooltip: 'Editar',
            icon: const Icon(Icons.edit),
            onPressed: () => editPlaylistDialog(context, list),
          ),
          PlaylistMenu(list, onDeleted: () => Navigator.pop(context)),
        ],
      ),
      body: TrackListEditor(
        playlist: list,
        header: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Text(
            [
              '${list.tracks.length} canciones',
              if (total > 0) fmtDuration(Duration(seconds: total)),
              ?list.description,
            ].join(' · '),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// Elige una lista (o crea una nueva). Null si se cancela.
Future<Playlist?> pickPlaylist(
  BuildContext context, {
  String title = 'Elegir lista',
  Playlist? exclude,
}) async {
  final lib = context.read<Library>();
  return showModalBottomSheet<Playlist>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(title, style: Theme.of(ctx).textTheme.titleLarge),
            ),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('Nueva lista'),
              onTap: () async {
                final n = await askName(ctx, 'Nueva lista');
                if (n != null && ctx.mounted) {
                  Navigator.pop(ctx, lib.createPlaylist(n));
                }
              },
            ),
            for (final l in lib.sortedPlaylists)
              if (!identical(l, exclude))
                ListTile(
                  leading: const Icon(Icons.queue_music),
                  title: Text(l.name),
                  subtitle: Text('${l.tracks.length} canciones'),
                  onTap: () => Navigator.pop(ctx, l),
                ),
          ],
        ),
      ),
    ),
  );
}

/// Elige una lista (o crea una) para añadir [track].
Future<void> addToPlaylistSheet(BuildContext context, Track track) async {
  final lib = context.read<Library>();
  final m = ScaffoldMessenger.of(context);
  final l = await pickPlaylist(context, title: 'Añadir a una lista');
  if (l == null) return;
  if (l.tracks.contains(track)) {
    m.showSnackBar(SnackBar(content: Text('Ya estaba en "${l.name}"')));
    return;
  }
  lib.addToPlaylist(l, track);
  m.showSnackBar(SnackBar(content: Text('Añadida a "${l.name}"')));
}

/// Poner estilo (género) a una o varias canciones.
Future<void> pickStyle(BuildContext context, List<Track> tracks) async {
  final lib = context.read<Library>();
  final current = tracks.length == 1 ? lib.styleOf(tracks.first) : null;
  final style = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tracks.length == 1
                  ? 'Estilo de "${tracks.first.title}"'
                  : 'Estilo de ${tracks.length} canciones',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            const Text(
              'Sirve para filtrar tus listas. Las demás canciones del mismo artista lo toman solas.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in lib.knownStyles)
                  ChoiceChip(
                    label: Text(s),
                    selected: s == current,
                    onSelected: (_) => Navigator.pop(ctx, s),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 18),
                  label: const Text('Otro…'),
                  onPressed: () async {
                    final n = await askName(ctx, 'Nuevo estilo');
                    if (n != null && ctx.mounted) Navigator.pop(ctx, n);
                  },
                ),
                if (tracks.any(lib.styleIsManual))
                  ActionChip(
                    avatar: const Icon(Icons.close, size: 18),
                    label: const Text('Quitar estilo'),
                    onPressed: () => Navigator.pop(ctx, ''),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (style == null) return;
  lib.setStyle(tracks, style.isEmpty ? null : style);
}

/// Artistas que sigues: abrirlos, reproducir lo suyo o dejar de seguir.
class FollowedArtistsPage extends StatelessWidget {
  const FollowedArtistsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final known = <String, Track>{
      for (final t in [...lib.history.reversed, ...lib.favorites]) t.artist: t,
    };
    final suggestions = lib.topArtists
        .where((a) => a.isNotEmpty && !lib.isFollowing(a))
        .take(8)
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Artistas que seguís')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: FilledButton.tonalIcon(
              onPressed: () async {
                final n = await askName(context, 'Seguir a un artista');
                if (n != null && !lib.isFollowing(n)) lib.toggleFollow(n);
              },
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Seguir a un artista'),
            ),
          ),
          if (lib.followed.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Todavía no seguís a nadie. Tocá "Seguir" en la página de un artista o en el menú ⋮ de una canción.',
              ),
            ),
          for (final a in lib.followed)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: placeholderColor(
                  a,
                  Theme.of(context).brightness,
                ),
                foregroundImage: known[a] == null
                    ? null
                    : CachedNetImage.of(known[a]!.thumb),
                child: Text(a.isEmpty ? '?' : a.characters.first.toUpperCase()),
              ),
              title: Text(a),
              subtitle: Text(
                (lib.artistPlays[a] ?? 0) == 0
                    ? 'Aún no lo escuchaste'
                    : 'Lo escuchaste ${lib.artistPlays[a]} veces',
              ),
              trailing: TextButton(
                onPressed: () {
                  lib.toggleFollow(a);
                  Undo.push(
                    'Dejaste de seguir a $a',
                    () => lib.toggleFollow(a),
                    messenger: ScaffoldMessenger.of(context),
                  );
                },
                child: const Text('Dejar de seguir'),
              ),
              onTap: () => openArtist(context, a),
            ),
          if (suggestions.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Quizás quieras seguir',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final a in suggestions)
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 18),
                      label: Text(a),
                      onPressed: () => lib.toggleFollow(a),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Importar playlists: enlace público de Spotify o texto/CSV pegado.
class ImportPage extends StatefulWidget {
  const ImportPage({super.key, this.initial});

  /// Enlace ya cargado (p. ej. una lista de YouTube abierta con Sonora).
  final String? initial;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _status;
  double? _progress;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      _ctrl.text = widget.initial!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _import());
    }
  }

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
      // Lista pública de YouTube / YouTube Music: ya trae las canciones.
      final ytList = Uri.tryParse(input) == null
          ? null
          : DeepLink.playlistIdFromLink(Uri.parse(input));
      if (ytList != null) {
        final (yName, yTracks) = await src.ytPlaylist(ytList);
        if (yTracks.isEmpty) {
          throw Exception('La lista está vacía o es privada');
        }
        lib.createPlaylist(yName, tracks: yTracks, source: 'YouTube Music');
        if (mounted) {
          setState(
            () => _status = 'Listo: "$yName" con ${yTracks.length} canciones.',
          );
        }
        return;
      }
      String name;
      List<SongRef> songs;
      var missing = 0;
      var capped = false;
      var from = 'Spotify';
      if (DeezerImport.isDeezerLink(input)) {
        from = 'Deezer';
        final l = await DeezerImport.fetch(input);
        name = l.name;
        songs = l.songs;
        if (l.capped) {
          missing = l.total! - l.songs.length;
        }
      } else if (SpotifyImport.isSpotifyLink(input)) {
        final st = context.read<Settings>();
        final official = st.spotifyId.isNotEmpty && st.spotifySecret.isNotEmpty;
        final l = official
            ? await SpotifyImport.fetchOfficial(
                input,
                clientId: st.spotifyId,
                clientSecret: st.spotifySecret,
              )
            : await SpotifyImport.fetch(input);
        name = l.name;
        songs = l.songs;
        missing = l.partial ? l.total! - l.songs.length : 0;
        capped = l.capped;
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
      lib.createPlaylist(name, tracks: tracks, source: from);
      if (!mounted) return;
      setState(
        () => _status =
            'Listo: "$name" con ${tracks.length} de ${songs.length} canciones.'
            '${missing > 0 && from == 'Deezer' ? ' Se leyeron las primeras ${DeezerImport.maxSongs}; quedaron $missing afuera.' : ''}'
            '${missing > 0 && from == 'Spotify' ? ' Spotify no dejó leer $missing; para esas pega el CSV de exportify.app.' : ''}'
            '${capped ? ' Sin app de Spotify solo se leen las primeras 100: para la lista completa configura "Lista completa" abajo.' : ''}',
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
    appBar: AppBar(title: const Text('Importar lista')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Opción 1: en Spotify, Deezer o YouTube Music abrí la playlist o álbum › Compartir › Copiar enlace, y pegalo acá. '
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
            labelText: 'Enlace de Spotify / YouTube Music o lista de canciones',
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
        const SizedBox(height: 16),
        const _SpotifyAppTile(),
      ],
    ),
  );
}

/// App propia de Spotify para leer listas de más de 100 canciones con la
/// API oficial (gratis, se crea una vez en developer.spotify.com).
class _SpotifyAppTile extends StatefulWidget {
  const _SpotifyAppTile();

  @override
  State<_SpotifyAppTile> createState() => _SpotifyAppTileState();
}

class _SpotifyAppTileState extends State<_SpotifyAppTile> {
  late final _id = TextEditingController(
    text: context.read<Settings>().spotifyId,
  );
  late final _secret = TextEditingController(
    text: context.read<Settings>().spotifySecret,
  );

  @override
  void dispose() {
    _id.dispose();
    _secret.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final ok = s.spotifyId.isNotEmpty && s.spotifySecret.isNotEmpty;
    return Card(
      child: ExpansionTile(
        leading: Icon(ok ? Icons.check_circle : Icons.all_inclusive),
        title: const Text('Lista completa (más de 100 canciones)'),
        subtitle: Text(ok ? 'Configurada' : 'Sin configurar: se leen 100'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          const Text(
            'Sin iniciar sesión, Spotify solo muestra las primeras 100 '
            'canciones. Para traer la lista entera, crea gratis tu propia '
            'app de Spotify (una sola vez):\n'
            '1. Entra a developer.spotify.com › Dashboard › Create app.\n'
            '2. Ponele cualquier nombre, en Redirect URI escribí '
            'http://127.0.0.1:8888 y marca "Web API".\n'
            '3. Copiá el Client ID y el Client Secret y pegalos aquí.\n\n'
            'Se guardan cifrados solo en este dispositivo. Las listas creadas '
            'por Spotify (Top 50, This Is…) no se pueden leer así: para esas '
            'usá el CSV de exportify.app.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _id,
            decoration: const InputDecoration(
              labelText: 'Client ID',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _secret,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Client Secret',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              FilledButton(
                onPressed: () {
                  s.setSpotifyApp(_id.text, _secret.text);
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('Guardado')));
                },
                child: const Text('Guardar'),
              ),
              const SizedBox(width: 8),
              if (ok)
                TextButton(
                  onPressed: () {
                    _id.clear();
                    _secret.clear();
                    s.setSpotifyApp('', '');
                  },
                  child: const Text('Borrar'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Papelera de listas (plan 2 · 06.44): las borradas de los últimos días.
class TrashPage extends StatelessWidget {
  const TrashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final items = lib.trashedPlaylists();
    final now = DateTime.now();
    String left(DateTime at) {
      final d =
          Library.trashDays - now.difference(at).inDays.clamp(0, 9999).toInt();
      return d <= 1 ? 'se borra mañana' : 'se borra en $d días';
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Papelera de listas'),
        actions: [
          if (items.isNotEmpty)
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('¿Vaciar la papelera?'),
                    content: Text(
                      items.length == 1
                          ? 'La lista se borra para siempre.'
                          : 'Las ${items.length} listas se borran para siempre.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancelar'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Vaciar'),
                      ),
                    ],
                  ),
                );
                if (ok == true) lib.emptyTrash();
              },
              child: const Text('Vaciar'),
            ),
        ],
      ),
      body: items.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No hay listas borradas. Las que borres quedan acá '
                  '${Library.trashDays} días.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              children: [
                for (final (at, l) in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          leading: PlaylistCover(l.tracks),
                          title: Text(l.name),
                          subtitle: Text(
                            '${l.tracks.length} canciones · ${left(at)}',
                          ),
                        ),
                        // Debajo y no al costado: con letra grande no entran.
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              TextButton.icon(
                                icon: const Icon(Icons.delete_forever_outlined),
                                label: const Text('Borrar para siempre'),
                                onPressed: () => lib.emptyTrash(l.id),
                              ),
                              FilledButton.tonal(
                                onPressed: () {
                                  lib.restorePlaylist(l.id);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        '«${l.name}» volvió a tus listas.',
                                      ),
                                    ),
                                  );
                                },
                                child: const Text('Recuperar'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Descubrimiento semanal (plan 2 · 01.42).
class WeeklyDiscoveryPage extends StatefulWidget {
  const WeeklyDiscoveryPage({super.key});

  @override
  State<WeeklyDiscoveryPage> createState() => _WeeklyDiscoveryPageState();
}

class _WeeklyDiscoveryPageState extends State<WeeklyDiscoveryPage> {
  late final Future<List<Track>> _list = WeeklyDiscovery.of(
    context.read<Library>(),
    context.read<MusicSource>(),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: FutureBuilder<List<Track>>(
      future: _list,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 12),
                Text('Armando tu descubrimiento de la semana…'),
              ],
            ),
          );
        }
        return TrackListPage(
          title: 'Descubrimiento semanal',
          tracks: snap.data ?? const [],
          empty:
              'No pude armarla ahora. Revisá la conexión o escuchá un poco más '
              'y volvé a probar.',
        );
      },
    ),
  );
}

/// Canciones con una etiqueta propia (plan 2 · 06.42).
class TagPage extends StatelessWidget {
  const TagPage(this.tag, {super.key});
  final String tag;

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Borrar la etiqueta',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text('¿Borrar la etiqueta «$tag»?'),
                  content: const Text('Las canciones no se borran.'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Borrar'),
                    ),
                  ],
                ),
              );
              if (ok != true || !context.mounted) return;
              lib.deleteTag(tag);
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
      body: TrackListPage(
        title: tag,
        tracks: lib.tagged(tag),
        empty: 'Ninguna canción tiene esta etiqueta todavía.',
      ),
    );
  }
}
