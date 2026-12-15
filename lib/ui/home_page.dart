import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/library.dart';
import '../core/models.dart';
import '../core/music_source.dart';
import '../core/player_controller.dart';
import '../core/settings.dart';
import 'search_page.dart';
import '../core/suggestions.dart';
import 'assistant_page.dart';
import 'library_pages.dart' show TrackListPage;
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

/// Inicio estilo Spotify, armado con el historial y gustos del perfil.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 6) return 'Buenas noches';
    if (h < 12) return 'Buenos días';
    if (h < 20) return 'Buenas tardes';
    return 'Buenas noches';
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final s = context.watch<Settings>();
    final recent = lib.history.take(8).toList();
    final last = lib.history.isNotEmpty ? lib.history.first : null;
    final artists = lib.topArtists.take(6).toList();
    final scheme = Theme.of(context).colorScheme;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  scheme.primary.withValues(alpha: 0.25),
                  Colors.transparent,
                ],
              ),
            ),
            child: Text(
              '${_greeting()}, ${lib.current?.name ?? ''}',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
        ),
        if (recent.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 360,
                mainAxisExtent: 64,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: recent.length,
              itemBuilder: (context, i) => _QuickTile(
                recent[i],
                autofocus: i == 0,
                onTap: () =>
                    context.read<PlayerController>().playList(recent, start: i),
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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
                  leading: const Icon(Icons.auto_awesome, color: Colors.white),
                  title: const Text(
                    'Pídele a la IA',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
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
          ),
        ),
        if (lib.history.isNotEmpty)
          SliverToBoxAdapter(
            child: _Shelf(
              // La clave cambia al escuchar algo nuevo, así se renueva.
              title: 'Sugerencias para ti',
              key: ValueKey('sug-${lib.history.first.id}'),
              seeAll: true,
              loader: (src) => buildSuggestions(src, lib),
            ),
          ),
        const SliverToBoxAdapter(child: _SectionTitle('Moods y momentos')),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 96,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: moods.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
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
        if (last != null)
          SliverToBoxAdapter(
            child: _Shelf(
              title: 'Porque escuchaste ${last.artist}',
              loader: (src) => src.relatedCached(last),
            ),
          ),
        if (artists.isNotEmpty) ...[
          const SliverToBoxAdapter(child: _SectionTitle('Tus artistas')),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 150,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: artists.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, i) {
                  final a = artists[i];
                  final t = lib.history.firstWhere(
                    (t) => t.artist == a,
                    orElse: () => lib.history.first,
                  );
                  return InkWell(
                    borderRadius: BorderRadius.circular(60),
                    onTap: () => openSearch(context, a, title: a),
                    child: SizedBox(
                      width: 104,
                      child: Column(
                        children: [
                          ClipOval(
                            child: Image.network(
                              t.thumb,
                              width: 104,
                              height: 104,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const CircleAvatar(
                                radius: 52,
                                child: Icon(Icons.person),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(a, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
        for (final g in s.genres.take(5))
          SliverToBoxAdapter(
            child: _Shelf(
              title: 'Para ti: $g',
              loader: (src) => src.shelf('$g canciones populares'),
            ),
          ),
        if (artists.isNotEmpty)
          SliverToBoxAdapter(
            child: _Shelf(
              title: 'Más de ${artists.first}',
              loader: (src) => src.shelf(artists.first),
            ),
          ),
        if (recent.isEmpty && s.genres.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: EmptyState(
                Icons.explore,
                'Reproduce algo y tu Inicio se irá armando solo',
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
  );
}

class _QuickTile extends StatelessWidget {
  const _QuickTile(this.track, {required this.onTap, this.autofocus = false});
  final Track track;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final current = context.select<PlayerController, bool>(
      (p) => p.current == track,
    );
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        autofocus: autofocus,
        onTap: onTap,
        child: Row(
          children: [
            Image.network(
              track.thumb,
              width: 64,
              height: 64,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox(width: 64),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                track.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: current ? Theme.of(context).colorScheme.primary : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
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
  Widget build(BuildContext context) => Material(
    borderRadius: BorderRadius.circular(12),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Ink(
        width: 150,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [color, color.withValues(alpha: 0.6)],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Colors.white),
              const Spacer(),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Fila horizontal de canciones cargada bajo demanda.
class _Shelf extends StatefulWidget {
  const _Shelf({super.key, required this.title, required this.loader, this.seeAll = false});
  final String title;
  final bool seeAll;
  final Future<List<Track>> Function(MusicSource) loader;

  @override
  State<_Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<_Shelf> {
  late Future<List<Track>> _future = widget.loader(context.read<MusicSource>());

  @override
  void didUpdateWidget(_Shelf old) {
    super.didUpdateWidget(old);
    if (old.title != widget.title)
      _future = widget.loader(context.read<MusicSource>());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Track>>(
      future: _future,
      builder: (context, snap) {
        final items = snap.data ?? const <Track>[];
        if (snap.connectionState == ConnectionState.done && items.isEmpty)
          return const SizedBox();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: _SectionTitle(widget.title)),
                if (widget.seeAll && items.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 12, top: 14),
                    child: TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            appBar: AppBar(),
                            body: TrackListPage(
                              title: widget.title,
                              tracks: items,
                              empty: '',
                            ),
                          ),
                        ),
                      ),
                      child: const Text('Ver todo'),
                    ),
                  ),
              ],
            ),
            SizedBox(
              height: 200,
              child: items.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, i) => InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => context.read<PlayerController>().playList(
                          items,
                          start: i,
                        ),
                        child: SizedBox(
                          width: 140,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Artwork(items[i], size: 140),
                              const SizedBox(height: 6),
                              Text(
                                items[i].title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}
