import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'net_retry.dart';
import 'models.dart';

class LyricLine {
  const LyricLine(this.time, this.text);
  final Duration time;
  final String text;
}

class Lyrics {
  const Lyrics({this.synced = const [], this.plain});
  final List<LyricLine> synced;
  final String? plain;
  bool get isEmpty =>
      synced.isEmpty && (plain == null || plain!.trim().isEmpty);
}

/// Letras desde LRCLIB (gratis, sin clave ni cuenta) y, si no tiene,
/// desde YouTube Music.
class LyricsService {
  LyricsService({this.fallback, this.client});

  /// Segunda fuente (plan 2 · 07.23): texto sin tiempos o null.
  final Future<String?> Function(Track t)? fallback;
  final http.Client? client;

  final Map<String, Lyrics> _cache = {};
  static const _maxDisk = 300;

  /// Caché en disco: letras disponibles sin conexión al repetir canciones.
  Future<Lyrics?> _fromDisk(String id) async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString('lyr:$id');
      if (raw == null) return null;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return Lyrics(
        synced: _parse(j['s'] as String?),
        plain: j['p'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _toDisk(String id, String? lrc, String? plain) async {
    try {
      final p = await SharedPreferences.getInstance();
      final index = p.getStringList('lyr:index') ?? [];
      index
        ..remove(id)
        ..add(id);
      while (index.length > _maxDisk) {
        p.remove('lyr:${index.removeAt(0)}');
      }
      await p.setString('lyr:$id', jsonEncode({'s': lrc, 'p': plain}));
      await p.setStringList('lyr:index', index);
    } catch (_) {}
  }

  final Map<String, List<String>> _translations = {};

  /// Traduce líneas al español con Gemini (clave del usuario).
  Future<List<String>> translate(
    String key,
    String id,
    List<String> lines,
  ) async {
    final hit = _translations[id];
    if (hit != null) return hit;
    final res = await http
        .post(
          Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent',
          ),
          headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
          body: jsonEncode({
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {
                    'text':
                        'Traduce al español cada línea de esta letra de canción. '
                        'Devuelve exactamente ${lines.length} elementos, en el mismo orden; '
                        'si una línea ya está en español o está vacía, devuélvela igual.\n\n'
                        '${jsonEncode(lines)}',
                  },
                ],
              },
            ],
            'generationConfig': {
              'temperature': 0.2,
              'responseMimeType': 'application/json',
              'responseSchema': {
                'type': 'ARRAY',
                'items': {'type': 'STRING'},
              },
            },
          }),
        )
        .timeout(const Duration(seconds: 40));
    if (res.statusCode != 200) {
      throw Exception('Gemini respondió ${res.statusCode}');
    }
    final body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final text = body['candidates'][0]['content']['parts'][0]['text'] as String;
    final out = (jsonDecode(text) as List).map((e) => '$e').toList();
    while (out.length < lines.length) {
      out.add('');
    }
    return _translations[id] = out;
  }

  static final _noise = RegExp(
    r'\s*[\(\[][^\)\]]*(official|oficial|video|videoclip|audio|lyric|letra|visualizer|hd|4k|remaster)[^\)\]]*[\)\]]',
    caseSensitive: false,
  );

  /// Separa "Artista - Título" y limpia "(Video oficial)" etc.
  (String artist, String title) _clean(Track t) {
    var title = t.title.replaceAll(_noise, '').trim();
    var artist = t.artist;
    final dash = RegExp(r'\s[-–—]\s').firstMatch(title);
    if (dash != null) {
      artist = title.substring(0, dash.start).trim();
      title = title.substring(dash.end).trim();
    }
    title = title
        .replaceAll(RegExp(r'\s*(ft\.|feat\.).*$', caseSensitive: false), '')
        .trim();
    return (artist, title);
  }

  Future<Lyrics> get(Track t) async {
    final hit = _cache[t.id];
    if (hit != null) return hit;
    final disk = await _fromDisk(t.id);
    if (disk != null && !disk.isEmpty) return _cache[t.id] = disk;
    final (artist, title) = _clean(t);
    Lyrics result = const Lyrics();
    // Sin red no se sabe si hay letra: no recordar ese "vacío".
    var sure = true;
    try {
      final uri = Uri.https('lrclib.net', '/api/search', {
        'track_name': title,
        'artist_name': artist,
      });
      const headers = {
        'User-Agent': 'Sonora (https://github.com/JISB2812/sonora)',
      };
      final res = client == null
          ? await NetRetry.get(uri, headers: headers)
          : await client!.get(uri, headers: headers);
      if (res.statusCode != 200) sure = false;
      if (res.statusCode == 200) {
        final list = (jsonDecode(res.body) as List)
            .cast<Map<String, dynamic>>();
        // Preferir la que tenga letra sincronizada y duración parecida.
        list.sort((a, b) {
          int score(Map<String, dynamic> m) {
            var s = m['syncedLyrics'] != null ? 0 : 100;
            final d = (m['duration'] as num?)?.toInt() ?? 0;
            if (t.durationSec > 0) s += (d - t.durationSec).abs();
            return s;
          }

          return score(a).compareTo(score(b));
        });
        if (list.isNotEmpty) {
          final best = list.first;
          result = Lyrics(
            synced: _parse(best['syncedLyrics'] as String?),
            plain: best['plainLyrics'] as String?,
          );
          if (!result.isEmpty) {
            _toDisk(
              t.id,
              best['syncedLyrics'] as String?,
              best['plainLyrics'] as String?,
            );
          }
        }
      }
    } catch (_) {
      sure = false;
    }
    if (result.isEmpty && fallback != null) {
      try {
        final plain = await fallback!(t);
        if (plain != null && plain.trim().isNotEmpty) {
          result = Lyrics(plain: plain);
          // Guardar solo si LRCLIB contestó: podría tenerla sincronizada.
          if (sure) _toDisk(t.id, null, plain);
        }
      } catch (_) {
        sure = false;
      }
    }
    if (sure) _cache[t.id] = result;
    return result;
  }

  List<LyricLine> _parse(String? lrc) {
    if (lrc == null) return [];
    final re = RegExp(r'\[(\d+):(\d+(?:\.\d+)?)\](.*)');
    final out = <LyricLine>[];
    for (final line in const LineSplitter().convert(lrc)) {
      final m = re.firstMatch(line);
      if (m == null) continue;
      final ms =
          (int.parse(m.group(1)!) * 60000 + double.parse(m.group(2)!) * 1000)
              .round();
      out.add(LyricLine(Duration(milliseconds: ms), m.group(3)!.trim()));
    }
    return out;
  }
}
