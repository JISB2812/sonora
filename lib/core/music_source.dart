import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'package:flutter/services.dart';

import 'models.dart';
import 'platform.dart';
import 'settings.dart';
import 'ytdlp.dart';

class AudioSource {
  const AudioSource(this.url, [this.headers = const {}]);
  final Uri url;
  final Map<String, String> headers;
}

/// Fuente de catálogo y streams (YouTube, API no oficial).
/// En web todo pasa por el servidor intermedio (/api), porque el
/// navegador no puede hablar directamente con YouTube (CORS).
class MusicSource {
  /// Base del servidor en web. Por defecto, el mismo origen que la página.
  static final Uri _api = Uri.base.resolve(
    const String.fromEnvironment('API_BASE', defaultValue: '/api/'),
  );
  String? _webQuery;
  int _webPage = 0;

  Future<List<Track>> _getTracks(String path, [Map<String, String>? q]) async {
    final res = await http.get(_api.resolve(path).replace(queryParameters: q));
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    return (jsonDecode(res.body) as List)
        .map((e) => Track.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  final YoutubeExplode _yt = YoutubeExplode();
  VideoSearchList? _lastPage;

  static final _clients = [
    YoutubeApiClient.androidVr,
    YoutubeApiClient.ios,
    YoutubeApiClient.androidSdkless,
    YoutubeApiClient.tv,
  ];

  Track _toTrack(Video v) => Track(
    id: v.id.value,
    title: v.title,
    artist: v.author.replaceAll(RegExp(r'\s*-\s*Topic$'), ''),
    durationSec: v.duration?.inSeconds ?? 0,
  );

  bool _isMusicLike(Video v) {
    final d = v.duration?.inSeconds ?? 0;
    return d > 30 && d < 20 * 60;
  }

  Future<List<Track>> search(String query) async {
    if (kIsWeb) {
      _webQuery = query;
      _webPage = 0;
      return _getTracks('search', {'q': query, 'page': '0'});
    }
    _lastPage = await _yt.search.search(query);
    return _lastPage!.where(_isMusicLike).map(_toTrack).toList();
  }

  final Map<String, List<Track>> _shelfCache = {};

  /// Búsqueda independiente (no altera la paginación del buscador), con caché.
  Future<List<Track>> shelf(String query) async {
    final hit = _shelfCache[query];
    if (hit != null) return hit;
    final List<Track> r;
    if (kIsWeb) {
      r = await _getTracks('search', {'q': query, 'page': '0'});
    } else {
      r = (await _yt.search.search(query))
          .where(_isMusicLike)
          .map(_toTrack)
          .toList();
    }
    _shelfCache[query] = r;
    return r;
  }

  Future<List<Track>> nextPage() async {
    if (kIsWeb) {
      if (_webQuery == null) return [];
      return _getTracks('search', {'q': _webQuery!, 'page': '${++_webPage}'});
    }
    final next = await _lastPage?.nextPage();
    if (next == null) return [];
    _lastPage = next;
    return next.where(_isMusicLike).map(_toTrack).toList();
  }

  /// Canciones relacionadas, para la "radio" automática al final de la cola.
  final Map<String, List<Track>> _relatedCache = {};

  Future<List<Track>> relatedCached(Track t) async =>
      _relatedCache[t.id] ??= await related(t);

  Future<List<Track>> related(Track t) async {
    if (kIsWeb) {
      return _getTracks('related/${t.id}', {
        'artist': t.artist,
      }).catchError((_) => <Track>[]);
    }
    try {
      final video = await _yt.videos.get(t.id);
      final rel = await _yt.videos.getRelatedVideos(video);
      if (rel == null) return [];
      return rel.where(_isMusicLike).map(_toTrack).take(15).toList();
    } catch (_) {
      return [];
    }
  }

  static const _ch = MethodChannel('sonora/platform');

  /// URL del mejor audio. Orden: extractor nativo de la plataforma
  /// (NewPipe en Android, yt-dlp en Windows) y luego youtube_explode
  /// probando cada cliente por separado.
  Future<AudioSource> audioUrl(
    String id, {
    AudioQuality quality = AudioQuality.high,
  }) async {
    if (kIsWeb) return AudioSource(_api.resolve('stream/$id'));
    final errors = <String>[];
    if (isAndroid) {
      try {
        final r = await _ch.invokeMapMethod<String, String>('audioUrl', {
          'id': id,
          'quality': quality.name,
        });
        return AudioSource(Uri.parse(r!['url']!), {'User-Agent': r['ua']!});
      } catch (e) {
        errors.add('NewPipe: $e');
      }
    } else if (isWindows) {
      try {
        return AudioSource(Uri.parse(await YtDlp.audioUrl(id, quality)));
      } catch (e) {
        errors.add('$e');
      }
    }
    for (final client in _clients) {
      try {
        final manifest = await _yt.videos.streamsClient.getManifest(
          id,
          ytClients: [client],
          requireWatchPage: false,
        );
        final audio = manifest.audioOnly;
        if (audio.isNotEmpty) {
          final sorted = audio.toList()
            ..sort(
              (a, b) =>
                  b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
            );
          final pick = switch (quality) {
            AudioQuality.high => sorted.first,
            AudioQuality.low => sorted.last,
            AudioQuality.normal => sorted.firstWhere(
              (s) => s.bitrate.bitsPerSecond <= 140000,
              orElse: () => sorted.last,
            ),
          };
          return AudioSource(pick.url);
        }
      } catch (e) {
        errors.add('$e');
      }
    }
    throw Exception(errors.isEmpty ? 'Sin audio para $id' : errors.first);
  }

  void dispose() => _yt.close();
}
