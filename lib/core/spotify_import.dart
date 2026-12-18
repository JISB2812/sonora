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
  const ImportedList(this.name, this.songs, {this.total});
  final String name;
  final List<SongRef> songs;

  /// Canciones que tiene la lista en Spotify (si se sabe).
  final int? total;

  /// ¿Faltaron canciones por leer?
  bool get partial => total != null && songs.length < total!;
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
    final songs = <SongRef>[
      for (final t in entity['trackList'] as List)
        if (t is Map && t['title'] is String)
          SongRef(
            t['title'] as String,
            (t['subtitle'] as String? ?? '').replaceAll(' ', ' '),
          ),
    ];
    // La página "embed" trae como mucho 100: el resto se pide a la API de
    // Spotify con el token anónimo que viene en la misma página.
    int? total;
    final token = _findString(json, 'accessToken');
    if (songs.length >= 100 && token != null) {
      final (more, t) = await _rest(m[1]!, m[2]!, token, songs.length);
      songs.addAll(more);
      total = t;
    }
    return ImportedList(
      (entity['name'] ?? entity['title'] ?? 'Lista de Spotify') as String,
      songs,
      total: total,
    );
  }

  /// Pide las canciones desde [offset] en páginas de 100 (álbumes: 50).
  /// Devuelve las leídas y el total que informa Spotify.
  static Future<(List<SongRef>, int?)> _rest(
    String kind,
    String id,
    String token,
    int offset,
  ) async {
    final out = <SongRef>[];
    int? total;
    final page = kind == 'album' ? 50 : 100;
    var off = offset;
    for (var guard = 0; guard < 120; guard++) {
      final uri = Uri.parse(
        kind == 'album'
            ? 'https://api.spotify.com/v1/albums/$id/tracks?offset=$off&limit=$page'
            : 'https://api.spotify.com/v1/playlists/$id/tracks?offset=$off&limit=$page'
                  '&fields=total,next,items(track(name,artists(name)))',
      );
      http.Response r;
      try {
        r = await http
            .get(uri, headers: {'Authorization': 'Bearer $token'})
            .timeout(const Duration(seconds: 20));
        if (r.statusCode == 429) {
          final wait = int.tryParse(r.headers['retry-after'] ?? '') ?? 2;
          await Future.delayed(Duration(seconds: wait.clamp(1, 10)));
          r = await http
              .get(uri, headers: {'Authorization': 'Bearer $token'})
              .timeout(const Duration(seconds: 20));
        }
      } catch (_) {
        break;
      }
      if (r.statusCode != 200) break;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final (songs, t, hasNext) = parseApiPage(j);
      total ??= t;
      out.addAll(songs);
      off += page;
      if (!hasNext || songs.isEmpty) break;
    }
    return (out, total);
  }

  /// Una página de la API de Spotify (público para pruebas): canciones,
  /// total y si hay más.
  static (List<SongRef>, int?, bool) parseApiPage(Map<String, dynamic> j) {
    final songs = <SongRef>[];
    for (final it in (j['items'] as List?) ?? const []) {
      // Playlists: {track: {...}}; álbumes: la canción directamente.
      final t = it is Map && it['track'] is Map ? it['track'] : it;
      if (t is! Map || t['name'] is! String) continue;
      final artists = [
        for (final a in (t['artists'] as List?) ?? const [])
          if (a is Map && a['name'] is String) a['name'] as String,
      ];
      songs.add(SongRef(t['name'] as String, artists.join(', ')));
    }
    return (songs, j['total'] as int?, j['next'] != null);
  }

  static String? _findString(dynamic o, String key) {
    if (o is Map) {
      final v = o[key];
      if (v is String && v.isNotEmpty) return v;
      for (final x in o.values) {
        final r = _findString(x, key);
        if (r != null) return r;
      }
    } else if (o is List) {
      for (final x in o) {
        final r = _findString(x, key);
        if (r != null) return r;
      }
    }
    return null;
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
