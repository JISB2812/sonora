import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart' show Media, Player, PlayerConfiguration;

import 'library.dart';
import 'models.dart';
import 'music_source.dart';

enum LoopMode { off, all, one }

class PlayerController extends ChangeNotifier {
  PlayerController(this.source, this.library) {
    _subs.addAll([
      _player.stream.playing.listen((v) {
        playing = v;
        notifyListeners();
      }),
      _player.stream.position.listen((v) {
        position = v;
        notifyListeners();
      }),
      _player.stream.duration.listen((v) {
        if (v > Duration.zero) duration = v;
        notifyListeners();
      }),
      _player.stream.buffering.listen((v) {
        buffering = v;
        notifyListeners();
      }),
      _player.stream.completed.listen((done) {
        if (done) _onCompleted();
      }),
      _player.stream.error.listen((e) {
        error = e;
        notifyListeners();
      }),
    ]);
  }

  final MusicSource source;
  final Library library;
  final Player _player = Player(
    configuration: const PlayerConfiguration(title: 'Sonora'),
  );
  final List<StreamSubscription> _subs = [];

  final List<Track> queue = [];
  int index = -1;
  bool playing = false;
  bool buffering = false;
  bool loading = false;
  bool shuffle = false;
  bool autoRadio = true;
  LoopMode repeat = LoopMode.off;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  double volume = 100;
  String? error;
  int _loadToken = 0;

  Track? get current =>
      index >= 0 && index < queue.length ? queue[index] : null;
  bool get hasNext => index < queue.length - 1;
  bool get hasPrevious => index > 0;

  /// Reemplaza la cola y reproduce desde [start].
  Future<void> playList(List<Track> tracks, {int start = 0}) async {
    queue
      ..clear()
      ..addAll(tracks);
    if (shuffle) _shuffleKeeping(start);
    await _playAt(shuffle ? 0 : start);
  }

  Future<void> playTrack(Track t) => playList([t]);

  void addToQueue(Track t) {
    queue.add(t);
    if (index < 0) {
      _playAt(0);
    }
    notifyListeners();
  }

  void playNext(Track t) {
    queue.insert(index + 1, t);
    if (index < 0) _playAt(0);
    notifyListeners();
  }

  void removeFromQueue(int i) {
    if (i == index) return;
    queue.removeAt(i);
    if (i < index) index--;
    notifyListeners();
  }

  void reorder(int oldIndex, int newIndex) {
    final cur = current;
    final t = queue.removeAt(oldIndex);
    queue.insert(newIndex, t);
    index = cur == null ? -1 : queue.indexOf(cur);
    notifyListeners();
  }

  Future<void> jumpTo(int i) => _playAt(i);

  Future<void> _playAt(int i) async {
    if (i < 0 || i >= queue.length) return;
    index = i;
    error = null;
    loading = true;
    position = Duration.zero;
    duration = queue[i].duration;
    final token = ++_loadToken;
    notifyListeners();
    try {
      final url = await source.audioUrl(queue[i].id);
      if (token != _loadToken) return; // otra pista se pidió mientras tanto
      await _player.open(Media(url.toString()), play: true);
      library.addToHistory(queue[i]);
    } catch (e) {
      if (token == _loadToken) error = 'No se pudo reproducir: $e';
    } finally {
      if (token == _loadToken) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _onCompleted() async {
    if (repeat == LoopMode.one) {
      await _player.seek(Duration.zero);
      await _player.play();
    } else if (hasNext) {
      await _playAt(index + 1);
    } else if (repeat == LoopMode.all && queue.isNotEmpty) {
      await _playAt(0);
    } else if (autoRadio && current != null) {
      final more = await source.related(current!);
      final fresh = more.where((t) => !queue.contains(t)).toList();
      if (fresh.isNotEmpty) {
        queue.addAll(fresh);
        await _playAt(index + 1);
      }
    }
  }

  Future<void> togglePlay() async {
    if (current == null) return;
    await _player.playOrPause();
  }

  Future<void> play() => _player.play();
  Future<void> pause() => _player.pause();

  Future<void> next() async {
    if (hasNext) {
      await _playAt(index + 1);
    } else {
      await _onCompleted();
    }
  }

  Future<void> previous() async {
    if (position > const Duration(seconds: 3) || !hasPrevious) {
      await _player.seek(Duration.zero);
    } else {
      await _playAt(index - 1);
    }
  }

  Future<void> seek(Duration d) => _player.seek(d);

  Future<void> seekRelative(int seconds) {
    var p = position + Duration(seconds: seconds);
    if (p < Duration.zero) p = Duration.zero;
    if (duration > Duration.zero && p > duration) p = duration;
    return _player.seek(p);
  }

  Future<void> setVolume(double v) async {
    volume = v.clamp(0, 100);
    await _player.setVolume(volume);
    notifyListeners();
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    if (shuffle && queue.length > 1) {
      _shuffleKeeping(index < 0 ? 0 : index);
      index = 0;
    }
    notifyListeners();
  }

  void cycleRepeat() {
    repeat = LoopMode.values[(repeat.index + 1) % LoopMode.values.length];
    notifyListeners();
  }

  void toggleAutoRadio() {
    autoRadio = !autoRadio;
    notifyListeners();
  }

  /// Pone la pista [keep] primero y baraja el resto.
  void _shuffleKeeping(int keep) {
    final first = queue.removeAt(keep);
    queue.shuffle(Random());
    queue.insert(0, first);
  }

  Future<void> stop() async {
    await _player.stop();
    index = -1;
    queue.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }
}
