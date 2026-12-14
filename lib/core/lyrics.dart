import 'dart:convert';

import 'package:http/http.dart' as http;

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

/// Letras desde LRCLIB (gratis, sin clave ni cuenta).
class LyricsService {
  final Map<String, Lyrics> _cache = {};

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
    final (artist, title) = _clean(t);
    Lyrics result = const Lyrics();
    try {
      final res = await http.get(
        Uri.https('lrclib.net', '/api/search', {
          'track_name': title,
          'artist_name': artist,
        }),
        headers: {'User-Agent': 'Sonora (https://github.com/JISB2812/sonora)'},
      );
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
        }
      }
    } catch (_) {}
    _cache[t.id] = result;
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
