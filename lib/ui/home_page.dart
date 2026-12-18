import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';

import '../core/downloads.dart';
import '../core/library.dart';
import '../core/models.dart';
import '../core/music_source.dart';
import '../core/player_controller.dart';
import '../core/settings.dart';
import '../core/suggestions.dart';
import 'app_shell.dart' show shellTab;
import 'assistant_page.dart';
import 'library_pages.dart' show TrackListPage;
import 'playlists_page.dart' show PlaylistDetailPage, addToPlaylistSheet;
import 'profiles_page.dart' show unlockProfile;
import 'search_page.dart';
import 'artist_page.dart';
import 'player_bar.dart' show openNowPlaying;
import 'widgets.dart';

const moods = [
  ('Para entrenar', Icons.fitness_center, 'música para entrenar'),
  ('Relajarse', Icons.spa, 'música relajante'),
  ('Fiesta', Icons.celebration, 'música de fiesta éxitos'),
  ('Concentración', Icons.psychology, 'lofi para estudiar'),
  ('Romántica', Icons.favorite, 'canciones románticas en español'),
  ('Para dormir', Icons.bedtime, 'música para dormir'),
  ('Éxitos actuales', Icons.trending_up, 'éxitos 2026'),
  ('En el auto', Icons.directions_car, 'música para viajar en auto'),
];

/// Nombre visible y categoría (filtro) de cada sección del Inicio.
const homeSections = <String, (String, String)>{
  'continue': ('Seguir escuchando', 'tuyo'),
  'quick': ('Accesos rápidos', 'tuyo'),
  'suggest': ('Sugerencias para ti', 'parati'),
  'moods': ('Moods y momentos', 'explorar'),
  'mixes': ('Tus mixes', 'tuyo'),
  'because': ('Porque escuchaste…', 'parati'),
  'artists': ('Tus artistas', 'tuyo'),
  'genres': ('Tus géneros', 'parati'),
  'more': ('Más de tu artista top', 'parati'),
  'ai': ('Pídele a la IA', 'explorar'),
};

const _filters = [
  ('todo', 'Todo'),
  ('parati', 'Para ti'),
  ('tuyo', 'Lo tuyo'),
  ('explorar', 'Explorar'),
];

/// Inicio: saludo, accesos rápidos y estanterías personalizables
/// (orden, visibilidad y tamaño se eligen en "Personalizar").
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _filter = 'todo';
  int _refresh = 0;

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 6) return 'Buenas noches';
    if (h < 12) return 'Buenos días';
    if (h < 20) return 'Buenas tardes';
    return 'Buenas noches';
  }

  String _subtitle() {
    final h = DateTime.now().hour;
    if (h < 6) return 'Algo tranquilo para la madrugada';
    if (h < 12) return 'Arranca el día con tu música';
    if (h < 20) return 'Tu banda sonora de la tarde';
    return 'Música para cerrar el día';
  }

  Future<void> _onRefresh() async {
    setState(() => _refresh++);
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final s = context.watch<Settings>();
    final scheme = Theme.of(context).colorScheme;
    final size = const [118.0, 140.0, 168.0][s.homeDensity.clamp(0, 2)];
    final fresh = lib.history.isEmpty && s.genres.isEmpty;

    final sections = <Widget>[];
    for (final id in s.homeOrder) {
      if (s.homeHidden.contains(id)) continue;
      final cat = homeSections[id]?.$2;
      if (_filter != 'todo' && cat != _filter) continue;
      sections.addAll(_section(id, lib, s, size));
    }

    return RefreshIndicator(
      onRefresh: _onRefresh,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: SkyHeader(
              child: Row(
                children: [
                  _ProfileButton(lib.current),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_greeting()}${lib.current == null ? '' : ', ${lib.current!.name}'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          _subtitle(),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Buscar',
                    icon: const Icon(Icons.search),
                    onPressed: () => shellTab.value = 1,
                  ),
                  IconButton(
                    tooltip: 'Personalizar Inicio',
                    icon: const Icon(Icons.tune),
                    onPressed: () => showHomeCustomizer(context),
                  ),
                ],
              ),
            ),
          ),
          SliverPersistentHeader(
            pinned: true,
            delegate: _ChipsHeader(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                children: [
                  for (final (id, label) in _filters)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(label),
                        selected: _filter == id,
                        showCheckmark: false,
                        shape: const StadiumBorder(),
                        onSelected: (_) => setState(() => _filter = id),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (fresh) const SliverToBoxAdapter(child: _FirstSteps()),
          if (s.showSurvey && !fresh)
            const SliverToBoxAdapter(child: _Survey()),
          ...sections,
          if (sections.isEmpty && !fresh)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    const EmptyState(
                      Icons.dashboard_customize_outlined,
                      'No hay secciones visibles en este filtro',
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => showHomeCustomizer(context),
                      icon: const Icon(Icons.tune),
                      label: const Text('Personalizar Inicio'),
                    ),
                  ],
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
  }

  List<Widget> _section(String id, Library lib, Settings s, double size) {
    final last = lib.history.isNotEmpty ? lib.history.first : null;
    final artists = [
      ...lib.followed,
      ...lib.topArtists.where((a) => !lib.followed.contains(a)),
    ].take(10).toList();
    Widget box(Widget w) => SliverToBoxAdapter(child: w);
    switch (id) {
      case 'continue':
        return [if (last != null) box(_ContinueCard(last))];
      case 'quick':
        final items = <_QuickItem>[
          if (lib.favorites.isNotEmpty)
            _QuickItem.icon(
              'Tus favoritos',
              Icons.favorite,
              const Color(0xFF5038A0),
              () => _openList(context, 'Tus favoritos', lib.favorites),
            ),
          for (final p
              in lib.playlists.where((p) => p.tracks.isNotEmpty).take(3))
            _QuickItem.track(
              p.name,
              p.tracks.first,
              () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => PlaylistDetailPage(p))),
            ),
          for (final (i, t) in lib.history.take(8).indexed)
            _QuickItem.track(
              t.title,
              t,
              () => context.read<PlayerController>().playList(
                lib.history.take(8).toList(),
                start: i,
              ),
              track: t,
            ),
        ].take(8).toList();
        if (items.isEmpty) return const [];
        return [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 340,
                mainAxisExtent: 58,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: items.length,
              itemBuilder: (context, i) =>
                  _QuickTile(items[i], autofocus: i == 0),
            ),
          ),
        ];
      case 'suggest':
        return [
          if (last != null)
            box(
              _Shelf(
                key: ValueKey('sug-${last.id}-$_refresh'),
                title: 'Sugerencias para ti',
                subtitle: 'Según lo que escuchaste hoy',
                size: size,
                loader: (src) => buildSuggestions(src, lib),
              ),
            ),
        ];
      case 'moods':
        return [
          box(const _SectionTitle('Moods y momentos')),
          box(
            SizedBox(
              height: 2 * 64 + 10,
              child: GridView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisExtent: 168,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                ),
                itemCount: moods.length,
                itemBuilder: (context, i) {
                  final (label, icon, query) = moods[i];
                  final hue = (i * 45.0) % 360;
                  return _MoodCard(
                    label: label,
                    icon: icon,
                    color: HSLColor.fromAHSL(1, hue, 0.55, 0.38).toColor(),
                    onTap: () => openSearch(context, query, title: label),
                  );
                },
              ),
            ),
          ),
        ];
      case 'mixes':
        final mixes = <(String, String, List<Track>, Color)>[
          if (lib.mostPlayed.isNotEmpty)
            (
              'Lo más escuchado',
              'Tus repetidas',
              lib.mostPlayed,
              const Color(0xFFE8115B),
            ),
          if (lib.recentDiscoveries.isNotEmpty)
            (
              'Descubrimientos',
              'Artistas nuevos para ti',
              lib.recentDiscoveries,
              const Color(0xFF1E3264),
            ),
          if (lib.favorites.isNotEmpty)
            (
              'Favoritos',
              '${lib.favorites.length} canciones',
              lib.favorites,
              const Color(0xFF5038A0),
            ),
          if (lib.history.length > 3)
            (
              'Volver a escuchar',
              'Tu historial',
              lib.history.take(50).toList(),
              const Color(0xFF148A08),
            ),
        ];
        if (mixes.isEmpty) return const [];
        return [
          box(
            const _SectionTitle(
              'Tus mixes',
              subtitle: 'Se arman solos con lo que escuchas',
            ),
          ),
          box(
            SizedBox(
              height: size + 56,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: mixes.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  final (title, sub, tracks, color) = mixes[i];
                  return _MixCard(
                    title: title,
                    subtitle: sub,
                    tracks: tracks,
                    color: color,
                    size: size,
                  );
                },
              ),
            ),
          ),
        ];
      case 'because':
        return [
          if (last != null)
            box(
              _Shelf(
                key: ValueKey('rel-${last.id}-$_refresh'),
                title: 'Porque escuchaste ${last.artist}',
                size: size,
                loader: (src) => src.relatedCached(last),
              ),
            ),
        ];
      case 'artists':
        if (artists.isEmpty) return const [];
        final d = size * 0.78;
        return [
          box(const _SectionTitle('Tus artistas')),
          box(
            SizedBox(
              height: d + 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: artists.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, i) {
                  final a = artists[i];
                  final t = lib.history.firstWhere(
                    (t) => t.artist == a,
                    orElse: () => Track(id: '', title: a, artist: a),
                  );
                  return InkWell(
                    borderRadius: BorderRadius.circular(d),
                    onTap: () => openArtist(context, a),
                    child: SizedBox(
                      width: d,
                      child: Column(
                        children: [
                          ClipOval(
                            child: Image(
                              image: CachedNetImage.of(t.thumb),
                              width: d,
                              height: d,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => CircleAvatar(
                                radius: d / 2,
                                child: const Icon(Icons.person),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            a,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ];
      case 'genres':
        return [
          for (final g in s.genres.take(5))
            box(
              _Shelf(
                key: ValueKey('g-$g-$_refresh'),
                title: 'Para ti: $g',
                size: size,
                loader: (src) => src.shelf('$g canciones populares'),
              ),
            ),
        ];
      case 'more':
        return [
          if (artists.isNotEmpty)
            box(
              _Shelf(
                key: ValueKey('more-${artists.first}-$_refresh'),
                title: 'Más de ${artists.first}',
                size: size,
                loader: (src) => src.shelf(artists.first),
              ),
            ),
        ];
      case 'ai':
        return [box(const _AiBanner())];
    }
    return const [];
  }
}

void _openList(BuildContext context, String title, List<Track> tracks) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(),
        body: TrackListPage(title: title, tracks: tracks, empty: ''),
      ),
    ),
  );
}

void openSearch(BuildContext context, String query, {String? title}) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title ?? query)),
        body: SearchPage(initialQuery: query, showBar: false),
      ),
    ),
  );
}

/// Opciones rápidas de una canción (mantener pulsado una tarjeta).
void showTrackActions(BuildContext context, Track t) {
  final lib = context.read<Library>();
  final p = context.read<PlayerController>();
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Artwork(t),
            title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(t.artist, maxLines: 1),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.play_arrow),
            title: const Text('Reproducir ahora'),
            onTap: () {
              Navigator.pop(ctx);
              p.playTrack(t);
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_play),
            title: const Text('Reproducir a continuación'),
            onTap: () {
              Navigator.pop(ctx);
              p.playNext(t);
            },
          ),
          ListTile(
            leading: const Icon(Icons.queue_music),
            title: const Text('Añadir a la cola'),
            onTap: () {
              Navigator.pop(ctx);
              p.addToQueue(t);
            },
          ),
          ListTile(
            leading: Icon(
              lib.isFavorite(t) ? Icons.favorite : Icons.favorite_border,
            ),
            title: Text(
              lib.isFavorite(t) ? 'Quitar de favoritos' : 'Añadir a favoritos',
            ),
            onTap: () {
              Navigator.pop(ctx);
              lib.toggleFavorite(t);
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add),
            title: const Text('Añadir a una lista'),
            onTap: () {
              Navigator.pop(ctx);
              addToPlaylistSheet(context, t);
            },
          ),
          ListTile(
            leading: const Icon(Icons.link),
            title: const Text('Copiar enlace'),
            onTap: () {
              Navigator.pop(ctx);
              copyTrackLink(context, t);
            },
          ),
          ListTile(
            leading: const Icon(Icons.person_search),
            title: Text('Ir a ${t.artist}'),
            onTap: () {
              Navigator.pop(ctx);
              openArtist(context, t.artist);
            },
          ),
        ],
      ),
    ),
  );
}

/// Hoja para ordenar, ocultar secciones y elegir el tamaño de tarjetas.
void showHomeCustomizer(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => Consumer<Settings>(
        builder: (ctx, s, _) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(
              'Personalizar Inicio',
              style: Theme.of(ctx).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            const Text('Tamaño de tarjetas y listas'),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Compacto')),
                ButtonSegment(value: 1, label: Text('Normal')),
                ButtonSegment(value: 2, label: Text('Grande')),
              ],
              selected: {s.homeDensity},
              onSelectionChanged: (v) => s.setHomeDensity(v.first),
            ),
            const SizedBox(height: 20),
            const Text('Secciones'),
            Text(
              'Arrastra para ordenar. Desactiva las que no uses.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              onReorder: (from, to) {
                final l = List.of(s.homeOrder);
                if (to > from) to--;
                l.insert(to, l.removeAt(from));
                s.setHomeOrder(l);
              },
              children: [
                for (final (i, id) in s.homeOrder.indexed)
                  ListTile(
                    key: ValueKey(id),
                    contentPadding: EdgeInsets.zero,
                    leading: ReorderableDragStartListener(
                      index: i,
                      child: const Icon(Icons.drag_indicator),
                    ),
                    title: Text(homeSections[id]?.$1 ?? id),
                    trailing: Switch(
                      value: !s.homeHidden.contains(id),
                      onChanged: (v) => s.toggleHomeSection(id, v),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Tus géneros'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final g in genreChoices)
                  FilterChip(
                    label: Text(g),
                    selected: s.genres.contains(g),
                    onSelected: (v) => s.setGenres(
                      v ? [...s.genres, g] : (List.of(s.genres)..remove(g)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: s.resetHome,
                icon: const Icon(Icons.restart_alt),
                label: const Text('Restablecer Inicio'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ChipsHeader extends SliverPersistentHeaderDelegate {
  _ChipsHeader({required this.child, required this.color});
  final Widget child;
  final Color color;

  @override
  double get minExtent => 52;
  @override
  double get maxExtent => 52;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) =>
      Material(color: color, elevation: overlaps ? 2 : 0, child: child);

  @override
  bool shouldRebuild(_ChipsHeader old) =>
      old.child != child || old.color != color;
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton(this.profile);
  final Profile? profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final name = p?.name ?? '?';
    return Tooltip(
      message: 'Cambiar de perfil (mantén pulsado para ver todos)',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => _profileSheet(context),
        onLongPress: () => context.read<Library>().signOut(),
        child: CircleAvatar(
          radius: 22,
          backgroundColor: Color(p?.color ?? 0xFF888888),
          child: Text(
            name.isEmpty ? '?' : name.characters.first.toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ),
      ),
    );
  }
}

/// Cambio rápido de perfil sin pasar por la pantalla "¿Quién escucha?".
void _profileSheet(BuildContext context) {
  final lib = context.read<Library>();
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final p in lib.profiles)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: Color(p.color),
                child: Text(
                  p.name.isEmpty ? '?' : p.name.characters.first.toUpperCase(),
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              title: Text(p.name),
              trailing: p == lib.current
                  ? const Icon(Icons.check)
                  : (p.hasPin ? const Icon(Icons.lock, size: 18) : null),
              onTap: () async {
                Navigator.pop(ctx);
                if (p != lib.current && await unlockProfile(context, p)) {
                  lib.selectProfile(p);
                }
              },
            ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.manage_accounts),
            title: const Text('Administrar perfiles'),
            onTap: () {
              Navigator.pop(ctx);
              lib.signOut();
            },
          ),
        ],
      ),
    ),
  );
}

/// Encuesta de 1 toque tras 7 días de uso (se guarda solo en el equipo).
class _Survey extends StatelessWidget {
  const _Survey();

  @override
  Widget build(BuildContext context) {
    final s = context.read<Settings>();
    const faces = ['😞', '😐', '🙂', '😍'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  '¿Qué tal te va con Sonora?',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              for (final (i, f) in faces.indexed)
                IconButton(
                  tooltip: const ['Mal', 'Regular', 'Bien', 'Me encanta'][i],
                  onPressed: () {
                    s.answerSurvey(i);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('¡Gracias! Lo tendremos en cuenta.'),
                      ),
                    );
                  },
                  icon: Text(f, style: const TextStyle(fontSize: 22)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bienvenida para perfiles nuevos, sin historial ni géneros.
class _FirstSteps extends StatelessWidget {
  const _FirstSteps();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Card(
        color: scheme.surfaceContainerHigh,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.waving_hand, color: scheme.primary, size: 32),
              const SizedBox(height: 8),
              Text(
                'Armemos tu Inicio',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'Elige tus géneros o reproduce algo: esta pantalla se '
                'llena sola con lo que te gusta.',
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    autofocus: true,
                    onPressed: () => showHomeCustomizer(context),
                    icon: const Icon(Icons.library_add_check),
                    label: const Text('Elegir géneros'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => shellTab.value = 1,
                    icon: const Icon(Icons.search),
                    label: const Text('Buscar música'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjeta grande para retomar lo último que sonó.
class _ContinueCard extends StatelessWidget {
  const _ContinueCard(this.track);
  final Track track;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final player = context.watch<PlayerController>();
    final isCurrent = player.current == track;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // La que suena: abre el reproductor (con el control remoto es
          // el camino más corto); la pausa queda en el botón de la derecha.
          onTap: () =>
              isCurrent ? openNowPlaying(context) : player.playTrack(track),
          onLongPress: () => showTrackActions(context, track),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Hero(
                  tag: 'home-continue-${track.id}',
                  child: Artwork(track, size: 84),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isCurrent ? 'SONANDO AHORA' : 'SEGUIR ESCUCHANDO',
                        style: TextStyle(
                          color: scheme.primary,
                          fontSize: 11,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () async {
                              final rel = await context
                                  .read<MusicSource>()
                                  .relatedCached(track)
                                  .catchError((_) => <Track>[]);
                              await player.playList([
                                track,
                                ...rel.where((t) => t != track),
                              ]);
                            },
                            icon: const Icon(Icons.radio, size: 18),
                            label: const Text('Radio'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton.filled(
                  iconSize: 30,
                  tooltip: isCurrent && player.playing
                      ? 'Pausar'
                      : 'Reproducir',
                  onPressed: () =>
                      isCurrent ? player.togglePlay() : player.playTrack(track),
                  icon: Icon(
                    isCurrent && player.playing
                        ? Icons.pause
                        : Icons.play_arrow,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AiBanner extends StatelessWidget {
  const _AiBanner();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
    child: Material(
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF7B2FF7), Color(0xFFF107A3)],
          ),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 6,
          ),
          leading: const Icon(Icons.auto_awesome, color: Colors.white),
          title: const Text(
            'Pídele a la IA',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          subtitle: const Text(
            'Dime qué quieres escuchar y armo la lista',
            style: TextStyle(color: Colors.white70),
          ),
          trailing: const Icon(Icons.chevron_right, color: Colors.white),
          onTap: () => openAssistant(context),
        ),
      ),
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.subtitle, this.trailing});
  final String text;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 12, 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class _QuickItem {
  _QuickItem.track(this.label, Track t, this.onTap, {this.track})
    : art = t,
      icon = null,
      color = null;
  _QuickItem.icon(this.label, IconData this.icon, Color this.color, this.onTap)
    : art = null,
      track = null;
  final String label;
  final Track? art;
  final Track? track;
  final IconData? icon;
  final Color? color;
  final VoidCallback onTap;
}

class _QuickTile extends StatelessWidget {
  const _QuickTile(this.item, {this.autofocus = false});
  final _QuickItem item;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final t = item.track;
    final current = context.select<PlayerController, bool>(
      (p) => t != null && p.current == t,
    );
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          autofocus: autofocus,
          onTap: item.onTap,
          onLongPress: t == null ? null : () => showTrackActions(context, t),
          child: Row(
            children: [
              SizedBox(
                width: 58,
                height: 58,
                child: item.art != null
                    ? Image(
                        image: CachedNetImage.of(item.art!.thumb),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(Icons.music_note),
                      )
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              item.color!,
                              item.color!.withValues(alpha: 0.5),
                            ],
                          ),
                        ),
                        child: Icon(item.icon, color: Colors.white),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: current ? scheme.primary : null,
                  ),
                ),
              ),
              if (current)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: PlayingBars(),
                ),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoodCard extends StatelessWidget {
  const _MoodCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    child: Material(
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [color, color.withValues(alpha: 0.6)],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(icon, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Tarjeta de mix: portada en mosaico con color y botón de reproducir.
class _MixCard extends StatelessWidget {
  const _MixCard({
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.color,
    required this.size,
  });
  final String title;
  final String subtitle;
  final List<Track> tracks;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final covers = tracks.take(4).toList();
    return Pressable(
      child: SizedBox(
        width: size,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openList(context, title, tracks),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: size,
                      height: size,
                      color: color,
                      child: covers.length < 4
                          ? Image(
                              image: CachedNetImage.of(covers.first.thumb),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const SizedBox(),
                            )
                          : GridView.count(
                              crossAxisCount: 2,
                              physics: const NeverScrollableScrollPhysics(),
                              padding: EdgeInsets.zero,
                              children: [
                                for (final c in covers)
                                  Image(
                                    image: CachedNetImage.of(c.thumb),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const SizedBox(),
                                  ),
                              ],
                            ),
                    ),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            color.withValues(alpha: 0.85),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    bottom: 8,
                    right: 10,
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 6,
                    top: 6,
                    child: IconButton.filled(
                      tooltip: 'Reproducir $title',
                      onPressed: () =>
                          context.read<PlayerController>().playList(tracks),
                      icon: const Icon(Icons.play_arrow),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fila horizontal de canciones cargada bajo demanda, con esqueleto de carga,
/// reintento si falla y botones "Reproducir" y "Ver todo".
class _Shelf extends StatefulWidget {
  const _Shelf({
    super.key,
    required this.title,
    required this.loader,
    required this.size,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final double size;
  final Future<List<Track>> Function(MusicSource) loader;

  @override
  State<_Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<_Shelf> {
  late Future<List<Track>> _future = _load();

  Future<List<Track>> _load() => widget
      .loader(context.read<MusicSource>())
      .timeout(const Duration(seconds: 25));

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return FutureBuilder<List<Track>>(
      future: _future,
      builder: (context, snap) {
        final items = snap.data ?? const <Track>[];
        final done = snap.connectionState == ConnectionState.done;
        if (done && !snap.hasError && items.isEmpty) return const SizedBox();
        final Widget body;
        if (snap.hasError) {
          body = Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('No se pudo cargar esta sección'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _future = _load()),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                ),
              ],
            ),
          );
        } else if (!done) {
          body = ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: 6,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, _) => _Skeleton(size: size),
          );
        } else {
          body = ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => _TrackCard(
              items[i],
              size: size,
              onTap: () =>
                  context.read<PlayerController>().playList(items, start: i),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionTitle(
              widget.title,
              subtitle: widget.subtitle,
              trailing: items.isEmpty
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Reproducir todo',
                          onPressed: () =>
                              context.read<PlayerController>().playList(items),
                          icon: const Icon(Icons.play_circle_fill),
                        ),
                        TextButton(
                          onPressed: () =>
                              _openList(context, widget.title, items),
                          child: const Text('Ver todo'),
                        ),
                      ],
                    ),
            ),
            SizedBox(height: size + 48, child: body),
          ],
        );
      },
    );
  }
}

class _TrackCard extends StatelessWidget {
  const _TrackCard(this.track, {required this.size, required this.onTap});
  final Track track;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final current = context.select<PlayerController, bool>(
      (p) => p.current == track,
    );
    final scheme = Theme.of(context).colorScheme;
    final offline = context.select<Downloads, bool>(
      (d) => d.isDownloaded(track),
    );
    return Pressable(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        onLongPress: () => showTrackActions(context, track),
        child: SizedBox(
          width: size,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  Artwork(track, size: size),
                  if (offline)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.download_done,
                              size: 12,
                              color: Colors.white,
                            ),
                            SizedBox(width: 3),
                            Text(
                              'Offline',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (current)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: scheme.primary,
                        child: PlayingBars(size: 14, color: scheme.onPrimary),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: current ? scheme.primary : null,
                ),
              ),
              Text(
                track.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Marcador de carga que late suavemente.
class _Skeleton extends StatefulWidget {
  const _Skeleton({required this.size});
  final double size;

  @override
  State<_Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<_Skeleton>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.onSurface;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) _c.stop();
    return FadeTransition(
      opacity: still
          ? const AlwaysStoppedAnimation(0.1)
          : Tween(begin: 0.05, end: 0.14).animate(_c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: base,
              borderRadius: BorderRadius.circular(widget.size > 100 ? 16 : 6),
            ),
          ),
          const SizedBox(height: 8),
          Container(width: widget.size * 0.8, height: 10, color: base),
          const SizedBox(height: 6),
          Container(width: widget.size * 0.5, height: 10, color: base),
        ],
      ),
    );
  }
}

/// Color del cielo según la hora: amanecer, día, atardecer y noche.
Color skyColor(DateTime t, Color day) {
  const stops = <(double, Color)>[
    (0, Color(0xFF283593)), // noche
    (5.5, Color(0xFF3949AB)),
    (7, Color(0xFFFF8A50)), // amanecer
    (10, Color(0x00000000)), // día: color de acento
    (17, Color(0x00000000)),
    (19, Color(0xFFFF4F81)), // atardecer
    (21, Color(0xFF5E35B1)),
    (24, Color(0xFF283593)),
  ];
  final h = t.hour + t.minute / 60;
  for (var i = 0; i < stops.length - 1; i++) {
    final (a, ca) = stops[i];
    final (b, cb) = stops[i + 1];
    if (h >= a && h <= b) {
      Color fix(Color c) => c.a == 0 ? day : c;
      return Color.lerp(fix(ca), fix(cb), (h - a) / (b - a))!;
    }
  }
  return day;
}

/// Encabezado del Inicio con un degradado que sigue la hora del día y se
/// mueve despacio (quieto si el sistema pide quitar animaciones).
class SkyHeader extends StatefulWidget {
  const SkyHeader({super.key, required this.child});
  final Widget child;

  @override
  State<SkyHeader> createState() => _SkyHeaderState();
}

class _SkyHeaderState extends State<SkyHeader>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) _c.stop();
    final color = skyColor(
      DateTime.now(),
      Theme.of(context).colorScheme.primary,
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Container(
        padding: const EdgeInsets.fromLTRB(16, 20, 8, 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.8 + 1.6 * _c.value, -1),
            end: const Alignment(0, 1),
            colors: [color.withValues(alpha: 0.34), Colors.transparent],
          ),
        ),
        child: child,
      ),
      child: widget.child,
    );
  }
}
