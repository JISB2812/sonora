import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'net_retry.dart';
import 'models.dart';

/// Cliente mínimo de YouTube Music (innertube WEB_REMIX):
/// búsqueda de canciones con paginación y radio (lista "next").
class YtMusic {
  /// Caché de páginas (06.24): la conecta Library con la tabla `cache`.
  static (String, bool)? Function(String key)? cacheGet;
  static void Function(String key, String json, Duration ttl)? cachePut;
  static const pageTtl = Duration(hours: 12);

  /// browse con caché: fresca → sin red; vencida → red y, si falla, la vieja.
  Future<Map<String, dynamic>> _browseCached(
    String browseId, [
    String? params,
  ]) async {
    final key = 'ytm:browse:$browseId${params == null ? '' : ':$params'}';
    final hit = cacheGet?.call(key);
    if (hit != null && !hit.$2) {
      return jsonDecode(hit.$1) as Map<String, dynamic>;
    }
    try {
      final data = await _post('browse', {
        'browseId': browseId,
        'params': ?params,
      });
      cachePut?.call(key, jsonEncode(data), pageTtl);
      return data;
    } catch (_) {
      if (hit != null) return jsonDecode(hit.$1) as Map<String, dynamic>;
      rethrow;
    }
  }

  static final _base = Uri.parse('https://music.youtube.com/youtubei/v1/');
  static const _songsFilter = 'EgWKAQIIAWoMEA4QChADEAQQCRAF';
  static const _albumsFilter = 'EgWKAQIYAWoMEA4QChADEAQQCRAF';
  static const _artistsFilter = 'EgWKAQIgAWoMEA4QChADEAQQCRAF';
  static const _ua =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36';

  final http.Client _http = http.Client();
  final Map<String, String?> _continuation = {};

  Map<String, dynamic> get _context => {
    'client': {
      'clientName': 'WEB_REMIX',
      'clientVersion': '1.20251210.01.00',
      'hl': 'es',
      'gl': 'US',
    },
  };

  Future<Map<String, dynamic>> _post(
    String endpoint,
    Map<String, dynamic> body, [
    Map<String, String>? query,
  ]) async {
    final res = await NetRetry.run(() async {
      final r = await _http
          .post(
            _base
                .resolve(endpoint)
                .replace(queryParameters: {'prettyPrint': 'false', ...?query}),
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': _ua,
              'Origin': 'https://music.youtube.com',
              'Referer': 'https://music.youtube.com/',
            },
            body: jsonEncode({'context': _context, ...body}),
          )
          .timeout(Timeouts.resolve);
      if (r.statusCode == 429 || r.statusCode >= 500) {
        throw RetryableStatus(r.statusCode);
      }
      return r;
    });
    if (res.statusCode != 200) throw Exception('YTM HTTP ${res.statusCode}');
    // Las respuestas de YouTube Music pesan cientos de KB: se decodifican
    // en otro isolate para no trabar la interfaz.
    return compute(_decodeJson, res.bodyBytes);
  }

  /// Datos básicos de una canción por su id (para enlaces compartidos).
  Future<Track?> track(String videoId) async {
    final data = await _post('player', {'videoId': videoId});
    final v = data['videoDetails'];
    if (v is! Map || v['title'] == null) return null;
    return Track(
      id: videoId,
      title: v['title'] as String,
      artist: ((v['author'] ?? '') as String).replaceAll(
        RegExp(r'\s*-\s*Topic$'),
        '',
      ),
      durationSec: int.tryParse('${v['lengthSeconds'] ?? ''}') ?? 0,
    );
  }

  final Map<String, double?> _loudness = {};
  final Map<String, Future<Map<String, dynamic>>> _players = {};

  /// Respuesta 'player' de un video, compartida entre volumen y capítulos.
  Future<Map<String, dynamic>> _player(String videoId) {
    if (_players.length > 40) _players.remove(_players.keys.first);
    return _players[videoId] ??= _post('player', {'videoId': videoId})
        .catchError((Object e) {
          _players.remove(videoId);
          throw e;
        });
  }

  final Map<String, String> _desc = {};

  /// Descripción del video (de ahí salen los capítulos). '' si no hay.
  /// YouTube Music no la manda: se pide con el cliente WEB de YouTube.
  Future<String> description(String videoId) async {
    final c = _desc[videoId];
    if (c != null) return c;
    final r = await _http
        .post(
          Uri.parse(
            'https://www.youtube.com/youtubei/v1/player?prettyPrint=false',
          ),
          headers: {
            'Content-Type': 'application/json',
            'User-Agent': _ua,
            'Origin': 'https://www.youtube.com',
          },
          body: jsonEncode({
            'context': {
              'client': {
                'clientName': 'WEB',
                'clientVersion': '2.20251210.01.00',
                'hl': 'es',
              },
            },
            'videoId': videoId,
          }),
        )
        .timeout(Timeouts.resolve);
    if (r.statusCode != 200) throw Exception('YT HTTP ${r.statusCode}');
    final data = await compute(_decodeJson, r.bodyBytes);
    final d = '${_dig(data, ['videoDetails', 'shortDescription']) ?? ''}';
    if (_desc.length > 60) _desc.remove(_desc.keys.first);
    return _desc[videoId] = d;
  }

  /// Volumen relativo de la canción según YouTube (dB respecto de -14 LUFS),
  /// para la normalización. Null si no se pudo obtener.
  Future<double?> loudness(String videoId) async {
    if (_loudness.containsKey(videoId)) return _loudness[videoId];
    double? v;
    try {
      final data = await _player(videoId);
      final cfg = _dig(data, ['playerConfig', 'audioConfig']);
      if (cfg is Map) {
        v = ((cfg['loudnessDb'] ?? cfg['perceptualLoudnessDb']) as num?)
            ?.toDouble();
      }
    } catch (_) {}
    _loudness[videoId] = v;
    return v;
  }

  /// Canciones para [query]. Con [more] devuelve la página siguiente.
  Future<List<Track>> search(String query, {bool more = false}) async {
    Map<String, dynamic> shelf;
    if (!more) {
      final data = await _post('search', {
        'query': query,
        'params': _songsFilter,
      });
      shelf = _findShelf(data) ?? const {};
    } else {
      final token = _continuation[query];
      if (token == null) return [];
      final data = await _post(
        'search',
        {'continuation': token},
        {'ctoken': token, 'continuation': token, 'type': 'next'},
      );
      shelf =
          _dig(data, ['continuationContents', 'musicShelfContinuation'])
              as Map<String, dynamic>? ??
          const {};
    }
    _continuation[query] = _dig(shelf, [
      'continuations',
      0,
      'nextContinuationData',
      'continuation',
    ]) as String?;
    final items = (shelf['contents'] as List?) ?? const [];
    return items
        .map(
          (e) =>
              _songFromListItem(_dig(e, ['musicResponsiveListItemRenderer'])),
        )
        .whereType<Track>()
        .toList();
  }

  /// Radio de YouTube Music a partir de una canción.
  Future<List<Track>> radio(String videoId) async {
    final data = await _post('next', {
      'videoId': videoId,
      'playlistId': 'RDAMVM$videoId',
      'isAudioOnly': true,
      'enablePersistentPlaylistPanel': true,
    });
    final tabs =
        _dig(data, [
          'contents',
          'singleColumnMusicWatchNextResultsRenderer',
          'tabbedRenderer',
          'watchNextTabbedResultsRenderer',
          'tabs',
        ]) as List? ??
        const [];
    if (tabs.isEmpty) return [];
    final items =
        _dig(tabs.first, [
          'tabRenderer',
          'content',
          'musicQueueRenderer',
          'content',
          'playlistPanelRenderer',
          'contents',
        ]) as List? ??
        const [];
    final out = <Track>[];
    for (final e in items) {
      final r = _dig(e, ['playlistPanelVideoRenderer']);
      if (r is! Map) continue;
      final id = r['videoId'];
      if (id is! String || id == videoId) continue;
      final byline = _runs(r['longBylineText'] ?? r['shortBylineText']);
      out.add(
        Track(
          id: id,
          title: _runs(r['title']).map((x) => x.text).join(),
          artist: _beforeDot(byline),
          durationSec: _parseDuration(
            _runs(r['lengthText']).map((x) => x.text).join(),
          ),
        ),
      );
    }
    return out;
  }

  /// Álbumes para [query] (p. ej. el nombre de un artista).
  Future<List<Album>> searchAlbums(String query) async {
    final data = await _post('search', {
      'query': query,
      'params': _albumsFilter,
    });
    return parseAlbumResults(data);
  }

  /// Resultados de búsqueda de álbumes (público para pruebas).
  static List<Album> parseAlbumResults(Map<String, dynamic> data) {
    final shelf = _findShelfIn(data) ?? const {};
    final out = <Album>[];
    for (final e in (shelf['contents'] as List?) ?? const []) {
      final r = _dig(e, ['musicResponsiveListItemRenderer']);
      if (r is! Map) continue;
      final id = _dig(r, ['navigationEndpoint', 'browseEndpoint', 'browseId']);
      if (id is! String || !id.startsWith('MPRE')) continue;
      final cols = (r['flexColumns'] as List?) ?? const [];
      List<_Run> col(int i) => i < cols.length
          ? _runs(
              _dig(cols[i], [
                'musicResponsiveListItemFlexColumnRenderer',
                'text',
              ]),
            )
          : const [];
      // "Álbum • Artista • 2020" (el tipo y el año pueden faltar).
      final parts = col(1)
          .map((x) => x.text.trim())
          .where((x) => x.isNotEmpty && x != '•')
          .toList();
      final year = parts.where((x) => RegExp(r'^\d{4}$').hasMatch(x));
      final names = parts
          .where((x) => !RegExp(r'^\d{4}$').hasMatch(x))
          .toList();
      out.add(
        Album(
          id: id,
          title: col(0).map((x) => x.text).join(),
          artist: names.length > 1
              ? names.sublist(1).join(', ')
              : (names.firstOrNull ?? ''),
          year: year.firstOrNull,
          thumb: _thumb(r['thumbnail']),
        ),
      );
    }
    return out;
  }

  /// Canciones de un álbum en orden, con sus datos.
  Future<(Album, List<Track>)> album(String browseId) async {
    final data = await _browseCached(browseId);
    return parseAlbum(browseId, data);
  }

  /// Página de álbum (público para pruebas).
  static (Album, List<Track>) parseAlbum(
    String browseId,
    Map<String, dynamic> data,
  ) {
    final two = _dig(data, ['contents', 'twoColumnBrowseResultsRenderer']);
    final header =
        _dig(two, [
          'tabs',
          0,
          'tabRenderer',
          'content',
          'sectionListRenderer',
          'contents',
          0,
          'musicResponsiveHeaderRenderer',
        ]) ??
        _dig(data, ['header', 'musicDetailHeaderRenderer']);
    final title = _runs(_dig(header, ['title'])).map((x) => x.text).join();
    final artist = _runs(_dig(header, ['straplineTextOne']))
        .map((x) => x.text)
        .join();
    final sub = _runs(_dig(header, ['subtitle'])).map((x) => x.text).toList();
    final year = sub
        .map((x) => x.trim())
        .where((x) => RegExp(r'^\d{4}$').hasMatch(x))
        .firstOrNull;
    final a = Album(
      id: browseId,
      title: title,
      artist: artist,
      year: year,
      thumb:
          _thumb(_dig(header, ['thumbnail'])) ??
          _thumb(_dig(header, ['thumbnail', 'croppedSquareThumbnailRenderer'])),
    );
    final shelf =
        _dig(two, [
          'secondaryContents',
          'sectionListRenderer',
          'contents',
          0,
          'musicShelfRenderer',
        ]) ??
        _dig(data, [
          'contents',
          'singleColumnBrowseResultsRenderer',
          'tabs',
          0,
          'tabRenderer',
          'content',
          'sectionListRenderer',
          'contents',
          0,
          'musicShelfRenderer',
        ]);
    final tracks = <Track>[];
    for (final e in (_dig(shelf, ['contents']) as List?) ?? const []) {
      final t = _songFromListItemStatic(
        _dig(e, ['musicResponsiveListItemRenderer']),
      );
      if (t == null) continue;
      // En los álbumes la fila suele no traer el artista: va el del álbum.
      tracks.add(
        t.artist.isEmpty || RegExp(r'^[\d.,]+ ').hasMatch(t.artist)
            ? Track(
                id: t.id,
                title: t.title,
                artist: artist,
                durationSec: t.durationSec,
              )
            : t,
      );
    }
    return (a, tracks);
  }

  // --- Artistas ---

  /// Busca artistas por nombre.
  Future<List<ArtistInfo>> searchArtists(String query) async {
    final data = await _post('search', {
      'query': query,
      'params': _artistsFilter,
    });
    return parseArtistResults(data);
  }

  /// Resultados de búsqueda de artistas (público para pruebas).
  static List<ArtistInfo> parseArtistResults(Map<String, dynamic> data) {
    final out = <ArtistInfo>[];
    final seen = <String>{};
    for (final r in _all(data, 'musicResponsiveListItemRenderer')) {
      final id = _dig(r, ['navigationEndpoint', 'browseEndpoint', 'browseId']);
      if (id is! String || !id.startsWith('UC') || !seen.add(id)) continue;
      final cols = (r['flexColumns'] as List?) ?? const [];
      String col(int i) => i < cols.length
          ? _runs(
              _dig(cols[i], [
                'musicResponsiveListItemFlexColumnRenderer',
                'text',
              ]),
            ).map((x) => x.text).join()
          : '';
      final name = col(0).trim();
      if (name.isEmpty) continue;
      out.add(
        ArtistInfo(
          id: id,
          name: name,
          thumb: _thumb(r['thumbnail']),
          subtitle: col(1).trim(),
        ),
      );
    }
    return out;
  }

  /// Página completa de un artista.
  Future<ArtistData> artist(String browseId) async {
    final data = await _browseCached(browseId);
    return parseArtist(browseId, data);
  }

  /// Página de artista (público para pruebas). Se recorre todo el árbol y se
  /// clasifica por el tipo de enlace, así resiste cambios de estructura.
  static ArtistData parseArtist(String browseId, Map<String, dynamic> data) {
    final header =
        _dig(data, ['header', 'musicImmersiveHeaderRenderer']) ??
        _dig(data, ['header', 'musicVisualHeaderRenderer']) ??
        _dig(data, ['header', 'musicHeaderRenderer']) ??
        _all(data['header'], 'musicImmersiveHeaderRenderer').firstOrNull;
    final name = _runs(_dig(header, ['title'])).map((x) => x.text).join();
    final desc = _runs(_dig(header, ['description'])).map((x) => x.text).join();
    final info = ArtistInfo(
      id: browseId,
      name: name,
      thumb:
          _thumb(_dig(header, ['thumbnail'])) ??
          _thumb(_dig(header, ['foregroundThumbnail'])),
    );
    final contents = _dig(data, ['contents']);
    // Canciones populares: el primer musicShelfRenderer.
    final shelf = _all(contents, 'musicShelfRenderer').firstOrNull;
    final songs = <Track>[];
    for (final r in _all(shelf, 'musicResponsiveListItemRenderer')) {
      final t = _songFromListItemStatic(r);
      if (t == null || songs.any((x) => x.id == t.id)) continue;
      songs.add(
        t.artist.isEmpty
            ? Track(
                id: t.id,
                title: t.title,
                artist: name,
                durationSec: t.durationSec,
              )
            : t,
      );
    }
    String? songsId;
    for (final b in _all(shelf, 'browseEndpoint')) {
      final id = b['browseId'];
      if (id is String && id.startsWith('VL')) {
        songsId = id;
        break;
      }
    }
    final albums = <Album>[], singles = <Album>[];
    final related = <ArtistInfo>[];
    final seen = <String>{};
    for (final c in _all(contents, 'musicCarouselShelfRenderer')) {
      final title = _runs(
        _dig(c, ['header', 'musicCarouselShelfBasicHeaderRenderer', 'title']),
      ).map((x) => x.text).join().toLowerCase();
      final singleShelf =
          title.contains('sencillo') ||
          title.contains('single') ||
          RegExp(r'\bep\b').hasMatch(title);
      for (final r in _all(c, 'musicTwoRowItemRenderer')) {
        final id = _dig(r, [
          'navigationEndpoint',
          'browseEndpoint',
          'browseId',
        ]);
        if (id is! String || id == browseId || !seen.add(id)) continue;
        final t = _runs(_dig(r, ['title'])).map((x) => x.text).join();
        final sub = _runs(_dig(r, ['subtitle']))
            .map((x) => x.text.trim())
            .where((x) => x.isNotEmpty && x != '•');
        final thumb = _thumb(_dig(r, ['thumbnailRenderer']));
        if (id.startsWith('MPRE')) {
          final year = sub
              .where((x) => RegExp(r'^\d{4}$').hasMatch(x))
              .firstOrNull;
          final kind = sub.firstOrNull?.toLowerCase() ?? '';
          final a = Album(
            id: id,
            title: t,
            artist: name,
            year: year,
            thumb: thumb,
          );
          final isSingle =
              singleShelf ||
              kind.startsWith('sencillo') ||
              kind.startsWith('single') ||
              kind == 'ep';
          (isSingle ? singles : albums).add(a);
        } else if (id.startsWith('UC')) {
          related.add(
            ArtistInfo(
              id: id,
              name: t,
              thumb: thumb,
              subtitle: sub.join(' · '),
            ),
          );
        }
      }
    }
    return ArtistData(
      info: info,
      songs: songs,
      albums: albums,
      singles: singles,
      related: related,
      songsBrowseId: songsId,
      description: desc.isEmpty ? null : desc,
    );
  }

  /// Todas las canciones de una lista (p. ej. "Canciones" del artista).
  Future<List<Track>> playlistSongs(String browseId, String artist) async =>
      songsOf(await _post('browse', {'browseId': browseId}), artist);

  /// Canciones de una respuesta `browse` de lista; sin artista usa [artist].
  static List<Track> songsOf(Map<String, dynamic> data, String artist) {
    final out = <Track>[];
    for (final r in _all(data['contents'], 'musicResponsiveListItemRenderer')) {
      final t = _songFromListItemStatic(r);
      if (t == null || out.any((x) => x.id == t.id)) continue;
      out.add(
        t.artist.isEmpty
            ? Track(
                id: t.id,
                title: t.title,
                artist: artist,
                durationSec: t.durationSec,
              )
            : t,
      );
    }
    return out;
  }

  /// Lista pública de YouTube / YouTube Music por su id (`PL…`, `OLAK…`):
  /// nombre y canciones (plan 2 · 07.29, importar sin cuenta).
  Future<(String, List<Track>)> playlist(String listId) async {
    final data = await _post('browse', {'browseId': 'VL$listId'});
    return (playlistTitle(data) ?? 'Lista de YouTube Music', songsOf(data, ''));
  }

  /// Título de una lista en la respuesta de `browse` (cabecera nueva o vieja).
  static String? playlistTitle(Map<String, dynamic> data) {
    for (final k in const [
      'musicResponsiveHeaderRenderer',
      'musicDetailHeaderRenderer',
      'musicEditablePlaylistDetailHeaderRenderer',
    ]) {
      for (final h in _all(data, k)) {
        final runs = (h['title'] as Map?)?['runs'] as List?;
        final t = runs?.map((r) => (r as Map)['text'] ?? '').join().trim();
        if (t != null && t.isNotEmpty) return t;
      }
    }
    return null;
  }

  /// Autocompletado de la búsqueda (plan 2 · 01.26).
  Future<List<String>> suggestions(String input) async => parseSuggestions(
    await _post('music/get_search_suggestions', {'input': input}),
  );

  static List<String> parseSuggestions(Map<String, dynamic> data) => {
    for (final r in _all(data['contents'], 'searchSuggestionRenderer'))
      _runs(r['suggestion']).map((x) => x.text).join().trim(),
  }.where((s) => s.isNotEmpty).toList();

  /// Momentos y géneros de YouTube Music (plan 2 · 07.22).
  Future<List<MoodCategory>> moods() async =>
      parseMoods(await _browseCached('FEmusic_moods_and_genres'));

  static List<MoodCategory> parseMoods(Map<String, dynamic> data) {
    final out = <MoodCategory>[];
    for (final g in _all(data['contents'], 'gridRenderer')) {
      final section = _runs(_dig(g, ['header', 'gridHeaderRenderer', 'title']))
          .map((x) => x.text)
          .join();
      for (final b in _all(g['items'], 'musicNavigationButtonRenderer')) {
        final title = _runs(b['buttonText']).map((x) => x.text).join().trim();
        final params = _dig(b, ['clickCommand', 'browseEndpoint', 'params']);
        if (title.isEmpty || params is! String) continue;
        if (out.any((m) => m.params == params)) continue;
        final color = _dig(b, ['solid', 'leftStripeColor']);
        out.add(
          MoodCategory(
            title: title,
            params: params,
            section: section,
            color: color is num ? color.toInt() : null,
          ),
        );
      }
    }
    return out;
  }

  /// Listas curadas de un momento o género.
  Future<List<MoodPlaylist>> moodPlaylists(String params) async =>
      parseMoodPlaylists(
        await _browseCached('FEmusic_moods_and_genres_category', params),
      );

  static List<MoodPlaylist> parseMoodPlaylists(Map<String, dynamic> data) {
    final out = <MoodPlaylist>[];
    for (final r in _all(data['contents'], 'musicTwoRowItemRenderer')) {
      final id = _dig(r, ['navigationEndpoint', 'browseEndpoint', 'browseId']);
      if (id is! String || !id.startsWith('VL')) continue;
      if (out.any((x) => x.id == id)) continue;
      final title = _runs(r['title']).map((x) => x.text).join().trim();
      if (title.isEmpty) continue;
      out.add(
        MoodPlaylist(
          id: id,
          title: title,
          subtitle: _runs(r['subtitle']).map((x) => x.text).join().trim(),
          thumb: _thumb(r['thumbnailRenderer']),
        ),
      );
    }
    return out;
  }

  /// Letra (sin tiempos) de YouTube Music, o null si no tiene (07.23).
  Future<String?> lyrics(String videoId) async {
    final id = lyricsId(await _post('next', {'videoId': videoId}));
    if (id == null) return null;
    return parseLyrics(await _post('browse', {'browseId': id}));
  }

  /// Pestaña «Letra» de la respuesta `next`.
  static String? lyricsId(Map<String, dynamic> next) {
    for (final b in _all(next['contents'], 'browseEndpoint')) {
      final id = b['browseId'];
      if (id is String && id.startsWith('MPLY')) return id;
    }
    return null;
  }

  static String? parseLyrics(Map<String, dynamic> data) {
    for (final r in _all(data['contents'], 'musicDescriptionShelfRenderer')) {
      final t = _runs(r['description']).map((x) => x.text).join().trim();
      if (t.isNotEmpty) return t.replaceAll('\r\n', '\n');
    }
    return null;
  }

  /// Todos los nodos con la clave [key] (búsqueda en profundidad, en orden).
  static List<Map<String, dynamic>> _all(dynamic node, String key) {
    final out = <Map<String, dynamic>>[];
    void walk(dynamic o) {
      if (o is Map) {
        final hit = o[key];
        if (hit is Map<String, dynamic>) {
          out.add(hit);
        }
        for (final v in o.values) {
          walk(v);
        }
      } else if (o is List) {
        for (final v in o) {
          walk(v);
        }
      }
    }

    walk(node);
    return out;
  }

  /// URL de la miniatura más grande.
  static String? _thumb(dynamic node) {
    final list =
        _dig(node, ['musicThumbnailRenderer', 'thumbnail', 'thumbnails']) ??
        _dig(node, ['thumbnails']);
    if (list is! List || list.isEmpty) return null;
    final u = _dig(list.last, ['url']);
    return u is String ? u : null;
  }

  Map<String, dynamic>? _findShelf(Map<String, dynamic> data) =>
      _findShelfIn(data);

  static Map<String, dynamic>? _findShelfIn(Map<String, dynamic> data) {
    final tabs =
        _dig(data, ['contents', 'tabbedSearchResultsRenderer', 'tabs'])
            as List? ??
        const [];
    for (final tab in tabs) {
      final sections =
          _dig(tab, [
            'tabRenderer',
            'content',
            'sectionListRenderer',
            'contents',
          ]) as List? ??
          const [];
      for (final s in sections) {
        final shelf = _dig(s, ['musicShelfRenderer']);
        if (shelf is Map<String, dynamic>) return shelf;
      }
    }
    return null;
  }

  Track? _songFromListItem(dynamic r) => _songFromListItemStatic(r);

  static Track? _songFromListItemStatic(dynamic r) {
    if (r is! Map) return null;
    final id =
        _dig(r, ['playlistItemData', 'videoId']) ??
        _dig(r, [
          'overlay',
          'musicItemThumbnailOverlayRenderer',
          'content',
          'musicPlayButtonRenderer',
          'playNavigationEndpoint',
          'watchEndpoint',
          'videoId',
        ]);
    if (id is! String) return null;
    final cols = (r['flexColumns'] as List?) ?? const [];
    String colText(int i) => i < cols.length
        ? _runs(
            _dig(cols[i], [
              'musicResponsiveListItemFlexColumnRenderer',
              'text',
            ]),
          ).map((x) => x.text).join()
        : '';
    final meta = cols.length > 1
        ? _runs(
            _dig(cols[1], [
              'musicResponsiveListItemFlexColumnRenderer',
              'text',
            ]),
          )
        : <_Run>[];
    var duration = 0;
    for (final run in meta.reversed) {
      final d = _parseDuration(run.text);
      if (d > 0) {
        duration = d;
        break;
      }
    }
    if (duration == 0) {
      final fixed = (r['fixedColumns'] as List?) ?? const [];
      if (fixed.isNotEmpty) {
        duration = _parseDuration(
          _runs(
            _dig(fixed.first, [
              'musicResponsiveListItemFixedColumnRenderer',
              'text',
            ]),
          ).map((x) => x.text).join(),
        );
      }
    }
    return Track(
      id: id,
      title: colText(0),
      artist: _beforeDot(meta),
      durationSec: duration,
    );
  }

  /// Texto hasta el primer separador " • " (artistas).
  static String _beforeDot(List<_Run> runs) {
    final b = StringBuffer();
    for (final r in runs) {
      if (r.text.trim() == '•') break;
      b.write(r.text);
    }
    final s = b.toString().trim();
    // En resultados sin filtro, la primera parte puede ser el tipo ("Canción").
    return s;
  }

  static int _parseDuration(String s) {
    final m = RegExp(r'^(\d+):(\d{2})(?::(\d{2}))?$').firstMatch(s.trim());
    if (m == null) return 0;
    final a = int.parse(m[1]!), b = int.parse(m[2]!);
    return m[3] == null ? a * 60 + b : a * 3600 + b * 60 + int.parse(m[3]!);
  }

  static List<_Run> _runs(dynamic text) {
    final runs = text is Map ? text['runs'] : null;
    if (runs is! List) {
      final simple = text is Map ? text['simpleText'] : null;
      return simple is String ? [_Run(simple)] : [];
    }
    return [
      for (final r in runs)
        if (r is Map && r['text'] is String) _Run(r['text'] as String),
    ];
  }

  static dynamic _dig(dynamic o, List<Object> path) {
    for (final k in path) {
      if (k is String && o is Map) {
        o = o[k];
      } else if (k is int && o is List && k < o.length) {
        o = o[k];
      } else {
        return null;
      }
    }
    return o;
  }

  void dispose() => _http.close();
}

class _Run {
  const _Run(this.text);
  final String text;
}

Map<String, dynamic> _decodeJson(Uint8List bytes) =>
    jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
