import 'dart:convert';

import 'package:http/http.dart' as http;

import 'spotify_import.dart';

/// Importa listas y álbumes públicos de Deezer por enlace (plan 2 · 07.30).
/// Deezer tiene una API abierta que no pide cuenta ni clave: se leen las
/// canciones y después se buscan en el catálogo como las de Spotify.
class DeezerImport {
  static final _link = RegExp(
    r'deezer\.com/(?:[a-z]{2}(?:-[a-z]{2})?/)?(playlist|album)/(\d+)',
    caseSensitive: false,
  );
  static final _short = RegExp(
    r'(?:link\.deezer\.com|deezer\.page\.link)/\S+',
    caseSensitive: false,
  );

  static bool isDeezerLink(String s) => _link.hasMatch(s) || _short.hasMatch(s);

  /// Tope de canciones que se leen de una lista (las listas de Deezer pueden
  /// tener miles).
  static const maxSongs = 2000;

  static const _api = 'https://api.deezer.com';

  static Future<ImportedList> fetch(String link, {http.Client? client}) async {
    final c = client ?? http.Client();
    try {
      var m = _link.firstMatch(link);
      if (m == null && _short.hasMatch(link)) {
        m = _link.firstMatch(await _expand(c, _short.firstMatch(link)![0]!));
      }
      if (m == null) throw const FormatException('Enlace de Deezer no válido');
      final kind = m[1]!.toLowerCase(), id = m[2]!;
      final head = await _get(c, Uri.parse('$_api/$kind/$id'));
      final name = (head['title'] as String?)?.trim().isNotEmpty == true
          ? (head['title'] as String).trim()
          : (kind == 'album' ? 'Álbum de Deezer' : 'Lista de Deezer');
      final total = (head['nb_tracks'] as num?)?.toInt();
      final songs = <SongRef>[];
      // Álbum: el artista del disco vale si la canción no trae el suyo.
      final albumArtist = (head['artist'] as Map?)?['name'] as String? ?? '';
      Uri? next = Uri.parse('$_api/$kind/$id/tracks?limit=100&index=0');
      while (next != null && songs.length < maxSongs) {
        final page = await _get(c, next);
        for (final t in (page['data'] as List? ?? const [])) {
          if (t is! Map || t['title'] is! String) continue;
          final artist = (t['artist'] as Map?)?['name'] as String?;
          songs.add(SongRef(t['title'] as String, artist ?? albumArtist));
        }
        final n = page['next'];
        next = n is String && n.startsWith('$_api/') ? Uri.parse(n) : null;
      }
      if (songs.isEmpty) throw Exception('La lista está vacía o es privada');
      return ImportedList(
        name,
        songs.take(maxSongs).toList(),
        total: total,
        capped: total != null && total > maxSongs,
      );
    } finally {
      if (client == null) c.close();
    }
  }

  /// Los enlaces cortos de la app («link.deezer.com/s/…») llevan a la página
  /// de la lista: se sigue la redirección a mano para leer su número.
  static Future<String> _expand(http.Client c, String short) async {
    var url = Uri.parse(short.startsWith('http') ? short : 'https://$short');
    for (var i = 0; i < 4; i++) {
      final req = http.Request('GET', url)..followRedirects = false;
      final res = await c.send(req).timeout(const Duration(seconds: 15));
      await res.stream.drain<void>();
      final to = res.headers['location'];
      if (res.statusCode < 300 || res.statusCode >= 400 || to == null) {
        return url.toString();
      }
      url = url.resolve(to);
      if (_link.hasMatch(url.toString())) return url.toString();
    }
    return url.toString();
  }

  static Future<Map<String, dynamic>> _get(http.Client c, Uri u) async {
    final res = await c.get(u).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('Deezer respondió ${res.statusCode}');
    }
    final j = jsonDecode(utf8.decode(res.bodyBytes));
    if (j is! Map<String, dynamic>) throw Exception('Respuesta rara de Deezer');
    final err = j['error'];
    if (err is Map) {
      // 800: no existe o es privada.
      throw Exception(
        err['code'] == 800
            ? 'No encontré la lista. ¿Es pública?'
            : 'Deezer: ${err['message'] ?? 'error'}',
      );
    }
    return j;
  }
}
