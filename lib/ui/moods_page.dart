import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';
import '../core/models.dart';
import '../core/music_source.dart';
import 'kit/components.dart';
import 'library_pages.dart' show TrackListPage;
import 'widgets.dart';

/// Explorar por momento y género con el catálogo curado de YouTube Music
/// (plan 2 · 07.22): categorías → listas → canciones.
void openMoods(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const MoodsPage()));

class MoodsPage extends StatelessWidget {
  const MoodsPage({super.key});

  @override
  Widget build(BuildContext context) => _Loader<List<MoodCategory>>(
    title: 'Momentos y géneros',
    load: () => context.read<MusicSource>().moods(),
    isEmpty: (l) => l.isEmpty,
    empty: 'No encontramos momentos ahora. Probá más tarde.',
    builder: (context, all) {
      final sections = <String, List<MoodCategory>>{};
      for (final m in all) {
        (sections[m.section] ??= []).add(m);
      }
      return CustomScrollView(
        slivers: [
          for (final e in sections.entries) ...[
            if (e.key.isNotEmpty)
              SliverToBoxAdapter(child: SectionHeader(e.key)),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 220,
                  mainAxisExtent: 64,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                ),
                itemCount: e.value.length,
                itemBuilder: (_, i) => _CategoryCard(e.value[i]),
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      );
    },
  );
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard(this.mood);
  final MoodCategory mood;

  @override
  Widget build(BuildContext context) => Pressable(
    child: Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => MoodPage(mood: mood))),
        child: Row(
          children: [
            Container(
              width: 6,
              color: mood.color == null
                  ? Theme.of(context).colorScheme.primary
                  : Color(mood.color!),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                mood.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    ),
  );
}

/// Listas de un momento o género.
class MoodPage extends StatelessWidget {
  const MoodPage({super.key, required this.mood});
  final MoodCategory mood;

  @override
  Widget build(BuildContext context) => _Loader<List<MoodPlaylist>>(
    title: mood.title,
    load: () => context.read<MusicSource>().moodPlaylists(mood.params),
    isEmpty: (l) => l.isEmpty,
    empty: 'No hay listas en «${mood.title}» por ahora.',
    builder: (context, lists) => GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 200,
        childAspectRatio: 0.72,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: lists.length,
      itemBuilder: (_, i) => _PlaylistCard(lists[i]),
    ),
  );
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard(this.list);
  final MoodPlaylist list;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => MoodPlaylistPage(list: list))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox.expand(
                  child: list.thumb == null
                      ? ColoredBox(
                          color: scheme.surfaceContainerHigh,
                          child: const Icon(Icons.queue_music, size: 48),
                        )
                      : Image(
                          image: CachedNetImage.of(list.thumb!),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => ColoredBox(
                            color: scheme.surfaceContainerHigh,
                            child: const Icon(Icons.queue_music, size: 48),
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              list.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              list.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// Canciones de una lista curada.
class MoodPlaylistPage extends StatelessWidget {
  const MoodPlaylistPage({super.key, required this.list});
  final MoodPlaylist list;

  @override
  Widget build(BuildContext context) => _Loader<List<Track>>(
    title: '',
    load: () => context.read<MusicSource>().playlistSongs(list.id, ''),
    isEmpty: (_) => false,
    empty: '',
    builder: (_, tracks) => TrackListPage(
      title: list.title,
      tracks: tracks,
      empty: 'Esta lista no tiene canciones disponibles.',
    ),
  );
}

/// Pantalla que carga algo de la red: espera, error con «Reintentar» y vacío.
class _Loader<T> extends StatefulWidget {
  const _Loader({
    required this.title,
    required this.load,
    required this.isEmpty,
    required this.empty,
    required this.builder,
  });
  final String title;
  final Future<T> Function() load;
  final bool Function(T) isEmpty;
  final String empty;
  final Widget Function(BuildContext, T) builder;

  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  late Future<T> _data = widget.load();

  void _retry() => setState(() => _data = widget.load());

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: FutureBuilder<T>(
      future: _data,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: SonoraLoader());
        }
        if (snap.hasError) {
          return EmptyState(
            Icons.wifi_off,
            'No pudimos cargar esto. Revisá la conexión.',
            actionLabel: 'Reintentar',
            onAction: _retry,
          );
        }
        final data = snap.data as T;
        return widget.isEmpty(data)
            ? EmptyState(
                Icons.library_music,
                widget.empty,
                actionLabel: 'Reintentar',
                onAction: _retry,
              )
            : widget.builder(context, data);
      },
    ),
  );
}
