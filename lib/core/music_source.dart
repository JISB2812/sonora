import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'models.dart';

/// Fuente de catálogo y streams (YouTube, API no oficial).
/// En web todo pasa por el servidor intermedio (/api), porque el
/// navegador no puede hablar directamente con YouTube (CORS).
class MusicSource {
  /// Base del servidor en web. Por defecto, el mismo origen que la página.
  static final Uri _api = Uri.base.resolve(
      const String.fromEnvironment('API_BASE', defaultValue: '/api/'));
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
  Future<List<Track>> related(Track t) async {
    if (kIsWeb) {
      return _getTracks('related/${t.id}', {'artist': t.artist})
          .catchError((_) => <Track>[]);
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

  /// URL directa del mejor stream de solo audio.
  Future<Uri> audioUrl(String id) async {
    if (kIsWeb) return _api.resolve('stream/$id');
    final manifest = await _yt.videos.streamsClient.getManifest(
      id,
      ytClients: _clients,
      requireWatchPage: false,
    );
    final audio = manifest.audioOnly;
    if (audio.isEmpty) throw Exception('Sin stream de audio para $id');
    return audio.withHighestBitrate().url;
  }

  void dispose() => _yt.close();
}
