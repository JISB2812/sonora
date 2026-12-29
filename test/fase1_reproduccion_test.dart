// Plan 2 · fase 1, tanda A: estados, caché, fundido, silencio, volumen.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/audio_cache.dart';
import 'package:sonora/core/audio_math.dart';
import 'package:sonora/core/audio_proxy.dart';
import 'package:sonora/core/audio_tail.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/net_pool.dart';
import 'package:sonora/core/net_status.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/player_phase.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/core/shutdown.dart';

import 'cortes_v150_test.dart' show BlockSource, FakeYouTube;
import 'player_controller_test.dart' show FakeEngine;

Track song(String id, {String? album, String title = 'T'}) =>
    Track(id: id, title: title, artist: 'X', durationSec: 180, album: album);

class LoudSource extends BlockSource {
  final db = <String, double>{};
  @override
  Future<double?> loudness(String id) async => db[id];
}

class VolEngine extends FakeEngine {
  double volume = 0;
  int pauses = 0;
  @override
  Future<void> setVolume(double v) async => volume = v;
  @override
  Future<void> pause() {
    pauses++;
    return super.pause();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  late VolEngine engine;
  late PlayerController p;
  late LoudSource source;
  late Settings settings;
  late Directory dir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('sonora_f1');
    final lib = Library();
    await lib.load();
    settings = Settings();
    await settings.load();
    source = LoudSource();
    engine = VolEngine();
    p = PlayerController(
      source,
      lib,
      settings,
      Downloads(source, settings, lib.db),
      engine: engine,
      cache: AudioCache(settings, dir: dir),
    );
    await p.cache!.load();
  });
  tearDown(() async {
    expect(p.machine.illegal, isEmpty, reason: 'pasos fuera de la tabla');
    AudioProxy.instance.onComplete = null;
    await engine.dispose();
    NetStatus.metered = false;
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<void> settle([int ms = 40]) =>
      Future<void>.delayed(Duration(milliseconds: ms));
  Future<void> at(int s) async {
    engine.position.add(Duration(seconds: s));
    await settle(10);
  }

  group('estados (05.39)', () {
    test('la tabla: toda fase se puede dejar y volver a cargar', () {
      for (final f in PlayerPhase.values) {
        expect(PlayerMachine.table[f], isNotEmpty);
        if (f != PlayerPhase.loading) {
          expect(
            PlayerMachine.allowed(f, PlayerPhase.resolving),
            isTrue,
            reason: f.name,
          );
        }
      }
      expect(
        PlayerMachine.allowed(PlayerPhase.idle, PlayerPhase.playing),
        isFalse,
      );
      expect(
        PlayerMachine.allowed(PlayerPhase.failed, PlayerPhase.playing),
        isFalse,
      );
    });

    test('un paso raro queda anotado y no traba', () {
      final m = PlayerMachine();
      expect(m.go(PlayerPhase.playing), isTrue);
      expect(m.phase, PlayerPhase.playing);
      expect(m.illegal, [(PlayerPhase.idle, PlayerPhase.playing)]);
    });

    test('cargar, sonar, pausar, seguir y parar', () async {
      expect(p.phase, PlayerPhase.idle);
      await p.playList([song('a'), song('b')]);
      await settle();
      expect(p.phase, PlayerPhase.playing);
      await p.pause();
      await settle();
      expect(p.phase, PlayerPhase.paused);
      await p.play();
      await settle();
      expect(p.phase, PlayerPhase.playing);
      await p.stop();
      expect(p.phase, PlayerPhase.idle);
      expect(p.machine.trail, [
        PlayerPhase.idle,
        PlayerPhase.resolving,
        PlayerPhase.loading,
        PlayerPhase.playing,
        PlayerPhase.paused,
        PlayerPhase.playing,
        PlayerPhase.idle,
      ]);
    });

    test('corte a mitad de canción: retoma y vuelve a sonar', () async {
      await p.playList([song('a'), song('b')]);
      await settle();
      engine.dur.add(const Duration(minutes: 3));
      await at(60);
      engine.completed.add(true);
      await settle(80);
      engine.dur.add(const Duration(minutes: 3));
      await settle();
      expect(p.machine.trail, contains(PlayerPhase.dropped));
      expect(p.phase, PlayerPhase.playing);
      expect(p.current!.id, 'a');
    });

    test('YouTube frena: queda en espera y sigue activa', () async {
      source.fails['a'] = Exception('Sign in to confirm you are not a bot');
      await p.playList([song('a')]);
      await settle();
      expect(p.phase, PlayerPhase.waiting);
      expect(p.active, isTrue);
      await p.pause();
      expect(p.phase, PlayerPhase.paused);
      expect(p.active, isFalse);
    });

    test('cambiar de canción 20 veces rápido (08.58)', () async {
      final q = [for (var i = 0; i < 25; i++) song('s$i')];
      unawaited(p.playList(q));
      for (var i = 0; i < 20; i++) {
        unawaited(p.next());
        if (i % 3 == 0) await Future<void>.delayed(Duration.zero);
      }
      await settle(200);
      expect(p.current!.id, 's20');
      expect(p.phase, PlayerPhase.playing);
      expect(p.error, isNull);
      expect(engine.opened.last, endsWith('/s20'));
    });
  });

  group('silencio del final (05.29)', () {
    Uint8List fix(String n) => File('test/fixtures/$n').readAsBytesSync();
    test('lo encuentra en m4a, m4a común y webm', () {
      for (final n in ['silencio.m4a', 'silencio-comun.m4a', 'silencio.webm']) {
        final d = AudioTail.endOf(fix(n));
        expect(d, isNotNull, reason: n);
        // La música termina en 30 s; se deja 0,8 s de respiro.
        expect(d!.inMilliseconds, inInclusiveRange(30500, 32000), reason: n);
      }
    });
    test('una canción que termina con música no se toca', () {
      expect(AudioTail.endOf(fix('sin-silencio.m4a')), isNull);
      expect(AudioTail.endOf(Uint8List(100)), isNull);
      expect(AudioTail.endOf(fix('silencio.m4a').sublist(0, 9000)), isNull);
    });

    test('al llegar al silencio pasa a la siguiente', () async {
      settings.gapless = false;
      await p.playList([song('a'), song('b')]);
      await settle();
      AudioProxy.instance.onComplete!('a:high', 'audio/mp4', [
        fix('silencio.m4a'),
      ]);
      await settle(600);
      await at(29);
      expect(p.current!.id, 'a');
      await at(31);
      await settle();
      expect(p.current!.id, 'b');
      expect(p.phase, PlayerPhase.playing);
    });

    test('en la última se detiene, y sin el ajuste sigue', () async {
      p.autoRadio = false;
      await p.playList([song('a')]);
      await settle();
      AudioProxy.instance.onComplete!('a:high', 'audio/mp4', [
        fix('silencio.m4a'),
      ]);
      await settle(600);
      settings.skipSilence = false;
      await at(31);
      expect(p.phase, PlayerPhase.playing);
      settings.skipSilence = true;
      await at(32);
      await settle();
      expect(p.phase, PlayerPhase.paused);
      expect(engine.pauses, greaterThan(0));
    });
  });

  group('caché de canciones (05.41)', () {
    final block = Uint8List(1000);
    test('guarda, reconoce la calidad y sobrevive al reinicio', () async {
      final c = p.cache!;
      await c.store('a', AudioQuality.normal, 'audio/mp4', [block, block]);
      expect(c.pathOf('a', AudioQuality.high), isNull);
      expect(c.pathOf('a', AudioQuality.high, any: true), isNotNull);
      expect(File(c.pathOf('a', AudioQuality.low)!).lengthSync(), 2000);
      await c.store('a', AudioQuality.high, 'audio/webm', [block]);
      expect(c.count, 1);
      File('${dir.path}/resto.part').writeAsStringSync('x');
      final again = AudioCache(settings, dir: dir);
      await again.load();
      expect(again.pathOf('a', AudioQuality.high), endsWith('a.high.webm'));
      expect(File('${dir.path}/resto.part').existsSync(), isFalse);
      await again.clear();
      expect(dir.listSync().length, 1); // el índice
    });

    test('borra la que hace más que no suena', () {
      expect(AudioCache.pick({'a': 5, 'b': 5, 'c': 5}, maxBytes: 11), ['a']);
      expect(AudioCache.pick({'a': 1, 'b': 1, 'c': 1}, maxBytes: 99, max: 2), [
        'a',
      ]);
      expect(AudioCache.pick({'a': 1}, maxBytes: 9), isEmpty);
    });

    test('la segunda vez suena del equipo, sin pedir la dirección', () async {
      await p.playList([song('a'), song('b')]);
      await settle();
      expect(source.asked, ['a']);
      await p.cache!.store('a', AudioQuality.high, 'audio/mp4', [block]);
      await p.playList([song('a')]);
      await settle();
      expect(source.asked, ['a']);
      expect(engine.opened.last, startsWith(dir.path));
      expect(p.buffered, p.duration);
      // Si el archivo está dañado, se olvida y sigue por internet.
      engine.error.add('failed to open');
      await settle(80);
      expect(p.cache!.count, 0);
      expect(engine.opened.last, 'http://audio.test/a');
    });

    test('YouTube frena: usa una guardada de otra calidad', () async {
      await p.cache!.store('c', AudioQuality.low, 'audio/mp4', [block]);
      source.fails['a'] = Exception('not a bot');
      source.fails['b'] = Exception('not a bot');
      await p.playList([song('a')]);
      source.noteBlock(Exception('not a bot'));
      await p.playList([song('c')]);
      await settle();
      expect(engine.opened.last, startsWith(dir.path));
    });
  });

  group('proxy: zona cargada, caché y puerto (03.54, 05.59, 05.60)', () {
    final px = AudioProxy.instance;
    final client = HttpClient();
    Future<List<int>> get(Uri u, [int from = 0]) async {
      final r = await client.getUrl(u);
      r.headers.set('Range', 'bytes=$from-');
      return (await r.close()).fold<List<int>>([], (a, b) => a..addAll(b));
    }

    test('avisa una vez al completar y dice hasta dónde cargó', () async {
      final yt = await FakeYouTube.start();
      final done = <String>[];
      px.onComplete = (tag, mime, blocks) =>
          done.add('$tag ${blocks.fold(0, (s, b) => s + b.length)}');
      yt.gate = Completer();
      final u = await px.wrap(yt.url('z'), const {}, tag: 'z:high');
      expect(px.loadedTo(u, 0), isNull);
      final all = get(u);
      await settle(150);
      expect(px.loadedTo(u, 0), closeTo(.25, .01));
      expect(done, isEmpty);
      yt.gate!.complete();
      expect(await all, yt.data);
      await get(u);
      expect(px.loadedTo(u, .5), 1);
      expect(done, ['z:high ${yt.data.length}']);
      await yt.srv.close(force: true);
    });

    test('50 saltos rápidos: responde bien y no repite bloques', () async {
      final yt = await FakeYouTube.start(6);
      final u = await px.wrap(yt.url('s'), const {});
      final jobs = <Future<void>>[];
      for (var i = 0; i < 50; i++) {
        final from = (i * 7919 * 131) % (yt.data.length - 1);
        jobs.add(() async {
          final req = await client.getUrl(u);
          req.headers.set('Range', 'bytes=$from-');
          final res = await req.close();
          expect(res.statusCode, 206);
          if (i % 5 == 0) {
            final b = await res.fold<List<int>>([], (a, b) => a..addAll(b));
            expect(b.length, yt.data.length - from);
            expect(b.first, yt.data[from]);
          } else {
            // El reproductor corta y salta a otro lado.
            await res.first;
          }
        }());
        if (i % 10 == 0) await settle(5);
      }
      await Future.wait(jobs).timeout(const Duration(seconds: 20));
      expect(yt.asked.length, yt.asked.toSet().length);
      expect(yt.asked.length, lessThanOrEqualTo(6));
      await yt.srv.close(force: true);
    });

    test('al cerrar libera el puerto y puede volver a abrir', () async {
      final yt = await FakeYouTube.start();
      await px.wrap(yt.url('q'), const {});
      final port = px.port!;
      await px.close();
      expect(px.port, isNull);
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
      await s.close();
      final u = await px.wrap(yt.url('q'), const {});
      expect((await get(u)).length, yt.data.length);
      await yt.srv.close(force: true);
    });
  });

  test('cierre ordenado: en orden, con tope y una sola vez (05.60)', () async {
    Shutdown.reset();
    final log = <String>[];
    Shutdown.add('a', () => log.add('a'));
    Shutdown.add('b', () => throw Exception('x'));
    Shutdown.add('c', () => Completer<void>().future);
    Shutdown.add('d', () async => log.add('d'));
    final sw = Stopwatch()..start();
    await Future.wait([Shutdown.run(), Shutdown.run()]);
    expect(log, ['a', 'd']);
    expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
    Shutdown.reset();
  });

  group('fundido y volumen (05.28, 05.30)', () {
    test('fundido según la canción', () {
      double f(bool same, [String? a, String? b]) =>
          AudioMath.smartFade(8, sameAlbum: same, a: a, b: b);
      expect(f(true, 'Rock', 'Rock'), 0);
      expect(f(false), 8);
      expect(f(false, 'Rock', 'Rock'), 8);
      expect(f(false, 'Rock', 'Reggaetón'), 4);
      expect(f(false, 'Rock', 'Clásica'), 3);
      expect(AudioMath.smartFade(0, sameAlbum: false), 0);
    });

    test('mismo disco: entra sin fundido; otro disco: con fundido', () async {
      settings
        ..crossfadeSec = 6
        ..normalize = false;
      await p.playList([song('a', album: 'A'), song('b', album: 'A')]);
      await settle();
      engine.dur.add(const Duration(minutes: 3));
      await at(178); // mismo disco: no baja el volumen al final
      expect(engine.volume, 100);
      await p.playList([song('a', album: 'A'), song('b', album: 'B')]);
      await settle();
      engine.dur.add(const Duration(minutes: 3));
      await at(10);
      await at(178);
      expect(engine.volume, lessThan(80));
    });

    test('volumen por disco: igual para todas desde que se mide', () async {
      settings.normalize = true;
      p.albumPace = Duration.zero;
      source.db.addAll({'a': 6, 'b': 0, 'c': 3});
      final q = [for (final i in 'abc'.split('')) song(i, album: 'A')];
      await p.playList(q);
      await settle();
      expect(engine.volume, closeTo(100 * AudioMath.normalizeFactor(6), .5));
      await p.next();
      await settle();
      final mean = AudioMath.albumLoudness([6, 0, 3])!;
      expect(engine.volume, closeTo(100 * AudioMath.normalizeFactor(mean), .5));
      final v = engine.volume;
      await p.next();
      await settle();
      expect(engine.volume, v);
      expect(mean, closeTo(3.7, .1));
    });

    test('la canción recuerda su disco', () {
      final t = Track.fromJson(song('a', album: 'MPREb_1').toJson());
      expect(t.album, 'MPREb_1');
      expect(Track.fromJson(song('a').toJson()).album, isNull);
    });
  });

  test('calidad según la red (05.42)', () {
    settings.quality = AudioQuality.high;
    expect(settings.playQuality, AudioQuality.high);
    NetStatus.metered = true;
    expect(settings.playQuality, AudioQuality.normal);
    settings.mobileQuality = AudioQuality.high;
    expect(settings.playQuality, AudioQuality.high);
    settings
      ..quality = AudioQuality.low
      ..mobileQuality = AudioQuality.normal;
    expect(settings.playQuality, AudioQuality.low);
  });

  test('pausa si nadie toca nada (05.56)', () async {
    p.idleLimit = const Duration(milliseconds: 150);
    await p.playList([song('a')]);
    await settle();
    await at(1);
    expect(p.playing, isTrue);
    await settle(80);
    p.touch();
    await settle(100);
    await at(2);
    expect(p.playing, isTrue, reason: 'alguien tocó algo');
    await settle(160);
    await at(3);
    await settle();
    expect(p.playing, isFalse);
    expect(p.lastNotice.value!.message, contains('¿Seguís ahí?'));
    await p.play();
    await settle();
    await at(4);
    expect(p.playing, isTrue);
  });

  test('tope de pedidos: 6 a la vez y las portadas dejan lugar', () async {
    final pool = NetPool(limit: 6);
    var now = 0, top = 0, topImg = 0, img = 0;
    final c = PooledClient(
      MockClient((r) async {
        final i = NetPool.isImage(r.url);
        now++;
        if (i) img++;
        if (now > top) top = now;
        if (img > topImg) topImg = img;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        now--;
        if (i) img--;
        if (r.url.path == '/mal') throw http.ClientException('x');
        return http.Response('ok', 200);
      }),
      pool,
    );
    final order = <String>[];
    await Future.wait([
      for (var i = 0; i < 20; i++)
        c.get(Uri.parse('https://i.ytimg.com/$i')).then((_) => order.add('i')),
      for (var i = 0; i < 6; i++)
        c
            .get(Uri.parse('https://music.youtube.com/${i == 0 ? 'mal' : i}'))
            .then((_) => order.add('m'), onError: (_) => order.add('m')),
    ]);
    expect(top, 6);
    expect(topImg, lessThanOrEqualTo(4));
    expect(pool.active, 0);
    expect(order.lastIndexOf('m'), lessThan(18), reason: 'buscar va primero');
  });
}
