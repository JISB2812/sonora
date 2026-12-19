// Los StreamController del motor falso se cierran en dispose() (tearDown).
// ignore_for_file: close_sinks

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' show Media;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/engine.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';

/// Motor de mentira (plan 2 · 08.23): registra lo que se le pide y emite
/// los eventos que el controlador espera.
class FakeEngine implements AudioEngine {
  final playing = StreamController<bool>.broadcast();
  final position = StreamController<Duration>.broadcast();
  final dur = StreamController<Duration>.broadcast();
  final buffering = StreamController<bool>.broadcast();
  final completed = StreamController<bool>.broadcast();
  final error = StreamController<String>.broadcast();
  final opened = <String>[];
  final seeks = <Duration>[];

  @override
  late final EngineStreams stream = EngineStreams(
    playing: playing.stream,
    position: position.stream,
    duration: dur.stream,
    buffering: buffering.stream,
    completed: completed.stream,
    error: error.stream,
  );

  @override
  Duration get duration => const Duration(minutes: 3);
  @override
  String get name => 'fake';
  @override
  bool get isNativeMpv => false;

  @override
  Future<void> open(Media media, {bool play = true}) async {
    opened.add(media.uri);
    if (play) playing.add(true);
  }

  @override
  Future<void> play() async => playing.add(true);
  @override
  Future<void> pause() async => playing.add(false);
  @override
  Future<void> playOrPause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration d) async => seeks.add(d);
  @override
  Future<void> setVolume(double v) async {}
  @override
  Future<void> setRate(double r) async {}
  @override
  Future<void> setProperty(String name, String value) async {}
  @override
  Future<String?> getProperty(String name) async => null;
  @override
  Future<void> dispose() async {
    for (final c in [playing, position, dur, buffering, completed, error]) {
      await c.close();
    }
  }
}

/// Fuente sin red: cada canción «resuelve» a una URL inventada.
class FakeSource extends MusicSource {
  @override
  Future<AudioSource> audioUrl(
    String id, {
    AudioQuality quality = AudioQuality.high,
    bool skipNative = false,
  }) async => AudioSource(Uri.parse('http://audio.test/$id'));

  @override
  void prefetch(String id, AudioQuality quality) {}

  @override
  Future<double?> loudness(String id) async => null;

  @override
  Future<List<Track>> related(Track t) async => const [];
}

const a = Track(id: 'a', title: 'A', artist: 'X');
const b = Track(id: 'b', title: 'B', artist: 'Y');
const c = Track(id: 'c', title: 'C', artist: 'Z');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeEngine engine;
  late PlayerController p;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    final settings = Settings();
    await settings.load();
    final source = FakeSource();
    final dl = Downloads(source, settings, lib.db);
    engine = FakeEngine();
    p = PlayerController(source, lib, settings, dl, engine: engine);
  });

  tearDown(() => engine.dispose());

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  test('reproduce una lista desde la canción elegida', () async {
    await p.playList([a, b, c], start: 1, from: 'Prueba');
    await settle();
    expect(p.current, b);
    expect(p.queueSource, 'Prueba');
    expect(engine.opened.last, 'http://audio.test/b');
    expect(p.library.history.first, b);
  });

  test('siguiente y anterior recorren la cola', () async {
    await p.playList([a, b, c]);
    await settle();
    await p.next();
    await settle();
    expect(p.current, b);
    await p.previous();
    await settle();
    expect(p.current, a);
  });

  test('anterior pasados 3 s vuelve al inicio de la misma', () async {
    await p.playList([a, b]);
    await settle();
    await p.next();
    await settle();
    engine.position.add(const Duration(seconds: 40));
    await settle();
    await p.previous();
    await settle();
    expect(p.current, b);
    expect(engine.seeks.last, Duration.zero);
  });

  test('añadir a la cola y tocar a continuación', () async {
    await p.playList([a]);
    await settle();
    p.addToQueue(c);
    p.playNext(b);
    expect(p.queue.map((t) => t.id), ['a', 'b', 'c']);
  });
}
