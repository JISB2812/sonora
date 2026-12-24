// Cortes del registro del 24/12/2026: YouTube manda el primer mega y después
// contesta 403, y a ratos pide «confirmar que no sos un bot».
import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/audio_proxy.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

const _mb = 1024 * 1024;
const _bot =
    'Exception: NewPipe: PlatformException(extract, got error LOGIN_REQUIRED: '
    '"Sign in to confirm that you\'re not a bot", null, null)';

/// googlevideo de mentira: con `ok=0` entrega solo el primer mega.
class FakeYouTube {
  FakeYouTube(this.srv, this.data) {
    srv.listen((req) async {
      await req.drain<void>();
      final q = req.uri.queryParameters;
      final r = RegExp(r'(\d+)-(\d+)').firstMatch(q['range'] ?? '');
      final a = int.parse(r?[1] ?? '0'), b = int.parse(r?[2] ?? '0');
      asked.add('${q['n']}:${a ~/ _mb}');
      if (gate != null && a >= _mb) await gate!.future;
      if (req.method != 'POST' || (q['ok'] == '0' && a >= _mb)) {
        req.response.statusCode = 403;
      } else {
        req.response.headers.contentType = ContentType('audio', 'mp4');
        req.response.add(data.sublist(a, b + 1));
      }
      await req.response.close();
    });
  }
  static Future<FakeYouTube> start([int mb = 4]) async {
    final d = List<int>.generate(mb * _mb - 777, (i) => (i * 7) % 251)
      ..setAll(4, 'ftyp'.codeUnits);
    return FakeYouTube(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      d,
    );
  }

  final HttpServer srv;
  final List<int> data;
  final asked = <String>[];
  Completer<void>? gate;

  Uri url(String n, {bool ok = true, int? clen, String itag = '140'}) =>
      Uri.parse(
        'http://127.0.0.1:${srv.port}/v?n=$n&ok=${ok ? 1 : 0}&itag=$itag'
        '&clen=${clen ?? data.length}&mime=audio/mp4',
      );
}

class BlockSource extends FakeSource {
  final fails = <String, Object>{};
  final asked = <String>[];
  @override
  Future<AudioSource> audioUrl(
    String id, {
    AudioQuality quality = AudioQuality.high,
    bool skipNative = false,
  }) async {
    asked.add(id);
    final f = fails[id];
    if (f != null) throw f;
    return AudioSource(Uri.parse('http://audio.test/$id'));
  }

  @override
  Future<List<Track>> shelf(String query) async => const [];
}

class SavedDownloads extends Downloads {
  SavedDownloads(super.source, super.settings, super.db, this.saved);
  final Set<String> saved;
  @override
  String? localPath(String id) => saved.contains(id) ? '/guardadas/$id' : null;
}

/// La dirección que da YouTube, a pedido.
class RawSource extends MusicSource {
  int asked = 0;
  Object? fail;
  @override
  Future<AudioSource> resolveUrl(String id, AudioQuality quality) async {
    asked++;
    if (fail != null) throw fail!;
    return AudioSource(Uri.parse('http://audio.test/$id'));
  }
}

Track tr(String id) =>
    Track(id: id, title: id.toUpperCase(), artist: 'X', durationSec: 180);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  final px = AudioProxy.instance;
  final client = HttpClient();
  tearDown(() => px.focus(null));

  Future<List<int>> get(Uri u) async {
    final r = await (await client.getUrl(u)).close();
    return r.fold<List<int>>([], (a, b) => a..addAll(b));
  }

  group('403 a mitad de canción', () {
    late FakeYouTube yt;
    tearDown(() => yt.srv.close(force: true));

    test('cambia la dirección y el reproductor recibe todo', () async {
      yt = await FakeYouTube.start();
      var renewed = 0;
      final u = await px.wrap(
        yt.url('a', ok: false),
        const {},
        renew: () async {
          renewed++;
          return (yt.url('b'), const <String, String>{});
        },
      );
      final sw = Stopwatch()..start();
      expect(await get(u), yt.data);
      expect(renewed, 1, reason: 'los dos bloques comparten el pedido');
      expect(sw.elapsed, lessThan(const Duration(seconds: 3)));
      expect(yt.asked, isNot(contains('b:0')), reason: 'no repite lo bajado');
      expect(px.isRejected(u), isFalse);
      // Al volver a ponerla con la dirección nueva sale de memoria.
      expect(await px.wrap(yt.url('b'), const {}), u);
    });

    test('si la segunda también falla, prueba con otra', () async {
      yt = await FakeYouTube.start();
      var k = 0;
      final u = await px.wrap(
        yt.url('c', ok: false),
        const {},
        renew: () async {
          k++;
          return (yt.url('c$k', ok: k == 3), const <String, String>{});
        },
      );
      expect(await get(u), yt.data);
      expect(k, 3);
    });

    test('no mezcla el audio de otra versión', () async {
      yt = await FakeYouTube.start();
      final u = await px.wrap(
        yt.url('d', ok: false),
        const {},
        renew: () async => (yt.url('e', itag: '251'), const <String, String>{}),
      );
      await expectLater(get(u), throwsA(isA<HttpException>()));
      expect(px.isRejected(u), isTrue);
      expect(yt.asked, isNot(contains(startsWith('e:'))));
    });

    test('sin dirección nueva no insiste con la rechazada', () async {
      yt = await FakeYouTube.start();
      var k = 0;
      final u = await px.wrap(
        yt.url('f', ok: false),
        const {},
        renew: () async {
          k++;
          throw Exception(_bot);
        },
      );
      await expectLater(get(u), throwsA(isA<HttpException>()));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final n = yt.asked.length;
      // El reproductor vuelve a pedir lo que falta, como en el registro.
      for (var i = 0; i < 5; i++) {
        final q = await client.getUrl(u);
        q.headers.set(HttpHeaders.rangeHeader, 'bytes=$_mb-');
        final r = await q.close();
        expect(r.statusCode, HttpStatus.badGateway);
        await r.drain<void>();
      }
      expect(yt.asked.length, n);
      expect(k, 1);
    });

    test('la canción que se pasó de largo deja de bajarse', () async {
      yt = await FakeYouTube.start(8);
      yt.gate = Completer();
      final u = await px.wrap(yt.url('g'), const {});
      final player = HttpClient();
      final res = await (await player.getUrl(u)).close();
      res.listen((_) {}, onError: (Object _) {});
      await Future<void>.delayed(const Duration(milliseconds: 200));
      px.focus(await px.wrap(yt.url('h'), const {}));
      player.close(force: true);
      yt.gate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final g = yt.asked.where((x) => x.startsWith('g:')).length;
      expect(g, lessThan(6), reason: 'eran 8 bloques');
      // Si vuelve a sonar, se completa.
      expect((await get(u)).length, yt.data.length);
    });
  });

  group('YouTube frena los pedidos', () {
    test('no adelanta canciones hasta que pase', () async {
      final s = RawSource()..fail = Exception(_bot);
      await expectLater(s.audioUrl('a'), throwsException);
      expect(s.blocked, isTrue);
      s.prefetch('b', AudioQuality.high);
      await Future<void>.delayed(Duration.zero);
      expect(s.asked, 1);
      // Lo que se toca sí se pide, y si sale bien se levanta el freno.
      s.fail = null;
      await s.audioUrl('c');
      expect(s.blocked, isFalse);
      s.prefetch('b', AudioQuality.high);
      await Future<void>.delayed(Duration.zero);
      expect(s.asked, 3);
    });

    late FakeEngine engine;
    late BlockSource source;
    Future<PlayerController> make([Set<String> saved = const {}]) async {
      SharedPreferences.setMockInitialValues({});
      final lib = Library();
      await lib.load();
      final settings = Settings();
      await settings.load();
      source = BlockSource();
      engine = FakeEngine();
      addTearDown(engine.dispose);
      return PlayerController(
        source,
        lib,
        settings,
        SavedDownloads(source, settings, lib.db, saved),
        engine: engine,
      );
    }

    test('espera en la misma canción, pide poco y sigue sola', () async {
      final p = await make();
      fakeAsync((fa) {
        for (final i in ['a', 'b', 'c']) {
          source.fails[i] = Exception(_bot);
        }
        p.playList([tr('a'), tr('b'), tr('c')]);
        fa.elapse(const Duration(seconds: 100));
        expect(p.current!.id, 'a', reason: 'no recorre la cola fallando');
        expect(p.queue.length, 3);
        expect(p.error, contains('YouTube frenó'));
        expect(p.active, isTrue);
        expect(source.asked.length, lessThan(8));
        source.fails.clear();
        fa.elapse(const Duration(seconds: 61));
        expect(engine.opened.last, endsWith('/a'));
        expect(p.error, isNull);
      });
    });

    test('mientras tanto suena una guardada y no se pierde ninguna', () async {
      final p = await make({'c'});
      fakeAsync((fa) {
        source.fails['a'] = Exception(_bot);
        source.fails['b'] = Exception(_bot);
        p.playList([tr('a'), tr('b'), tr('c')]);
        fa.elapse(const Duration(seconds: 8));
        expect(p.current!.id, 'c');
        expect(engine.opened.last, contains('guardadas/c'));
        expect([for (final t in p.queue) t.id], ['c', 'a', 'b']);
      });
    });
  });

  test('avisos entre equipos: se reabren después de un error de red', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    final s = Settings();
    await s.load();
    final src = FakeSource();
    final engine = FakeEngine();
    final c = ConnectService(
      PlayerController(src, lib, s, Downloads(src, s, lib.db), engine: engine),
    );
    await c.start();
    final first = c.udpSocket!;
    // Un envío prohibido (sin permiso de difusión) falla igual que cuando
    // Android corta la red: Dart cierra el puerto.
    first.broadcastEnabled = false;
    first.send([1], InternetAddress('255.255.255.255'), 47812);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(c.udpSocket, isNot(same(first)));
    await Future<void>.delayed(const Duration(milliseconds: 3500));
    expect(c.udpSocket, isNotNull);
    expect(c.udpSocket, isNot(same(first)));
    c.dispose();
    await engine.dispose();
  });
}
