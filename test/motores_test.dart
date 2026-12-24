import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' show Media;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/engine.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

/// Motor que puede negarse a abrir algunas canciones.
class _Engine extends FakeEngine {
  _Engine(this.id);
  final String id;
  final props = <String, String>{};
  final volumes = <double>[];
  var stops = 0;
  var disposed = false;
  bool Function(String url) fails = (_) => false;

  @override
  String get name => id;

  @override
  Future<void> open(Media media, {bool play = true}) async {
    opened.add(media.uri);
    if (fails(media.uri)) throw Exception('$id no puede');
    if (play) playing.add(true);
  }

  @override
  Future<void> stop() async {
    stops++;
    // Los motores reales avisan «terminó» al pararlos.
    completed.add(true);
  }

  @override
  Future<void> setProperty(String name, String value) async =>
      props[name] = value;
  @override
  Future<void> setVolume(double v) async => volumes.add(v);
  @override
  Future<void> dispose() async {
    disposed = true;
    await super.dispose();
  }
}

class _Source extends FakeSource {
  @override
  Future<List<Track>> shelf(String query) async => const [];
}

Track song(String id) =>
    Track(id: id, title: id, artist: 'X', durationSec: 180);
const radio = Track(
  id: 'r',
  title: 'Radio',
  artist: '',
  url: 'http://radio.test/vivo.m3u8',
  kind: 'radio',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Engine mpv, exo;
  late EngineSwitch both;
  late Settings settings;
  late PlayerController p;

  EngineSwitch make(String first) {
    mpv = _Engine('mpv');
    exo = _Engine('exo');
    return both = EngineSwitch(first, {'mpv': () => mpv, 'exo': () => exo});
  }

  Future<void> setUpApp(String chosen) async {
    SharedPreferences.setMockInitialValues({'audioEngine': chosen});
    final lib = Library();
    await lib.load();
    settings = Settings();
    await settings.load();
    final source = _Source();
    p = PlayerController(
      source,
      lib,
      settings,
      Downloads(source, settings, lib.db),
      engine: make(settings.startEngine),
    );
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 60));

  group('EngineSwitch', () {
    test('el otro queda configurado igual y sin avisos del anterior', () async {
      final e = make('mpv');
      final seen = <String>[];
      e.stream.completed.listen((_) => seen.add('fin'));
      e.stream.position.listen((d) => seen.add('${d.inSeconds}'));
      await e.setProperty('af', 'eq');
      await e.setVolume(130);
      await e.use('exo');
      mpv.position.add(const Duration(seconds: 1));
      exo.position.add(const Duration(seconds: 2));
      await settle();
      expect(seen, ['2']);
      expect(mpv.stops, 1);
      expect(exo.props['af'], 'eq');
      expect(exo.volumes, [130]);
      expect(e.id, 'exo');
      expect(e.other, 'mpv');
      await e.dispose();
      expect([mpv.disposed, exo.disposed], [true, true]);
    });

    test('un motor desconocido no rompe: queda el primero', () {
      expect(make('otro').id, 'mpv');
    });
  });

  test('mpv no puede con una canción: la toma ExoPlayer', () async {
    await setUpApp('mpv');
    mpv.fails = (u) => u.endsWith('/a');
    await p.playList([song('a'), song('b')]);
    await settle();
    // Antes insistió una vez con otra dirección.
    expect(mpv.opened, hasLength(2));
    expect(exo.opened, ['http://audio.test/a']);
    expect(p.current!.id, 'a');
    expect(p.playing, isTrue);
    expect(p.error, isNull);
    // La siguiente vuelve al motor elegido.
    await p.next();
    await settle();
    expect(both.id, 'mpv');
    expect(mpv.opened.last, endsWith('/b'));
    p.dispose();
  });

  test('con ExoPlayer elegido, mpv lo respalda enseguida', () async {
    await setUpApp('exo');
    exo.fails = (_) => true;
    await p.playList([song('a')]);
    await settle();
    expect(exo.opened, hasLength(1));
    expect(mpv.opened, hasLength(1));
    expect(p.playing, isTrue);
    p.dispose();
  });

  test('una radio que un motor no entiende suena con el otro', () async {
    await setUpApp('exo');
    exo.fails = (u) => u.endsWith('m3u8');
    await p.playList([radio]);
    await settle();
    expect(mpv.opened, ['http://radio.test/vivo.m3u8']);
    expect(p.playing, isTrue);
    p.dispose();
  });

  test('si rescata varias canciones, queda para este equipo', () async {
    await setUpApp('mpv');
    mpv.fails = (_) => true;
    await p.playList([song('a'), song('b'), song('c')]);
    for (final id in ['a', 'b']) {
      await settle();
      expect(p.current!.id, id);
      expect(both.id, 'exo');
      exo.position.add(const Duration(seconds: 5));
      await settle();
      await p.next();
    }
    await settle();
    expect(settings.audioEngine, 'mpv', reason: 'la elección no se toca');
    expect(settings.startEngine, 'exo');
    // La tercera ya va directo.
    expect(mpv.opened.where((u) => u.endsWith('/c')), isEmpty);
    // Y se recuerda al volver a abrir; elegir a mano lo olvida.
    final again = Settings();
    await again.load();
    expect(again.startEngine, 'exo');
    again.setAudioEngine('mpv');
    expect(again.startEngine, 'mpv');
    p.dispose();
  });

  test('si fallan los dos, no da vueltas entre motores', () async {
    await setUpApp('mpv');
    mpv.fails = exo.fails = (_) => true;
    await p.playList([song('a')]);
    await settle();
    await settle();
    expect(p.error, isNotNull);
    expect(mpv.opened.length + exo.opened.length, lessThanOrEqualTo(4));
    p.dispose();
  });

  test('cambiar de motor en Sonido sigue la canción donde iba', () async {
    await setUpApp('mpv');
    await p.playList([song('a')]);
    await settle();
    mpv.position.add(const Duration(seconds: 40));
    await settle();
    settings.setAudioEngine('exo');
    await settle();
    exo.dur.add(const Duration(minutes: 3));
    await settle();
    expect(both.id, 'exo');
    expect(exo.opened, hasLength(1));
    expect(exo.seeks, [const Duration(seconds: 40)]);
    expect(p.playing, isTrue);

    // En pausa no arranca sola; al reproducir sigue en el mismo segundo.
    exo.position.add(const Duration(seconds: 50));
    await settle();
    await p.pause();
    settings.setAudioEngine('mpv');
    await settle();
    expect(p.playing, isFalse);
    expect(p.position.inSeconds, 50);
    final n = mpv.opened.length;
    unawaited(p.play());
    await settle();
    mpv.dur.add(const Duration(minutes: 3));
    await settle();
    expect(mpv.opened, hasLength(n + 1));
    expect(mpv.seeks.last, const Duration(seconds: 50));
    p.dispose();
  });
}
