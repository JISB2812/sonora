import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/library.dart';
import '../core/models.dart';
import '../core/music_source.dart';
import '../core/player_controller.dart';
import 'widgets.dart';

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

  Future<void> _search(String q) async {
    if (q.trim().isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    if (widget.showBar) context.read<Library>().addSearch(q);
    try {
      final r = await context.read<MusicSource>().search(q.trim());
      setState(() => _results = r);
    } catch (e) {
      setState(() => _error = 'Error de búsqueda: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _more() async {
    if (_loadingMore || _loading || _results.isEmpty) return;
    _loadingMore = true;
    try {
      final r = await context.read<MusicSource>().nextPage();
      final fresh = r.where((t) => !_results.contains(t));
      if (mounted) setState(() => _results = [..._results, ...fresh]);
    } catch (_) {
    } finally {
      _loadingMore = false;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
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

    return Column(
      children: [
        if (widget.showBar)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: SearchBar(
              controller: _ctrl,
              hintText: 'Canciones, artistas, álbumes…',
              leading: const Icon(Icons.search),
              trailing: [
                if (_ctrl.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() {
                      _ctrl.clear();
                      _results = [];
                    }),
                  ),
              ],
              onChanged: (_) => setState(() {}),
              onSubmitted: _search,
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
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? EmptyState(Icons.wifi_off, _error!)
              : list.isEmpty
              ? const EmptyState(
                  Icons.library_music,
                  'Busca algo para escuchar',
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  itemCount: list.length,
                  itemBuilder: (_, i) => Stagger(
                    key: ValueKey('s-${list[i].id}'),
                    index: i,
                    child: TrackTile(
                      track: list[i],
                      onTap: () => context.read<PlayerController>().playList(
                        list,
                        start: i,
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
