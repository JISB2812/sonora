// Fallas corregidas en v1.40: cada prueba reproduce una que cortaba, saltaba
// o dejaba «cargando» la música.
// ignore_for_file: close_sinks

import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' show Media;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/audio_handler.dart';
import 'package:sonora/core/audio_proxy.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';

import 'player_controller_test.dart' show FakeEngine;

class Engine2 extends FakeEngine {
  final flags = <bool>[];
  int pauses = 0;

  @override
  Future<void> open(Media media, {bool play = true}) {
    flags.add(play);
    return super.open(media, play: play);
  }

  @override
  Future<void> pause() {
    pauses++;
    return super.pause();
  }
}

/// Fuente con demoras y fallos a pedido.
class SlowSource extends MusicSource {
  final gates = <String, Completer<void>>{};
  final fails = <String, Object>{};
  final urls = <String, Uri>{};
  int asked = 0;
  Completer<List<Track>>? relatedGate;

  @override
  Future<AudioSource> audioUrl(
    String id, {
    AudioQuality quality = AudioQuality.high,
    bool skipNative = false,
  }) async {
    asked++;
    await gates[id]?.future;
    final f = fails[id];
    if (f != null) throw f;
    return AudioSource(urls[id] ?? Uri.parse('http://audio.test/$id'));
  }

  @override
  void prefetch(String id, AudioQuality quality) {}
  @override
  Future<double?> loudness(String id) async => null;
  @override
  Future<List<Track>> shelf(String query) async => const [];
  @override
  Future<List<Track>> related(Track t) =>
      relatedGate?.future ?? Future.value(const []);
}

Track tr(String id) =>
    Track(id: id, title: id.toUpperCase(), artist: 'X', durationSec: 180);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // El proxy necesita HTTP de verdad (Flutter lo simula en las pruebas).
  HttpOverrides.global = null;
  late Engine2 engine;
  late SlowSource source;
  late PlayerController p;
  late Library lib;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    lib = Library();
    await lib.load();
    final settings = Settings();
    await settings.load();
    source = SlowSource();
    engine = Engine2();
    p = PlayerController(
      source,
      lib,
      settings,
      Downloads(source, settings, lib.db),
      engine: engine,
    );
  });
  tearDown(() => engine.dispose());

  Future<void> settle([int ms = 50]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  test('la posición de la canción anterior no se cuela en la nueva', () async {
    await p.playList([tr('a'), tr('b')]);
    await settle();
    engine.position.add(const Duration(seconds: 120));
    await settle();
    source.gates['b'] = Completer();
    unawaited(p.next());
    await settle();
    // El motor aún tiene la «a»: se la calla y sus eventos no cuentan.
    expect(engine.pauses, greaterThan(0));
    engine.position.add(const Duration(seconds: 121));
    await settle();
    expect(p.current!.id, 'b');
    expect(p.position, Duration.zero);
    source.gates['b']!.complete();
    await settle();
    expect(engine.opened.last, endsWith('/b'));
    expect(engine.seeks, isEmpty);
  });

  test('pausar mientras carga se respeta al terminar de cargar', () async {
    source.gates['a'] = Completer();
    unawaited(p.playList([tr('a')]));
    await settle();
    expect(p.active, isTrue);
    await p.togglePlay();
    source.gates['a']!.complete();
    await settle();
    expect(engine.flags.last, isFalse);
    expect(p.active, isFalse);
    await p.togglePlay();
    await settle();
    expect(p.playing, isTrue);
  });

  test('un fallo viejo no salta la canción que se eligió después', () async {
    source.fails['a'] = Exception('Video unavailable');
    await p.playList([tr('a'), tr('z')]);
    await settle(200);
    expect(p.error, isNotNull);
    // Misma posición en la cola (0), otra lista, y tarda en cargar.
    source.gates['b'] = Completer();
    unawaited(p.playList([tr('b'), tr('c')]));
    await settle(4300);
    expect(p.current!.id, 'b');
    source.gates['b']!.complete();
    await settle();
    expect(engine.opened.last, endsWith('/b'));
  });

  test('sin internet espera en la misma canción y sigue sola', () {
    fakeAsync((fa) {
      source.fails['a'] = Exception('Failed host lookup: youtube.com');
      p.playList([tr('a'), tr('b'), tr('c')]);
      fa.elapse(const Duration(seconds: 8));
      expect(p.current!.id, 'a');
      expect(p.error, contains('Sin internet'));
      expect(p.active, isTrue);
      source.fails.clear();
      fa.elapse(const Duration(seconds: 4));
      expect(engine.opened.last, endsWith('/a'));
      expect(p.error, isNull);
    });
  });

  test('tras 3 fallos seguidos para, conserva la cola y deja reintentar', () {
    fakeAsync((fa) {
      final q = [for (final i in 'abcdef'.split('')) tr(i)];
      for (final t in q) {
        source.fails[t.id] = Exception('HTTP 403');
      }
      p.playList(q);
      fa.elapse(const Duration(minutes: 2));
      expect(p.current!.id, 'c');
      expect(p.active, isFalse);
      expect(p.error, contains('3 canciones seguidas'));
      source.fails.clear();
      p.togglePlay();
      fa.elapse(const Duration(seconds: 1));
      expect(engine.opened.last, endsWith('/c'));
      expect(p.playing, isTrue);
    });
  });

  test('vigilante: «reproduciendo» sin avanzar cuenta como fallo', () {
    fakeAsync((fa) {
      p.playList([tr('a')]);
      fa.elapse(const Duration(seconds: 2));
      expect(p.playing, isTrue);
      final before = source.asked;
      fa.elapse(const Duration(seconds: 15));
      expect(source.asked, greaterThan(before));
    });
  });

  test('la radio que llega tarde no pisa lo que se eligió', () async {
    await p.playList([tr('a')]);
    await settle();
    source.relatedGate = Completer();
    engine.completed.add(true);
    await settle();
    await p.playList([tr('b')]);
    await settle();
    source.relatedGate!.complete([tr('r1')]);
    await settle();
    expect(p.current!.id, 'b');
    expect(p.queue.length, 1);
  });

  test('mover la barra de una sesión recuperada empieza desde ahí', () async {
    lib.saveSession([tr('a')], 0, 30);
    final settings = Settings();
    await settings.load();
    final e2 = Engine2();
    final p2 = PlayerController(
      source,
      lib,
      settings,
      Downloads(source, settings, lib.db),
      engine: e2,
    );
    await p2.seek(const Duration(seconds: 90));
    unawaited(p2.togglePlay());
    await settle();
    e2.dur.add(const Duration(seconds: 180));
    await settle();
    expect(e2.seeks, [const Duration(seconds: 90)]);
    await e2.dispose();
  });

  test('se corta internet a mitad de canción: espera sin saltar', () async {
    final real = AudioProxy.lookup;
    AudioProxy.lookup = (_) =>
        throw const SocketException('Failed host lookup');
    addTearDown(() => AudioProxy.lookup = real);
    final local = await AudioProxy.instance.wrap(
      Uri.parse('http://rr1---sn-aaa.invalid/v?clen=5000000&mime=audio/mp4'),
      const {},
    );
    source.urls['a'] = local;
    await p.playList([tr('a'), tr('b')]);
    engine.dur.add(const Duration(seconds: 180));
    engine.position.add(const Duration(seconds: 62));
    await settle();
    // mpv pide lo que sigue, el proxy no llega a YouTube y mpv «termina».
    final c = HttpClient();
    await (await (await c.getUrl(local)).close()).drain<void>();
    c.close(force: true);
    engine.completed.add(true);
    await settle(200);
    expect(p.current!.id, 'a');
    expect(p.error, contains('Sin internet'));
    expect(p.position, const Duration(seconds: 62));
    expect(p.active, isTrue);
    await p.pause();
    expect(p.active, isFalse);
  });

  test('Android: entre canciones no se avisa «en pausa»', () {
    fakeAsync((fa) {
      final h = SonoraAudioHandler(p, lib, source);
      final states = <bool>[];
      h.playbackState.listen((s) => states.add(s.playing));
      p.playList([tr('a'), tr('b')]);
      fa.elapse(const Duration(milliseconds: 100));
      engine.position.add(const Duration(seconds: 179));
      fa.elapse(const Duration(milliseconds: 100));
      states.clear();
      source.gates['b'] = Completer();
      // mpv avisa «no suena» y recién después «terminó».
      engine.playing.add(false);
      fa.elapse(const Duration(milliseconds: 10));
      engine.completed.add(true);
      fa.elapse(const Duration(seconds: 6));
      expect(p.current!.id, 'b');
      expect(states, isNot(contains(false)));
      // Una pausa de verdad sí se avisa enseguida.
      p.pause();
      fa.elapse(const Duration(milliseconds: 10));
      expect(h.playbackState.value.playing, isFalse);
    });
  });
}
