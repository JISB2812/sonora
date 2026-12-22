import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/story.dart';
import '../core/image_cache.dart';
import 'kit/components.dart';
import 'kit/tokens.dart';
import '../core/device_form.dart';

import '../core/connect_service.dart';
import '../core/downloads.dart';
import '../core/library.dart';
import '../core/models.dart';
import '../core/music_source.dart';
import '../core/greetings.dart';
import '../core/para_ahora.dart';
import '../core/player_controller.dart';
import '../core/settings.dart';
import '../core/suggestions.dart';
import 'app_shell.dart' show shellTab;
import 'assistant_page.dart';
import 'library_pages.dart' show TrackListPage;
import 'moods_page.dart';
import 'playlists_page.dart' show PlaylistDetailPage, addToPlaylistSheet;
import 'profiles_page.dart' show unlockProfile;
import 'search_page.dart';
import 'artist_page.dart';
import 'player_bar.dart' show openNowPlaying;
import 'widgets.dart';

// Secciones del Inicio divididas por responsabilidad (plan 2 · 04.21).
part 'home/actions.dart';
part 'home/header.dart';
part 'home/cards.dart';
part 'home/sky.dart';
part 'home/hero.dart';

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
  'now': ('Para ahora', 'parati'),
  'continue': ('Seguir escuchando', 'tuyo'),
  'quick': ('Accesos rápidos', 'tuyo'),
  'suggest': ('Sugerencias para ti', 'parati'),
  'moods': ('Moods y momentos', 'explorar'),
  'mixes': ('Tus mixes', 'tuyo'),
  'because': ('Porque escuchaste…', 'parati'),
  'artists': ('Tus artistas', 'tuyo'),
  'genres': ('Tus géneros', 'parati'),
  'more': ('Más de tu artista top', 'parati'),
  'ai': ('Pedile a la IA', 'explorar'),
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
  late String _filter = context.read<Library>().viewPref('home') ?? 'todo';
  int _refresh = 0;

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 6) return 'Buenas noches';
    if (h < 12) return 'Buenos días';
    if (h < 20) return 'Buenas tardes';
    return 'Buenas noches';
  }

  String _subtitle() => Greetings.subtitle(DateTime.now());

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
                        onSelected: (_) {
                          setState(() => _filter = id);
                          context.read<Library>().setViewPref(
                            'home',
                            id == 'todo' ? null : id,
                          );
                        },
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
      case 'now':
        final now = ParaAhora.of(DateTime.now(), lib);
        return [
          if (!kIsWeb) box(const _ContinueElsewhere()),
          if (now != null) box(_HomeHero(now)),
        ];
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
          box(
            _SectionTitle(
              'Moods y momentos',
              trailing: kIsWeb
                  ? null
                  : TextButton(
                      onPressed: () => openMoods(context),
                      child: const Text('Ver todo'),
                    ),
            ),
          ),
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
              Story.mixSubtitle(lib.mostPlayed, empty: 'Tus repetidas'),
              lib.mostPlayed,
              const Color(0xFFE8115B),
            ),
          if (lib.recentDiscoveries.isNotEmpty)
            (
              'Descubrimientos',
              Story.mixSubtitle(
                lib.recentDiscoveries,
                empty: 'Artistas nuevos para vos',
              ),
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
              Story.mixSubtitle(
                lib.history.take(50).toList(),
                empty: 'Tu historial',
              ),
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
