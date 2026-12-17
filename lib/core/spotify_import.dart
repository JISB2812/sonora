import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'music_source.dart';

/// Canción leída de Spotify o de un texto, antes de buscarla en el catálogo.
class SongRef {
  const SongRef(this.title, this.artist);
  final String title;
  final String artist;
  String get query => '$title $artist'.trim();
}

class ImportedList {
  const ImportedList(this.name, this.songs);
  final String name;
  final List<SongRef> songs;
}

/// Importa listas de Spotify sin iniciar sesión: lee la página pública
/// "embed" de una playlist o álbum (deben ser públicos).
class SpotifyImport {
  static final _link = RegExp(
    r'open\.spotify\.com/(?:intl-[a-z]+/)?(?:embed/)?(playlist|album)/([A-Za-z0-9]+)',
  );

  static bool isSpotifyLink(String s) => _link.hasMatch(s);

  static Future<ImportedList> fetch(String link) async {
    final m = _link.firstMatch(link);
    if (m == null) throw const FormatException('Enlace de Spotify no válido');
    final res = await http
        .get(
          Uri.parse('https://open.spotify.com/embed/${m[1]}/${m[2]}'),
          headers: {
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36',
            'Accept-Language': 'es',
          },
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception(
        'Spotify respondió ${res.statusCode}. ¿La lista es pública?',
      );
    }
    final html = utf8.decode(res.bodyBytes);
    final data = RegExp(
      r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>',
      dotAll: true,
    ).firstMatch(html);
    if (data == null) throw Exception('No se pudo leer la lista de Spotify');
    final json = jsonDecode(data[1]!);
    final entity = _find(json, 'trackList');
    if (entity == null) throw Exception('La lista está vacía o es privada');
    var songs = <SongRef>[
      for (final t in entity['trackList'] as List)
        if (t is Map && t['title'] is String)
          SongRef(
            t['title'] as String,
            (t['subtitle'] as String? ?? '').replaceAll(' ', ' '),
          ),
    ];
    // La página embed corta en 100: si llega llena, pedir la lista completa
    // por páginas con el token anónimo que trae la misma página.
    if ((entity['trackList'] as List).length >= _embedCap) {
      final token = _session(json)?['accessToken'];
      if (token is String && token.isNotEmpty) {
        try {
          final all = await _fetchAll(m[1]!, m[2]!, token);
          if (all.length > songs.length) songs = all;
        } catch (_) {
          // Si falla, se queda con las primeras 100.
        }
      }
    }
    return ImportedList(
      (entity['name'] ?? entity['title'] ?? 'Lista de Spotify') as String,
      songs,
    );
  }

  static const _embedCap = 100;
  static const _pageSize = 100;
  static const _maxSongs = 5000;

  /// Consultas persistidas de Spotify (pathfinder). Si Spotify rota un hash,
  /// basta con cambiarlo aquí; mientras tanto se importan las primeras 100.
  static const _ops = {
    'playlist': (
      'fetchPlaylist',
      'a65e12194ed5fc443a1cdebed5fabe33ca5b07b987185d63c72483867ad13cb4',
    ),
    'album': (
      'getAlbum',
      'b9bfabef66ed756e5e13f68a942deb60bd4125ec1f1be8cc42769dc0259b4b10',
    ),
  };

  static Map? _session(dynamic json) {
    final s = (json is Map
        ? json['props']
        : null)?['pageProps']?['state']?['settings']?['session'];
    return s is Map ? s : null;
  }

  /// Lista completa vía api-partner.spotify.com, de 100 en 100.
  static Future<List<SongRef>> _fetchAll(
    String kind,
    String id,
    String token,
  ) async {
    final op = _ops[kind]!;
    final out = <SongRef>[];
    var offset = 0;
    int? total;
    while (out.length < _maxSongs && (total == null || offset < total)) {
      final vars = {
        'uri': 'spotify:$kind:$id',
        'offset': offset,
        'limit': _pageSize,
        if (kind == 'playlist') 'enableWatchFeedEntrypoint': false,
        if (kind == 'album') 'locale': '',
      };
      final uri = Uri.https('api-partner.spotify.com', '/pathfinder/v1/query', {
        'operationName': op.$1,
        'variables': jsonEncode(vars),
        'extensions': jsonEncode({
          'persistedQuery': {'version': 1, 'sha256Hash': op.$2},
        }),
      });
      final res = await http
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'app-platform': 'WebPlayer',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw Exception('Spotify respondió ${res.statusCode}');
      }
      final page = parsePage(kind, jsonDecode(utf8.decode(res.bodyBytes)));
      total ??= page.total;
      if (page.raw == 0) break;
      out.addAll(page.songs);
      offset += page.raw;
    }
    return out;
  }

  /// Lee una página de pathfinder. [raw] cuenta todos los elementos (también
  /// episodios o archivos locales), porque el offset de Spotify los incluye.
  static ({List<SongRef> songs, int raw, int? total}) parsePage(
    String kind,
    dynamic body,
  ) {
    final d = body is Map ? body['data'] : null;
    final container = kind == 'playlist'
        ? (d?['playlistV2']?['content'])
        : (d?['albumUnion']?['tracksV2']);
    if (container is! Map || container['items'] is! List) {
      throw const FormatException('Respuesta de Spotify inesperada');
    }
    final items = container['items'] as List;
    final songs = <SongRef>[];
    for (final it in items) {
      if (it is! Map) continue;
      final t = kind == 'playlist' ? (it['itemV2']?['data']) : it['track'];
      if (t is! Map || t['name'] is! String) continue;
      if (kind == 'playlist' && t['__typename'] != 'Track') continue;
      final artists = [
        for (final a in (t['artists']?['items'] as List? ?? const []))
          if (a is Map && a['profile']?['name'] is String)
            a['profile']['name'] as String,
      ];
      songs.add(SongRef(t['name'] as String, artists.join(', ')));
    }
    final total = container['totalCount'];
    return (
      songs: songs,
      raw: items.length,
      total: total is int ? total : null,
    );
  }

  /// Busca recursivamente el primer mapa que contenga [key].
  static Map? _find(dynamic o, String key) {
    if (o is Map) {
      if (o[key] is List) return o;
      for (final v in o.values) {
        final r = _find(v, key);
        if (r != null) return r;
      }
    } else if (o is List) {
      for (final v in o) {
        final r = _find(v, key);
        if (r != null) return r;
      }
    }
    return null;
  }

  /// Texto pegado: una canción por línea ("Artista - Canción") o un CSV
  /// exportado (por ejemplo con Exportify: columnas Track Name / Artist Name(s)).
  static List<SongRef> parseText(String text) {
    final lines = const LineSplitter()
        .convert(text)
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return [];
    final header = _csv(lines.first).map((h) => h.toLowerCase()).toList();
    final ti = header.indexWhere(
      (h) => h.contains('track name') || h == 'title' || h == 'nombre',
    );
    final ai = header.indexWhere((h) => h.contains('artist'));
    if (ti >= 0) {
      return [
        for (final l in lines.skip(1))
          if (_csv(l) case final c when c.length > ti)
            SongRef(
              c[ti],
              ai >= 0 && c.length > ai ? c[ai].replaceAll(';', ', ') : '',
            ),
      ];
    }
    return [
      for (final l in lines)
        if (l.contains(' - '))
          SongRef(
            l.substring(l.indexOf(' - ') + 3).trim(),
            l.substring(0, l.indexOf(' - ')).trim(),
          )
        else
          SongRef(l, ''),
    ];
  }

  static List<String> _csv(String line) {
    final out = <String>[];
    final b = StringBuffer();
    var q = false;
    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (c == '"') {
        if (q && i + 1 < line.length && line[i + 1] == '"') {
          b.write('"');
          i++;
        } else {
          q = !q;
        }
      } else if (c == ',' && !q) {
        out.add(b.toString().trim());
        b.clear();
      } else {
        b.write(c);
      }
    }
    out.add(b.toString().trim());
    return out;
  }

  /// Busca cada canción en el catálogo (5 a la vez). [onProgress] recibe hechas/total.
  static Future<List<Track>> match(
    MusicSource source,
    List<SongRef> songs, {
    void Function(int done, int total)? onProgress,
  }) async {
    final found = List<Track?>.filled(songs.length, null);
    var done = 0;
    for (var i = 0; i < songs.length; i += 5) {
      await Future.wait([
        for (var j = i; j < songs.length && j < i + 5; j++)
          () async {
            try {
              final r = await source.shelf(songs[j].query);
              if (r.isNotEmpty) found[j] = r.first;
            } catch (_) {}
            onProgress?.call(++done, songs.length);
          }(),
      ]);
    }
    final seen = <String>{};
    return [
      for (final t in found)
        if (t != null && seen.add(t.id)) t,
    ];
  }
}
