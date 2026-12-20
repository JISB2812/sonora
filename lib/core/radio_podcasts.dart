import 'dart:convert';

import 'dart:io' show HttpDate;

import 'package:http/http.dart' as http;

import 'net_retry.dart';
import 'chapters.dart';
import 'models.dart';

/// Radios en vivo vía Radio Browser (gratis, sin clave).
class RadioService {
  static const _servers = [
    'de2.api.radio-browser.info',
    'fi1.api.radio-browser.info',
    'de1.api.radio-browser.info',
    'at1.api.radio-browser.info',
  ];

  static Future<List<Track>> search({
    String? name,
    String? tag,
    String? countryCode,
    int limit = 60,
  }) async {
    final q = {
      if (name != null && name.isNotEmpty) 'name': name,
      if (tag != null && tag.isNotEmpty) 'tag': tag,
      if (countryCode != null && countryCode.isNotEmpty)
        'countrycode': countryCode,
      'order': 'clickcount',
      'reverse': 'true',
      'hidebroken': 'true',
      'limit': '$limit',
    };
    Object? last;
    for (final host in _servers) {
      try {
        final res = await http
            .get(
              Uri.https(host, '/json/stations/search', q),
              headers: {'User-Agent': 'Sonora/1.0'},
            )
            .timeout(const Duration(seconds: 10));
        if (res.statusCode != 200) continue;
        final list = jsonDecode(utf8.decode(res.bodyBytes)) as List;
        final seen = <String>{};
        return [
          for (final e in list)
            if (e is Map &&
                (e['url_resolved'] ?? e['url']) is String &&
                seen.add((e['name'] as String? ?? '').trim().toLowerCase()))
              Track(
                id: 'radio:${e['stationuuid']}',
                title: (e['name'] as String? ?? 'Radio').trim(),
                artist: [
                  if ((e['state'] as String? ?? '').isNotEmpty) e['state'],
                  if ((e['country'] as String? ?? '').isNotEmpty) e['country'],
                  if ((e['bitrate'] as num? ?? 0) > 0) '${e['bitrate']} kbps',
                ].join(' · '),
                url: (e['url_resolved'] as String?)?.isNotEmpty == true
                    ? e['url_resolved'] as String
                    : e['url'] as String,
                art: (e['favicon'] as String?)?.isNotEmpty == true
                    ? e['favicon'] as String
                    : null,
                kind: 'radio',
              ),
        ];
      } catch (e) {
        last = e;
      }
    }
    throw Exception('No se pudo cargar la lista de radios ($last)');
  }
}

/// Podcast encontrado en el directorio de Apple (búsqueda pública).
class Podcast {
  const Podcast(this.title, this.author, this.feed, this.art);
  final String title;
  final String author;
  final String feed;
  final String? art;

  Map<String, dynamic> toJson() => {
    'title': title,
    'author': author,
    'feed': feed,
    'art': art,
  };
  factory Podcast.fromJson(Map<String, dynamic> j) => Podcast(
    j['title'] as String,
    (j['author'] ?? '') as String,
    j['feed'] as String,
    j['art'] as String?,
  );
}

class Episode {
  const Episode(this.track, this.date, this.description);
  final Track track;
  final DateTime? date;
  final String description;
}

class PodcastService {
  static Future<List<Podcast>> search(String term, {String country = 'CL'}) =>
      _lookup(
        Uri.https('itunes.apple.com', '/search', {
          'media': 'podcast',
          'term': term,
          'country': country,
          'limit': '40',
        }),
      );

  /// Podcasts más escuchados del país (ranking de Apple).
  static Future<List<Podcast>> top({String country = 'cl'}) async {
    List ids;
    try {
      final res = await http
          .get(
            Uri.parse(
              'https://rss.applemarketingtools.com/api/v2/$country/podcasts/top/30/podcasts.json',
            ),
          )
          .timeout(const Duration(seconds: 12));
      ids = [
        for (final r
            in (jsonDecode(utf8.decode(res.bodyBytes))['feed']['results']
                as List))
          r['id'],
      ];
    } catch (_) {
      return search('podcast', country: country.toUpperCase());
    }
    if (ids.isEmpty) return [];
    return _lookup(
      Uri.https('itunes.apple.com', '/lookup', {
        'id': ids.join(','),
        'country': country.toUpperCase(),
      }),
    );
  }

  static Future<List<Podcast>> _lookup(Uri uri) async {
    final res = await NetRetry.get(uri, timeout: Timeouts.search);
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final list = jsonDecode(utf8.decode(res.bodyBytes))['results'] as List;
    return [
      for (final e in list)
        if (e is Map && e['feedUrl'] is String)
          Podcast(
            (e['collectionName'] ?? e['trackName'] ?? '') as String,
            (e['artistName'] ?? '') as String,
            e['feedUrl'] as String,
            (e['artworkUrl600'] ?? e['artworkUrl100']) as String?,
          ),
    ];
  }

  /// Lee el RSS del podcast (sin paquete XML: extracción simple y tolerante).
  static Future<List<Episode>> episodes(Podcast p) async {
    final res = await NetRetry.get(
      Uri.parse(p.feed),
      headers: {'User-Agent': 'Sonora/1.0'},
      timeout: const Duration(seconds: 20),
    );
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final xml = utf8.decode(res.bodyBytes, allowMalformed: true);
    final items = RegExp(
      r'<item[\s>](.*?)</item>',
      dotAll: true,
    ).allMatches(xml);
    final out = <Episode>[];
    for (final m in items.take(200)) {
      final it = m[1]!;
      final url = RegExp(r'<enclosure[^>]*\surl="([^"]+)"').firstMatch(it)?[1];
      if (url == null) continue;
      final title = _text(_tag(it, 'title')) ?? 'Episodio';
      final img = RegExp(r'<itunes:image[^>]*href="([^"]+)"')
          .firstMatch(it)?[1];
      final id =
          'pod:${url.hashCode.toUnsigned(32).toRadixString(16)}${url.length}';
      final desc =
          _text(_tag(it, 'itunes:summary') ?? _tag(it, 'description')) ?? '';
      final chUrl = RegExp(r'<podcast:chapters[^>]*\surl="([^"]+)"')
          .firstMatch(it)?[1];
      _chapterSrc[id] = (chUrl == null ? null : _unescape(chUrl), desc);
      out.add(
        Episode(
          Track(
            id: id,
            title: title,
            artist: p.title,
            durationSec: _duration(_tag(it, 'itunes:duration')),
            url: _unescape(url),
            art: img ?? p.art,
            kind: 'podcast',
          ),
          _date(_tag(it, 'pubDate')),
          desc,
        ),
      );
    }
    return out;
  }

  /// Episodio → (archivo de capítulos Podcasting 2.0, descripción).
  static final Map<String, (String?, String)> _chapterSrc = {};

  /// Capítulos de un episodio (plan 2 · 07.32): el JSON `podcast:chapters`
  /// del feed o, si no hay, las marcas de tiempo de la descripción.
  static Future<List<Chapter>> chapters(Track t) async {
    final src = _chapterSrc[t.id];
    if (src == null) return const [];
    final (url, desc) = src;
    if (url != null) {
      try {
        final res = await NetRetry.get(
          Uri.parse(url),
          timeout: const Duration(seconds: 15),
        );
        if (res.statusCode == 200) {
          final l = parseChaptersJson(utf8.decode(res.bodyBytes));
          if (l.isNotEmpty) return l;
        }
      } catch (_) {}
    }
    return parseChapters(desc, duration: t.duration);
  }

  /// Formato JSON de capítulos de Podcasting 2.0
  /// (`{"chapters":[{"startTime":0,"title":"…"}]}`); los ocultos
  /// (`toc: false`) no se listan.
  static List<Chapter> parseChaptersJson(String json) {
    try {
      final j = jsonDecode(json);
      final list = (j is Map ? j['chapters'] : null) as List? ?? const [];
      final out = <Chapter>[];
      for (final c in list) {
        if (c is! Map || c['toc'] == false) continue;
        final s = c['startTime'];
        if (s is! num) continue;
        final start = Duration(milliseconds: (s * 1000).round());
        if (out.isNotEmpty && start <= out.last.start) continue;
        out.add(
          Chapter(start, '${c['title'] ?? 'Capítulo ${out.length + 1}'}'),
        );
      }
      return out.length >= 2 ? out : const [];
    } catch (_) {
      return const [];
    }
  }

  static String? _tag(String s, String tag) =>
      RegExp('<$tag(?:\\s[^>]*)?>(.*?)</$tag>', dotAll: true).firstMatch(s)?[1];

  static String? _text(String? s) {
    if (s == null) return null;
    var t = s.replaceAll(RegExp(r'<!\[CDATA\[|\]\]>'), '');
    t = t.replaceAll(RegExp(r'<[^>]+>'), ' ');
    return _unescape(t).replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _unescape(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'");

  static int _duration(String? s) {
    if (s == null) return 0;
    final p = s.trim().split(':').map((e) => int.tryParse(e) ?? 0).toList();
    return p.fold(0, (a, b) => a * 60 + b);
  }

  static DateTime? _date(String? s) {
    if (s == null) return null;
    try {
      return HttpDate.parse(s.trim());
    } catch (_) {
      return null;
    }
  }
}
