part of '../home_page.dart';

// Acciones del Inicio: abrir listas, búsqueda, menú de canción y personalizar.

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
              'Arrastrá para ordenar. Desactivá las que no uses.',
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
