import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';

import '../core/library.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import '../core/radio_podcasts.dart';
import 'widgets.dart';
import 'kit/components.dart';
import 'kit/watch_player.dart';

/// Radio en vivo y podcasts.
class RadioPodcastsPage extends StatelessWidget {
  const RadioPodcastsPage({super.key});

  @override
  Widget build(BuildContext context) => const DefaultTabController(
    length: 2,
    child: Column(
      children: [
        TabBar(
          tabs: [
            Tab(icon: Icon(Icons.radio), text: 'Radio en vivo'),
            Tab(icon: Icon(Icons.podcasts), text: 'Podcasts'),
          ],
        ),
        Expanded(child: TabBarView(children: [_RadioTab(), _PodcastTab()])),
      ],
    ),
  );
}

// ---------------- Radio ----------------

const _radioCats = [
  ('Chile', 'CL', ''),
  ('Pop', '', 'pop'),
  ('Rock', '', 'rock'),
  ('Noticias', 'CL', 'news'),
  ('Reggaetón', '', 'reggaeton'),
  ('Baladas', '', 'baladas'),
  ('Clásicos', '', 'oldies'),
  ('Electrónica', '', 'electronic'),
  ('Jazz', '', 'jazz'),
  ('Lo-fi', '', 'lofi'),
  ('Clásica', '', 'classical'),
  ('Argentina', 'AR', ''),
  ('México', 'MX', ''),
  ('España', 'ES', ''),
];

class _RadioTab extends StatefulWidget {
  const _RadioTab();

  @override
  State<_RadioTab> createState() => _RadioTabState();
}

class _RadioTabState extends State<_RadioTab> {
  int _cat = 0;
  String _query = '';
  late Future<List<Track>> _future = _load();

  Future<List<Track>> _load() {
    if (_query.isNotEmpty) return RadioService.search(name: _query);
    final (_, cc, tag) = _radioCats[_cat];
    return RadioService.search(countryCode: cc, tag: tag);
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final favs = lib.favoriteRadios;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SearchBar(
              hintText: 'Buscar emisora (ej. Cooperativa, ADN, Futuro)',
              leading: const Icon(Icons.search),
              onSubmitted: (v) => setState(() {
                _query = v.trim();
                _future = _load();
              }),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                for (final (i, (label, _, _)) in _radioCats.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _query.isEmpty && _cat == i,
                      onSelected: (_) => setState(() {
                        _query = '';
                        _cat = i;
                        _future = _load();
                      }),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (favs.isNotEmpty) ...[
          const SliverToBoxAdapter(child: _Title('Tus radios')),
          SliverList.builder(
            itemCount: favs.length,
            itemBuilder: (_, i) => _RadioTile(favs[i], favs),
          ),
        ],
        SliverToBoxAdapter(
          child: _Title(_query.isNotEmpty ? 'Resultados' : _radioCats[_cat].$1),
        ),
        FutureBuilder<List<Track>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: SonoraLoader()),
                ),
              );
            }
            final list = snap.data ?? const <Track>[];
            if (list.isEmpty) {
              return SliverToBoxAdapter(
                child: EmptyState(
                  Icons.radio,
                  snap.hasError
                      ? 'No se pudo cargar. Revisá tu conexión.'
                      : 'Sin emisoras',
                ),
              );
            }
            return SliverList.builder(
              itemCount: list.length,
              itemBuilder: (_, i) => _RadioTile(list[i], list),
            );
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}

class _RadioTile extends StatelessWidget {
  const _RadioTile(this.t, this.list);
  final Track t;
  final List<Track> list;

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final p = watchPlayer(context);
    final fav = lib.isFavoriteRadio(t);
    return ListTile(
      selected: p.current == t,
      leading: _Logo(t.art, Icons.radio),
      title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: IconButton(
        tooltip: fav ? 'Quitar de tus radios' : 'Guardar en tus radios',
        icon: Icon(fav ? Icons.favorite : Icons.favorite_border),
        onPressed: () => lib.toggleFavoriteRadio(t),
      ),
      onTap: () => p.playList(list, start: list.indexOf(t)),
    );
  }
}

// ---------------- Podcasts ----------------

class _PodcastTab extends StatefulWidget {
  const _PodcastTab();

  @override
  State<_PodcastTab> createState() => _PodcastTabState();
}

class _PodcastTabState extends State<_PodcastTab> {
  String _query = '';
  late Future<List<Podcast>> _future = PodcastService.top();

  @override
  Widget build(BuildContext context) {
    final subs = context
        .watch<Library>()
        .podcastSubs
        .map(Podcast.fromJson)
        .toList();
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SearchBar(
              hintText: 'Buscar podcasts',
              leading: const Icon(Icons.search),
              onSubmitted: (v) => setState(() {
                _query = v.trim();
                _future = _query.isEmpty
                    ? PodcastService.top()
                    : PodcastService.search(_query);
              }),
            ),
          ),
        ),
        if (subs.isNotEmpty && _query.isEmpty) ...[
          const SliverToBoxAdapter(child: _Title('Tus suscripciones')),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 170,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: subs.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) => InkWell(
                  onTap: () => _openPodcast(context, subs[i], ('pod', 0, i)),
                  child: SizedBox(
                    width: 120,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CoverHero(
                          tag: ('pod', 0, i),
                          child: _Logo(subs[i].art, Icons.podcasts, size: 120),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subs[i].title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        SliverToBoxAdapter(
          child: _Title(_query.isEmpty ? 'Populares en Chile' : 'Resultados'),
        ),
        FutureBuilder<List<Podcast>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: SonoraLoader()),
                ),
              );
            }
            final list = snap.data ?? const <Podcast>[];
            if (list.isEmpty) {
              return SliverToBoxAdapter(
                child: EmptyState(
                  Icons.podcasts,
                  snap.hasError
                      ? 'No se pudo cargar. Revisá tu conexión.'
                      : 'Sin resultados',
                ),
              );
            }
            return SliverList.builder(
              itemCount: list.length,
              itemBuilder: (_, i) => ListTile(
                leading: CoverHero(
                  tag: ('pod', 1, i),
                  child: _Logo(list[i].art, Icons.podcasts),
                ),
                title: Text(
                  list[i].title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  list[i].author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => _openPodcast(context, list[i], ('pod', 1, i)),
              ),
            );
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}

void _openPodcast(BuildContext context, Podcast p, Object cover) =>
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => PodcastPage(p, cover: cover)));

class PodcastPage extends StatefulWidget {
  const PodcastPage(this.podcast, {super.key, this.cover});
  final Podcast podcast;

  /// La portada tocada, que viaja hasta esta página.
  final Object? cover;

  @override
  State<PodcastPage> createState() => _PodcastPageState();
}

class _PodcastPageState extends State<PodcastPage> {
  late final Future<List<Episode>> _future = PodcastService.episodes(
    widget.podcast,
  );

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final p = widget.podcast;
    final subscribed = lib.isSubscribed(p.feed);
    return Scaffold(
      appBar: AppBar(title: Text(p.title)),
      body: FutureBuilder<List<Episode>>(
        future: _future,
        builder: (context, snap) {
          final eps = snap.data ?? const <Episode>[];
          final tracks = [for (final e in eps) e.track];
          return ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CoverHero(
                      tag: widget.cover,
                      child: _Logo(p.art, Icons.podcasts, size: 110),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(p.author),
                          const SizedBox(height: 8),
                          FilledButton.tonalIcon(
                            onPressed: () => lib.toggleSubscription(p.toJson()),
                            icon: Icon(subscribed ? Icons.check : Icons.add),
                            label: Text(
                              subscribed ? 'Suscrito' : 'Suscribirme',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (snap.connectionState != ConnectionState.done)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: SonoraLoader()),
                )
              else if (eps.isEmpty)
                EmptyState(
                  Icons.podcasts,
                  snap.hasError
                      ? 'No se pudieron leer los episodios'
                      : 'Sin episodios',
                ),
              for (final (i, e) in eps.indexed)
                _EpisodeTile(
                  e,
                  () => context.read<PlayerController>().playList(
                    tracks,
                    start: i,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile(this.e, this.onTap);
  final Episode e;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lib = context.read<Library>();
    final t = e.track;
    final pos = lib.podcastPosition(t.id);
    final played = lib.podcastPlayed(t.id);
    final d = e.date;
    final meta = [
      if (d != null) '${d.day}/${d.month}/${d.year}',
      if (t.durationSec > 0) fmtDuration(t.duration),
      if (pos > 0) 'Vas en ${fmtDuration(Duration(seconds: pos))}',
      if (played) 'Escuchado',
    ].join(' · ');
    return ListTile(
      selected: watchPlayer(context).current == t,
      title: Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [meta, e.description].where((x) => x.isNotEmpty).join('\n'),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Icon(
        played
            ? Icons.check_circle
            : (pos > 0 ? Icons.play_circle : Icons.play_circle_outline),
      ),
      onTap: onTap,
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
  );
}

class _Logo extends StatelessWidget {
  const _Logo(this.url, this.icon, {this.size = 52});
  final String? url;
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: size * 0.5),
    );
    if (url == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image(
        image: CachedNetImage.of(url!),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}
