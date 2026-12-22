import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/library.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import '../core/playlist_tools.dart';
import 'playlists_page.dart' show pickPlaylist, pickStyle;
import 'player_skins.dart';
import 'widgets.dart';
import 'kit/undo.dart';

/// Lista de canciones editable (una lista propia o tus favoritos):
/// buscar, filtrar por artista, estilo, duración y fecha, ordenar,
/// seleccionar varias para quitar, mover, copiar o ponerles estilo,
/// y reordenar arrastrando.
class TrackListEditor extends StatefulWidget {
  const TrackListEditor({super.key, this.playlist, this.header});

  /// null = favoritos.
  final Playlist? playlist;
  final Widget? header;

  @override
  State<TrackListEditor> createState() => _TrackListEditorState();
}

class _TrackListEditorState extends State<TrackListEditor> {
  TrackFilter _f = const TrackFilter();
  final Set<String> _sel = {};
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final _topKey = GlobalKey();
  bool _selecting = false;

  Playlist? get _pl => widget.playlist;

  String get _screen => _pl == null ? 'favorites' : 'list:${_pl!.id}';

  @override
  void initState() {
    super.initState();
    // Se recuerda el orden elegido en esta pantalla (plan 2 · 01.36).
    final saved = context.read<Library>().viewPref(_screen);
    final s = TrackSort.values.where((e) => e.name == saved).firstOrNull;
    if (s != null) _f = _f.copyWith(sort: s);
  }

  void _setSort(TrackSort s) {
    setState(() => _f = _f.copyWith(sort: s));
    context.read<Library>().setViewPref(
      _screen,
      s == TrackSort.custom ? null : s.name,
    );
  }

  List<Track> _source(Library lib) => _pl?.tracks ?? lib.favorites;

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toggle(Track t) => setState(() {
    _sel.contains(t.id) ? _sel.remove(t.id) : _sel.add(t.id);
    if (_sel.isEmpty) _selecting = false;
  });

  void _endSelection() => setState(() {
    _sel.clear();
    _selecting = false;
  });

  /// Escuchas por canción, solo si el estilo las muestra. Se vuelven a
  /// contar cuando suena algo nuevo, no en cada redibujo.
  Map<String, int> _plays = const {};
  Object? _playsKey;

  Map<String, int> _playsFor(Library lib, SkinLook? look) {
    if (!const {
      RowTag.rango,
      RowTag.nivel,
      RowTag.puntos,
    }.contains(look?.fx.tag)) {
      return const {};
    }
    final key = (lib.current?.id, lib.totalPlays);
    if (key != _playsKey) {
      _playsKey = key;
      _plays = lib.playsByTrack();
    }
    return _plays;
  }

  List<Track> _selected(List<Track> all) => [
    for (final t in all)
      if (_sel.contains(t.id)) t,
  ];

  void _snack(String text, {VoidCallback? undo}) {
    final m = ScaffoldMessenger.of(context);
    if (undo != null) {
      Undo.push(text, undo, messenger: m);
      return;
    }
    m.hideCurrentSnackBar();
    m.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _remove(Library lib, List<Track> tracks) async {
    final ids = {for (final t in tracks) t.id};
    final pl = _pl;
    _endSelection();
    if (pl != null) {
      final removed = lib.removeTracksFrom(pl, ids);
      _snack(
        removed.length == 1
            ? 'Quitaste "${removed.first.$2.title}" de la lista'
            : 'Quitaste ${removed.length} canciones de la lista',
        undo: () => lib.restoreTracks(pl, removed),
      );
    } else {
      final removed = lib.removeFavorites(ids);
      _snack(
        removed.length == 1
            ? 'Quitada de favoritos'
            : 'Quitaste ${removed.length} canciones de favoritos',
        undo: () => lib.restoreFavorites(removed),
      );
    }
  }

  Future<void> _moveOrCopy(Library lib, List<Track> tracks, bool copy) async {
    final pl = _pl;
    final to = await pickPlaylist(
      context,
      title: copy ? 'Copiar a…' : 'Mover a…',
      exclude: pl,
    );
    if (to == null || !mounted) return;
    _endSelection();
    if (pl == null || copy) {
      final n = lib.addManyToPlaylist(to, tracks);
      _snack(
        n == tracks.length
            ? 'Copiaste $n a "${to.name}"'
            : 'Copiaste $n a "${to.name}" (${tracks.length - n} ya estaban)',
      );
    } else {
      final removed = [
        for (var i = 0; i < pl.tracks.length; i++)
          if (tracks.contains(pl.tracks[i])) (i, pl.tracks[i]),
      ];
      final before = List.of(to.tracks);
      lib.moveTracks(pl, to, tracks);
      _snack(
        'Moviste ${tracks.length} a "${to.name}"',
        undo: () {
          to.tracks
            ..clear()
            ..addAll(before);
          lib.restoreTracks(pl, removed);
        },
      );
    }
  }

  Future<void> _openFilters(List<Track> all, Library lib) async {
    final counts = <String, int>{};
    for (final t in all) {
      for (final a in TrackFilter.artistsOf(t)) {
        counts[a] = (counts[a] ?? 0) + 1;
      }
    }
    final artists = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    final styleCounts = <String, int>{};
    for (final t in all) {
      final s = lib.styleOf(t) ?? 'Sin estilo';
      styleCounts[s] = (styleCounts[s] ?? 0) + 1;
    }
    final styles = styleCounts.keys.toList()
      ..sort((a, b) => styleCounts[b]!.compareTo(styleCounts[a]!));
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void upd(TrackFilter f) {
            setState(() => _f = f);
            setSheet(() {});
          }

          Widget title(String t) => Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
            child: Text(t, style: Theme.of(ctx).textTheme.titleMedium),
          );
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.7,
            maxChildSize: 0.95,
            builder: (ctx, scroll) => ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Filtrar canciones',
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                    ),
                    TextButton(
                      onPressed: _f.count == 0
                          ? null
                          : () => upd(
                              TrackFilter(query: _f.query, sort: _f.sort),
                            ),
                      child: const Text('Quitar filtros'),
                    ),
                  ],
                ),
                title('Estilo'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in styles)
                      FilterChip(
                        label: Text('$s (${styleCounts[s]})'),
                        selected: _f.styles.contains(s),
                        onSelected: (v) => upd(
                          _f.copyWith(
                            styles: v
                                ? {..._f.styles, s}
                                : (_f.styles.toSet()..remove(s)),
                          ),
                        ),
                      ),
                  ],
                ),
                title('Artista'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final a in artists.take(40))
                      FilterChip(
                        label: Text('$a (${counts[a]})'),
                        selected: _f.artists.contains(a),
                        onSelected: (v) => upd(
                          _f.copyWith(
                            artists: v
                                ? {..._f.artists, a}
                                : (_f.artists.toSet()..remove(a)),
                          ),
                        ),
                      ),
                  ],
                ),
                title('Duración'),
                SegmentedButton<DurationFilter>(
                  segments: const [
                    ButtonSegment(
                      value: DurationFilter.any,
                      label: Text('Todas'),
                    ),
                    ButtonSegment(
                      value: DurationFilter.short,
                      label: Text('< 3 min'),
                    ),
                    ButtonSegment(
                      value: DurationFilter.medium,
                      label: Text('3–5 min'),
                    ),
                    ButtonSegment(
                      value: DurationFilter.long,
                      label: Text('> 5 min'),
                    ),
                  ],
                  selected: {_f.duration},
                  onSelectionChanged: (v) =>
                      upd(_f.copyWith(duration: v.first)),
                ),
                if (_pl != null) ...[
                  title('Agregadas'),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final (d, label) in [
                        (null, 'Cuando sea'),
                        (7, 'Última semana'),
                        (30, 'Último mes'),
                        (90, 'Últimos 3 meses'),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: _f.addedDays == d,
                          onSelected: (_) =>
                              upd(_f.copyWith(addedDays: () => d)),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                if (_pl != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Solo mis favoritas'),
                    value: _f.onlyFavorites,
                    onChanged: (v) => upd(_f.copyWith(onlyFavorites: v)),
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Que todavía no escuché'),
                  value: _f.notPlayed,
                  onChanged: (v) => upd(_f.copyWith(notPlayed: v)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static const _sortNames = {
    TrackSort.custom: 'Tu orden',
    TrackSort.recent: 'Agregadas hace poco',
    TrackSort.title: 'Título (A–Z)',
    TrackSort.artist: 'Artista (A–Z)',
    TrackSort.durationAsc: 'Más cortas primero',
    TrackSort.durationDesc: 'Más largas primero',
    TrackSort.plays: 'Más escuchadas',
  };

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final player = context.read<PlayerController>();
    final all = _source(lib);
    final pl = _pl;
    final plays = _f.notPlayed || _f.sort == TrackSort.plays
        ? lib.playsByTrack()
        : const <String, int>{};
    final shown = _f.apply(
      all,
      styleOf: lib.styleOf,
      addedAt: pl == null ? null : (t) => pl.added[t.id],
      favorites: {for (final t in lib.favorites) t.id},
      plays: plays,
    );
    // Se limpia lo seleccionado que ya no existe.
    _sel.removeWhere((id) => !all.any((t) => t.id == id));
    final canReorder =
        pl != null && _f.sort == TrackSort.custom && !_f.active && !_selecting;
    final scheme = Theme.of(context).colorScheme;

    final top = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?widget.header,
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: shown.isEmpty
                    ? null
                    : () => player.playList(List.of(shown)),
                icon: const Icon(Icons.play_arrow),
                label: Text(_f.active ? 'Reproducir filtradas' : 'Reproducir'),
              ),
              OutlinedButton.icon(
                onPressed: shown.isEmpty
                    ? null
                    : () => player.playList(List.of(shown)..shuffle()),
                icon: const Icon(Icons.shuffle),
                label: const Text('Aleatorio'),
              ),
              OutlinedButton.icon(
                onPressed: all.isEmpty
                    ? null
                    : () => setState(() => _selecting = !_selecting),
                icon: const Icon(Icons.checklist),
                label: Text(_selecting ? 'Listo' : 'Seleccionar'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _f = _f.copyWith(query: v)),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Buscar en esta lista',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _f.query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Borrar búsqueda',
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _search.clear();
                              setState(() => _f = _f.copyWith(query: ''));
                            },
                          ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Badge(
                isLabelVisible: _f.count > 0,
                label: Text('${_f.count}'),
                child: IconButton.filledTonal(
                  tooltip: 'Filtros',
                  icon: const Icon(Icons.filter_list),
                  onPressed: () => _openFilters(all, lib),
                ),
              ),
              PopupMenuButton<TrackSort>(
                tooltip: 'Ordenar',
                icon: const Icon(Icons.sort),
                initialValue: _f.sort,
                onSelected: _setSort,
                itemBuilder: (_) => [
                  for (final e in _sortNames.entries)
                    if (pl != null ||
                        (e.key != TrackSort.recent &&
                            e.key != TrackSort.custom))
                      PopupMenuItem(value: e.key, child: Text(e.value)),
                  if (pl == null)
                    const PopupMenuItem(
                      value: TrackSort.custom,
                      child: Text('Recientes primero'),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (_f.active || _f.sort != TrackSort.custom)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Text(
              [
                '${shown.length} de ${all.length} canciones',
                if (_f.sort != TrackSort.custom) _sortNames[_f.sort]!,
                if (pl != null && !canReorder && !_selecting)
                  'para arrastrar, quita filtros y orden',
              ].join(' · '),
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        const SizedBox(height: 4),
      ],
    );

    final tagPlays = _playsFor(lib, SkinLook.of(context));

    Widget tile(int i, Track t) {
      final sel = _selecting ? _sel.contains(t.id) : null;
      final style = lib.styleOf(t);
      return TrackTile(
        key: ValueKey('${pl?.id ?? 'fav'}-${t.id}'),
        track: t,
        selected: sel,
        subtitleExtra: style,
        index: i,
        plays: tagPlays[t.id] ?? 0,
        onLongPress: () => setState(() {
          _selecting = true;
          _sel.add(t.id);
        }),
        onTap: _selecting
            ? () => _toggle(t)
            : () => player.playList(List.of(shown), start: i),
      );
    }

    Widget dismissible(int i, Track t) => Dismissible(
      key: ValueKey('d-${pl?.id ?? 'fav'}-${t.id}'),
      direction: _selecting
          ? DismissDirection.none
          : DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: scheme.errorContainer,
        child: Icon(Icons.delete, color: scheme.onErrorContainer),
      ),
      onDismissed: (_) => _remove(lib, [t]),
      child: tile(i, t),
    );

    final alpha =
        shown.length >= 30 &&
            !_selecting &&
            (_f.sort == TrackSort.title || _f.sort == TrackSort.artist)
        ? alphaIndex([
            for (final t in shown)
              _f.sort == TrackSort.title ? t.title : t.artist,
          ])
        : null;
    final Widget list;
    if (all.isEmpty) {
      list = ListView(
        children: [
          top,
          SizedBox(
            height: 280,
            child: EmptyState(
              pl == null ? Icons.favorite_outline : Icons.queue_music,
              pl == null ? 'Tocá ♥ en una canción para guardarla aquí.' : 'Lista vacía. Añadí canciones desde el menú ⋮ de cualquier canción.',
              actionLabel: 'Buscar música',
              onAction: () => EmptyState.goSearch(context),
            ),
          ),
        ],
      );
    } else if (canReorder) {
      list = ReorderableListView.builder(
        header: top,
        padding: const EdgeInsets.only(bottom: 96),
        itemCount: shown.length,
        onReorder: (a, b) => lib.reorderPlaylist(pl, a, b),
        itemBuilder: (_, i) => KeyedSubtree(
          key: ValueKey('r-${shown[i].id}'),
          child: dismissible(i, shown[i]),
        ),
      );
    } else if (alpha != null) {
      // Orden alfabético en listas largas: filas de alto fijo para poder
      // saltar a una letra exacta.
      list = CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(
            child: KeyedSubtree(key: _topKey, child: top),
          ),
          // Lugar para la barra de letras: no tapa el menú ⋮ de cada fila.
          SliverPadding(
            padding: const EdgeInsets.only(right: 28),
            sliver: SliverPrototypeExtentList(
              prototypeItem: tile(0, shown[0]),
              delegate: SliverChildBuilderDelegate(
                (_, i) => dismissible(i, shown[i]),
                childCount: shown.length,
              ),
            ),
          ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 96)),
        ],
      );
    } else {
      list = ListView.builder(
        padding: const EdgeInsets.only(bottom: 96),
        itemCount: shown.length + 1,
        itemBuilder: (_, i) => i == 0 ? top : dismissible(i - 1, shown[i - 1]),
      );
    }

    final picked = _selected(all);
    return Stack(
      children: [
        Positioned.fill(child: list),
        if (alpha != null)
          Positioned(
            right: 0,
            top: 8,
            bottom: 96,
            child: AlphaBar(
              letters: alpha,
              onLetter: (i) {
                final head =
                    (_topKey.currentContext?.findRenderObject() as RenderBox?)
                        ?.size
                        .height ??
                    0;
                final row = shown.isEmpty || !_scroll.hasClients
                    ? 0.0
                    : (_scroll.position.maxScrollExtent +
                              _scroll.position.viewportDimension -
                              head -
                              96) /
                          shown.length;
                _scroll.jumpTo(
                  (head + row * i).clamp(0.0, _scroll.position.maxScrollExtent),
                );
              },
            ),
          ),
        if (_selecting)
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(20),
              color: scheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Cancelar',
                          icon: const Icon(Icons.close),
                          onPressed: _endSelection,
                        ),
                        Expanded(
                          child: Text(
                            picked.isEmpty
                                ? 'Tocá canciones para elegirlas'
                                : '${picked.length} seleccionadas',
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            final allShown = shown.every(
                              (t) => _sel.contains(t.id),
                            );
                            allShown
                                ? _sel.removeAll(shown.map((t) => t.id))
                                : _sel.addAll(shown.map((t) => t.id));
                          }),
                          child: Text(
                            shown.every((t) => _sel.contains(t.id))
                                ? 'Ninguna'
                                : 'Todas',
                          ),
                        ),
                      ],
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _Act(
                            Icons.delete_outline,
                            'Quitar',
                            picked.isEmpty ? null : () => _remove(lib, picked),
                          ),
                          if (pl != null)
                            _Act(
                              Icons.drive_file_move_outline,
                              'Mover a…',
                              picked.isEmpty
                                  ? null
                                  : () => _moveOrCopy(lib, picked, false),
                            ),
                          _Act(
                            Icons.copy_all,
                            'Copiar a…',
                            picked.isEmpty
                                ? null
                                : () => _moveOrCopy(lib, picked, true),
                          ),
                          _Act(
                            Icons.queue_music,
                            'A la cola',
                            picked.isEmpty
                                ? null
                                : () {
                                    for (final t in picked) {
                                      player.addToQueue(t);
                                    }
                                    _endSelection();
                                    _snack(
                                      'Añadiste ${picked.length} a la cola',
                                    );
                                  },
                          ),
                          _Act(
                            Icons.style_outlined,
                            'Estilo',
                            picked.isEmpty
                                ? null
                                : () async {
                                    await pickStyle(context, picked);
                                    _endSelection();
                                  },
                          ),
                          _Act(
                            Icons.play_arrow,
                            'Reproducir',
                            picked.isEmpty
                                ? null
                                : () {
                                    player.playList(picked);
                                    _endSelection();
                                  },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Act extends StatelessWidget {
  const _Act(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon),
      label: Text(label),
    ),
  );
}

/// Barra de letras al costado (plan 2 · 01.45): tocar o arrastrar salta a
/// la primera canción con esa inicial.
class AlphaBar extends StatelessWidget {
  const AlphaBar({super.key, required this.letters, required this.onLetter});
  final Map<String, int> letters;
  final void Function(int index) onLetter;

  @override
  Widget build(BuildContext context) {
    final keys = letters.keys.toList()
      ..sort(
        (a, b) => a == '#'
            ? 1
            : b == '#'
            ? -1
            : a.compareTo(b),
      );
    void pick(double y, double h) {
      if (keys.isEmpty || h <= 0) return;
      final i = (y / h * keys.length).floor().clamp(0, keys.length - 1);
      onLetter(letters[keys[i]]!);
    }

    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Índice alfabético',
      child: LayoutBuilder(
        builder: (context, c) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => pick(d.localPosition.dy, c.maxHeight),
          onVerticalDragUpdate: (d) => pick(d.localPosition.dy, c.maxHeight),
          child: SizedBox(
            width: 28,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final k in keys)
                  Flexible(
                    child: FittedBox(
                      child: Text(
                        k,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: scheme.primary,
                        ),
                      ),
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
