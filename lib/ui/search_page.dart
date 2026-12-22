import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';

import '../core/device_form.dart';
import '../core/library.dart';
import '../core/models.dart';
import '../core/music_source.dart';
import '../core/platform.dart';
import '../core/player_controller.dart';
import '../core/playlist_tools.dart' show artistMatches;
import 'album_page.dart' show AlbumRow;
import 'artist_page.dart';
import 'moods_page.dart';
import 'widgets.dart';
import 'kit/components.dart';
import 'kit/tv_keyboard.dart';
import 'player_skins.dart';

/// Géneros sugeridos cuando la búsqueda está vacía.
const searchGenres = <(String, IconData, Color)>[
  ('Rock nacional', Icons.electric_bolt, Color(0xFFE8115B)),
  ('Cumbia', Icons.celebration, Color(0xFFC25A00)),
  ('Pop latino', Icons.star_outline, Color(0xFFDC148C)),
  ('Reggaetón', Icons.local_fire_department_outlined, Color(0xFFBA5D07)),
  ('Folklore', Icons.landscape_outlined, Color(0xFF608108)),
  ('Tango', Icons.nightlife, Color(0xFF8D67AB)),
  ('Lo-fi para estudiar', Icons.menu_book_outlined, Color(0xFF477D95)),
  ('Electrónica', Icons.graphic_eq, Color(0xFF0D73EC)),
  ('Jazz', Icons.piano, Color(0xFF1E3264)),
  ('Clásica', Icons.music_note_outlined, Color(0xFF7D4B32)),
  ('Trap', Icons.mic_external_on_outlined, Color(0xFF503750)),
  ('Indie', Icons.headphones_outlined, Color(0xFF148A08)),
];

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.initialQuery, this.showBar = true});
  final String? initialQuery;
  final bool showBar;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  List<Track> _results = [];
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;

  /// Artista que coincide con la búsqueda (tarjeta arriba de las canciones).
  ArtistInfo? _artist;
  ArtistData? _artistData;
  int _artistToken = 0;

  Future<void> _findArtist(String q) async {
    final token = ++_artistToken;
    final src = context.read<MusicSource>();
    if (!src.artistsSupported) return;
    try {
      final found = await src.searchArtists(q);
      final a = found.where((x) => artistMatches(q, x.name)).firstOrNull;
      if (a == null || token != _artistToken || !mounted) return;
      setState(() => _artist = a);
      final d = await src.artist(a.id);
      if (token == _artistToken && mounted) setState(() => _artistData = d);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    final q = widget.initialQuery;
    if (q != null) {
      _ctrl.text = q;
      WidgetsBinding.instance.addPostFrameCallback((_) => _search(q));
    }
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) {
        _more();
      }
    });
  }

  /// Autocompletado y, en TV, resultados mientras se escribe (01.26).
  Timer? _typing;
  List<String> _suggestions = const [];
  int _searchToken = 0;
  bool _systemKeyboard = false;

  void _clearResults() {
    _results = [];
    _suggestions = const [];
    _artist = null;
    _artistData = null;
    _artistToken++;
    _searchToken++;
    _error = null;
    _loading = false;
  }

  void _onTyped(String text, {bool live = false}) {
    _typing?.cancel();
    final q = text.trim();
    setState(() {
      if (q.isEmpty) _clearResults();
    });
    if (q.length < 2) return;
    _typing = Timer(const Duration(milliseconds: 450), () async {
      if (live) unawaited(_search(q, live: true));
      final s = await context.read<MusicSource>().suggestions(q);
      if (mounted && _ctrl.text.trim() == q) {
        setState(() => _suggestions = s.take(6).toList());
      }
    });
  }

  Future<void> _search(String q, {bool live = false}) async {
    if (q.trim().isEmpty) return;
    _typing?.cancel();
    final token = ++_searchToken;
    setState(() {
      if (!live) _suggestions = const [];
      // Escribiendo en la TV, los resultados anteriores quedan a la vista.
      _loading = !live || _results.isEmpty;
      _error = null;
      _artist = null;
      _artistData = null;
    });
    _findArtist(q.trim());
    if (widget.showBar && !live) context.read<Library>().addSearch(q);
    try {
      final r = await context.read<MusicSource>().search(q.trim());
      if (mounted && token == _searchToken) setState(() => _results = r);
    } catch (e) {
      if (mounted && token == _searchToken) {
        setState(() => _error = 'Error de búsqueda: $e');
      }
    } finally {
      if (mounted && token == _searchToken) setState(() => _loading = false);
    }
  }

  Future<void> _more() async {
    if (_loadingMore || _loading || _results.isEmpty) return;
    _loadingMore = true;
    final token = _searchToken;
    try {
      final r = await context.read<MusicSource>().nextPage();
      // Cambió la búsqueda mientras cargaba: esta página ya no va.
      if (token != _searchToken) return;
      final fresh = r.where((t) => !_results.contains(t));
      if (mounted) setState(() => _results = [..._results, ...fresh]);
    } catch (_) {
    } finally {
      _loadingMore = false;
    }
  }

  @override
  void dispose() {
    _typing?.cancel();
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Dictado (plan 2 · 01.25): en TV, el micrófono del control.
  Future<void> _voice() async {
    const ch = MethodChannel('sonora/platform');
    try {
      final t = await ch.invokeMethod<String>('listen', {
        'prompt': '¿Qué querés escuchar?',
      });
      if (t == null || t.trim().isEmpty || !mounted) return;
      _ctrl.text = t.trim();
      setState(() {});
      await _search(_ctrl.text);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Este equipo no tiene dictado por voz')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final history = lib.history;
    final searches = widget.showBar ? lib.recentSearches : const <String>[];
    final showRecent = _results.isEmpty && !_loading && _error == null;
    final typed = _ctrl.text.trim();
    final local = widget.showBar && typed.length >= 2
        ? lib.searchLocal(typed, limit: 3)
        : const <Track>[];
    final list = showRecent ? history.take(30).toList() : _results;
    final artist = showRecent ? null : _artist;
    final d = _artistData;
    final Widget? header = artist == null
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ArtistCard(artist: artist),
              if (d != null) ...[
                AlbumRow(
                  title: 'Álbumes de ${artist.name}',
                  albums: [...d.albums, ...d.singles].take(12).toList(),
                ),
                if (d.related.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Text(
                      'Artistas parecidos',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  ArtistRow(artists: d.related),
                ],
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(
                  'Canciones',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          );

    final tvKeyboard =
        widget.showBar && DeviceInfo.form == DeviceForm.tv && !_systemKeyboard;

    final content = Column(
      children: [
        if (widget.showBar && !tvKeyboard)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: SearchBar(
              controller: _ctrl,
              hintText:
                  SkinLook.of(context)?.fx.hint ??
                  'Canciones, artistas, álbumes…',
              leading: const Icon(Icons.search),
              trailing: [
                if (_ctrl.text.isNotEmpty)
                  IconButton(
                    tooltip: 'Borrar búsqueda',
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() {
                      _typing?.cancel();
                      _ctrl.clear();
                      _clearResults();
                    }),
                  ),
                if (isAndroid && _ctrl.text.isEmpty)
                  IconButton(
                    tooltip: 'Buscar por voz',
                    icon: const Icon(Icons.mic_none),
                    onPressed: _voice,
                  ),
              ],
              onChanged: _onTyped,
              onSubmitted: _search,
            ),
          ),
        if (_suggestions.isNotEmpty && typed.isNotEmpty)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final s in _suggestions)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      avatar: const Icon(Icons.search, size: 18),
                      label: Text(s),
                      onPressed: () {
                        _ctrl.text = s;
                        _search(s);
                      },
                    ),
                  ),
              ],
            ),
          ),
        // Búsqueda vacía (plan 2 · 01.41): géneros para arrancar sin pensar.
        if (showRecent && widget.showBar && typed.isEmpty)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                if (!kIsWeb)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      avatar: const Icon(Icons.explore_outlined, size: 18),
                      label: const Text('Momentos y géneros'),
                      onPressed: () => openMoods(context),
                    ),
                  ),
                // Géneros que van con el estilo elegido.
                for (final g
                    in SkinLook.of(context)?.fx.genres ?? const <String>[])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(g),
                      onPressed: () {
                        _ctrl.text = g;
                        _search(g);
                      },
                    ),
                  ),
                // Fila de categorías con íconos y color propio (02.29).
                for (final (g, icon, color) in searchGenres)
                  if (!(SkinLook.of(context)?.fx.genres.contains(g) ?? false))
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        backgroundColor: color,
                        side: BorderSide.none,
                        avatar: Icon(icon, size: 18, color: Colors.white),
                        label: Text(
                          g,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () {
                          _ctrl.text = g;
                          _search(g);
                        },
                      ),
                    ),
              ],
            ),
          ),
        if (showRecent && searches.isNotEmpty)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final q in searches)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InputChip(
                      avatar: const Icon(Icons.history, size: 18),
                      label: Text(q),
                      onPressed: () {
                        _ctrl.text = q;
                        _search(q);
                      },
                      onDeleted: () => lib.removeSearch(q),
                      deleteButtonTooltipMessage: 'Quitar',
                    ),
                  ),
              ],
            ),
          ),
        if (showRecent && history.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Escuchado recientemente',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        if (local.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'En tu biblioteca',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          for (final (i, t) in local.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: TrackTile(
                track: t,
                onTap: () =>
                    context.read<PlayerController>().playList(local, start: i),
              ),
            ),
          const Divider(height: 16),
        ],
        Expanded(
          child: _loading
              ? const Center(child: SonoraLoader())
              : _error != null
              ? EmptyState(Icons.wifi_off, _error!)
              : list.isEmpty
              ? const EmptyState(
                  Icons.library_music,
                  'Buscá algo para escuchar',
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  itemCount: list.length + (header == null ? 0 : 1),
                  itemBuilder: (_, j) {
                    if (header != null && j == 0) return header;
                    final i = header == null ? j : j - 1;
                    return Stagger(
                      key: ValueKey('s-${list[i].id}'),
                      index: i,
                      child: TrackTile(
                        track: list[i],
                        onTap: () {
                          // Con el teclado de TV no hay "enviar": la búsqueda
                          // se recuerda al elegir un resultado.
                          if (tvKeyboard && typed.isNotEmpty) {
                            lib.addSearch(typed);
                          }
                          context.read<PlayerController>().playList(
                            list,
                            start: i,
                          );
                        },
                      ),
                    );
                  },
                ),
        ),
      ],
    );
    if (!tvKeyboard) return content;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 340,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
            child: TvKeyboard(
              controller: _ctrl,
              onChanged: (v) => _onTyped(v, live: true),
              onSubmitted: _search,
              onVoice: isAndroid ? _voice : null,
              onSystemKeyboard: () => setState(() => _systemKeyboard = true),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: content,
          ),
        ),
      ],
    );
  }
}
