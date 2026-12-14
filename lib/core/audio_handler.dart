import 'package:audio_service/audio_service.dart';

import 'player_controller.dart';

/// Puente con audio_service: notificación, pantalla de bloqueo y
/// reproducción en segundo plano en Android.
class SonoraAudioHandler extends BaseAudioHandler with SeekHandler {
  SonoraAudioHandler(this.c) {
    c.addListener(_sync);
  }

  final PlayerController c;
  String? _lastId;
  bool _lastPlaying = false;
  bool _lastLoading = false;
  int _lastSec = -1;

  void _sync() {
    final t = c.current;
    if (t != null &&
        (t.id != _lastId || mediaItem.value?.duration != c.duration)) {
      _lastId = t.id;
      mediaItem.add(
        MediaItem(
          id: t.id,
          title: t.title,
          artist: t.artist,
          duration: c.duration,
          artUri: Uri.parse(t.thumb),
        ),
      );
    }
    final sec = c.position.inSeconds;
    final busy = c.loading || c.buffering;
    if (c.playing == _lastPlaying && busy == _lastLoading && sec == _lastSec) {
      return;
    }
    _lastPlaying = c.playing;
    _lastLoading = busy;
    _lastSec = sec;
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          c.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: t == null
            ? AudioProcessingState.idle
            : busy
            ? AudioProcessingState.loading
            : AudioProcessingState.ready,
        playing: c.playing,
        updatePosition: c.position,
      ),
    );
  }

  @override
  Future<void> play() => c.play();
  @override
  Future<void> pause() => c.pause();
  @override
  Future<void> stop() => c.stop();
  @override
  Future<void> seek(Duration position) => c.seek(position);
  @override
  Future<void> skipToNext() => c.next();
  @override
  Future<void> skipToPrevious() => c.previous();
}
