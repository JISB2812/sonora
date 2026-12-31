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
  const ImportedList(this.name, this.songs, {this.total, this.capped = false});
  final String name;
  final List<SongRef> songs;

  /// Canciones que tiene la lista en Spotify (si se sabe).
  final int? total;

  /// ¿Faltaron canciones por leer?
  bool get partial => total != null && songs.length < total!;

  /// Se leyó por la página pública, que corta en 100.
  final bool capped;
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
    return ImportedList(
      (entity['name'] ?? entity['title'] ?? 'Lista de Spotify') as String,
      songs,
      // La página pública trae como mucho 100: puede haber más.
      total: songs.length >= 100 ? null : songs.length,
      capped: songs.length >= 100,
    );
  }

  /// Lista completa con la API oficial de Spotify, usando la app propia del
  /// usuario (Client ID y Client Secret de developer.spotify.com).
  static Future<ImportedList> fetchOfficial(
    String link, {
    required String clientId,
    required String clientSecret,
  }) async {
    final m = _link.firstMatch(link);
    if (m == null) throw const FormatException('Enlace de Spotify no válido');
    final kind = m[1]!, id = m[2]!;
    final tr = await http
        .post(
          Uri.parse('https://accounts.spotify.com/api/token'),
          headers: {
            'Authorization':
                'Basic ${base64.encode(utf8.encode('$clientId:$clientSecret'))}',
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: 'grant_type=client_credentials',
        )
        .timeout(const Duration(seconds: 20));
    if (tr.statusCode != 200) {
      throw Exception(
        'Spotify no aceptó el Client ID/Secret (${tr.statusCode}). Revísalos.',
      );
    }
    final token = (jsonDecode(tr.body) as Map)['access_token'] as String;
    final h = {'Authorization': 'Bearer $token'};
    Future<Map<String, dynamic>> get(String url) async {
      for (var attempt = 0; ; attempt++) {
        final r = await http
            .get(Uri.parse(url), headers: h)
            .timeout(const Duration(seconds: 20));
        if (r.statusCode == 429 && attempt < 3) {
          final wait = int.tryParse(r.headers['retry-after'] ?? '') ?? 2;
          await Future.delayed(Duration(seconds: wait.clamp(1, 10)));
          continue;
        }
        if (r.statusCode == 404) {
          throw Exception(
            'Spotify no deja leer esta lista con la API (las listas hechas '
            'por Spotify, como "This Is…" o "Top 50", están bloqueadas). '
            'Usá el CSV de exportify.app.',
          );
        }
        if (r.statusCode != 200) throw Exception('Spotify ${r.statusCode}');
        return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      }
    }

    final base = 'https://api.spotify.com/v1/${kind}s/$id';
    final info = await get(
      kind == 'album' ? base : '$base?fields=name,tracks.total',
    );
    final name = (info['name'] as String?) ?? 'Lista de Spotify';
    final songs = <SongRef>[];
    int? total;
    final page = kind == 'album' ? 50 : 100;
    for (var off = 0, guard = 0; guard < 200; guard++, off += page) {
      final j = await get(
        kind == 'album'
            ? '$base/tracks?offset=$off&limit=$page'
            : '$base/tracks?offset=$off&limit=$page'
                  '&fields=total,next,items(track(name,artists(name)))',
      );
      final (got, t, more) = parseApiPage(j);
      total ??= t;
      songs.addAll(got);
      if (!more || got.isEmpty) break;
    }
    return ImportedList(name, songs, total: total ?? songs.length);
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
    final header = _csv(lines.first.replaceFirst('\uFEFF', ''))
        .map((h) => h.toLowerCase())
        .toList();
    final ti = header.indexWhere(
      (h) =>
          h.contains('track name') ||
          h == 'title' ||
          h == 'nombre' ||
          // El CSV que exporta Sonora (06.46).
          h == 'canción' ||
          h == 'cancion',
    );
    final ai = header.indexWhere((h) => h.contains('artist'));
    if (ti >= 0) {
      return [
        for (final l in lines.skip(1))
          if (_csv(l) case final c when c.length > ti)
            SongRef(
              _unguard(c[ti]),
              ai >= 0 && c.length > ai
                  ? _unguard(c[ai]).replaceAll(';', ', ')
                  : '',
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

  /// Quita el apóstrofo que se pone delante de lo que una planilla tomaría
  /// como fórmula («'=…»).
  static String _unguard(String v) =>
      v.length > 1 && v[0] == "'" && '=+-@'.contains(v[1]) ? v.substring(1) : v;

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
