import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'models.dart';

/// Fuente de catálogo y streams (YouTube, API no oficial).
class MusicSource {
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
    _lastPage = await _yt.search.search(query);
    return _lastPage!.where(_isMusicLike).map(_toTrack).toList();
  }

  Future<List<Track>> nextPage() async {
    final next = await _lastPage?.nextPage();
    if (next == null) return [];
    _lastPage = next;
    return next.where(_isMusicLike).map(_toTrack).toList();
  }

  /// Canciones relacionadas, para la "radio" automática al final de la cola.
  Future<List<Track>> related(Track t) async {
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
    final manifest = await _yt.videos.streamsClient.getManifest(
      id,
      ytClients: _clients,
    );
    final audio = manifest.audioOnly;
    if (audio.isEmpty) throw Exception('Sin stream de audio para $id');
    return audio.withHighestBitrate().url;
  }

  void dispose() => _yt.close();
}
