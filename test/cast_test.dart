import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/cast/cast_discovery.dart';
import 'package:sonora/core/cast/cast_protocol.dart';
import 'package:sonora/core/cast/cast_server.dart';
import 'package:sonora/core/cast/cast_service.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

/// Un Chromecast de mentira: habla el protocolo real por TLS, baja el audio
/// como la TV y se puede manejar desde la prueba.
class FakeCast {
  FakeCast._(this._server) {
    _server.listen(_accept, onError: (Object _) {});
  }

  static Future<FakeCast> start() async {
    // El certificado se genera en el momento: no se guarda ninguna clave.
    final dir = await Directory.systemTemp.createTemp('cast');
    final r = await Process.run('openssl', [
      ...['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2'],
      ...['-subj', '/CN=cast', '-keyout', '${dir.path}/k', '-out'],
      '${dir.path}/c',
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    final ctx = SecurityContext()
      ..useCertificateChain('${dir.path}/c')
      ..usePrivateKey('${dir.path}/k');
    await dir.delete(recursive: true);
    return FakeCast._(
      await SecureServerSocket.bind(InternetAddress.loopbackIPv4, 0, ctx),
    );
  }

  final SecureServerSocket _server;
  final _socks = <SecureSocket>[];
  final loads = <Map<String, dynamic>>[];
  final got = <String>[];
  final bodies = <int>[];
  bool rejectLoads = false;
  bool fetch = true;
  bool running = false;
  double level = 0.4;
  int _media = 0;
  String state = 'IDLE';
  double time = 0;
  int connections = 0;

  CastDevice get device => CastDevice(
    id: 'x',
    name: 'Living',
    host: '127.0.0.1',
    port: _server.port,
  );

  void _accept(SecureSocket s) {
    connections++;
    _socks.add(s);
    final f = CastFramer();
    s.done.then((_) {}, onError: (Object _) {});
    s.listen((d) {
      for (final m in f.add(d)) {
        _on(s, m);
      }
    }, onError: (Object _) {});
  }

  void _say(SecureSocket s, String ns, String from, Map<String, Object?> m) =>
      s.add(CastMessage(from, '*', ns, jsonEncode(m)).encode());

  void _all(String ns, String from, Map<String, Object?> m) {
    for (final s in _socks) {
      _say(s, ns, from, m);
    }
  }

  Map<String, Object?> _receiver([Object? id]) => {
    'type': 'RECEIVER_STATUS',
    'requestId': id ?? 0,
    'status': {
      'volume': {'level': level, 'muted': false},
      if (running)
        'applications': [
          {'appId': kDefaultReceiver, 'sessionId': 's1', 'transportId': 't1'},
        ],
    },
  };

  Map<String, Object?> _status({
    Object? id,
    String? idle,
    bool full = true,
  }) => {
    'type': 'MEDIA_STATUS',
    'requestId': id ?? 0,
    'status': [
      if (_media > 0)
        {
          'mediaSessionId': _media,
          'playerState': state,
          'currentTime': time,
          'idleReason': ?idle,
          if (full)
            'media': {'contentId': loads.last['contentId'], 'duration': 180},
        },
    ],
  };

  Future<void> _on(SecureSocket s, CastMessage m) async {
    final j = m.json;
    final id = j['requestId'];
    if (m.namespace == CastNs.heartbeat) return;
    got.add('${j['type']}');
    switch (j['type']) {
      case 'LAUNCH':
        running = true;
        _say(s, CastNs.receiver, kPlatformReceiver, _receiver(id));
      case 'SET_VOLUME':
        final l = (j['volume'] as Map)['level'];
        if (l != null) level = (l as num).toDouble();
        _all(CastNs.receiver, kPlatformReceiver, _receiver(id));
      case 'STOP':
        running = false;
        _all(CastNs.receiver, kPlatformReceiver, _receiver(id));
      case 'GET_STATUS' when m.destination == kPlatformReceiver:
        _say(s, CastNs.receiver, kPlatformReceiver, _receiver(id));
      case 'GET_STATUS':
        _say(s, CastNs.media, 't1', _status(id: id, full: false));
      case 'LOAD':
        final media = (j['media'] as Map).cast<String, dynamic>();
        loads.add({...media, 'at': j['currentTime']});
        if (rejectLoads) {
          _say(s, CastNs.media, 't1', {'type': 'LOAD_FAILED', 'requestId': id});
          return;
        }
        if (fetch) {
          // Como la página del receptor: pedazo por pedazo y con Origin.
          final c = HttpClient();
          final q = await c.getUrl(Uri.parse(media['contentId'] as String));
          q.headers
            ..set('Origin', 'https://www.gstatic.com')
            ..set('Range', 'bytes=0-');
          final r = await q.close();
          expect(r.headers.value('access-control-allow-origin'), '*');
          expect(r.headers.contentType?.mimeType, media['contentType']);
          bodies.add(await r.fold(0, (a, b) => a + b.length));
          c.close();
        }
        _media++;
        time = (j['currentTime'] as num).toDouble();
        state = j['autoplay'] == true ? 'PLAYING' : 'PAUSED';
        _say(s, CastNs.media, 't1', _status(id: id));
      case 'PLAY' || 'PAUSE' || 'SEEK':
        if (j['type'] == 'PLAY') state = 'PLAYING';
        if (j['type'] == 'PAUSE') state = 'PAUSED';
        if (j['type'] == 'SEEK') time = (j['currentTime'] as num).toDouble();
        _all(CastNs.media, 't1', _status(id: id, full: false));
    }
  }

  void push(String to, {double? at, String? idle}) {
    state = to;
    time = at ?? time;
    _all(CastNs.media, 't1', _status(idle: idle, full: false));
  }

  void finish() => push('IDLE', at: 0, idle: 'FINISHED');

  void otherApp() {
    running = false;
    _all(CastNs.receiver, kPlatformReceiver, _receiver());
  }

  void cut() {
    for (final s in _socks) {
      s.destroy();
    }
    _socks.clear();
  }

  Future<void> close() async {
    cut();
    await _server.close();
  }
}

/// Audio de internet de mentira, con soporte de rangos.
class NetSource extends FakeSource {
  NetSource(this.base);
  final Uri base;
  List<Track> more = const [];

  @override
  Future<AudioSource> audioUrl(
    String id, {
    AudioQuality quality = AudioQuality.high,
    bool skipNative = false,
  }) async => AudioSource(base.resolve('/$id'), const {'User-Agent': 'prueba'});

  @override
  Future<List<Track>> related(Track t) async => more;
}

const a = Track(id: 'a', title: 'A', artist: 'X', durationSec: 180);
const b = Track(id: 'b', title: 'B', artist: 'Y', durationSec: 180);
const c = Track(id: 'c', title: 'C', artist: 'Z', durationSec: 180);

void main() {
  group('protocolo', () {
    test('un mensaje vuelve igual, también con acentos y largo', () {
      final m = CastMessage('yo', 'ella', 'urn:x', 'ñandú ' * 100);
      final e = m.encode();
      expect(ByteData.sublistView(e).getUint32(0), e.length - 4);
      final r = CastMessage.decode(e.sublist(4));
      expect(
        [r.source, r.destination, r.namespace, r.body],
        [m.source, m.destination, m.namespace, m.body],
      );
    });

    test('junta mensajes partidos y pegados', () {
      final one = const CastMessage('a', 'b', 'n', '{"x":1}').encode();
      final all = [...one, ...one];
      final f = CastFramer();
      expect(f.add(all.sublist(0, 3)), isEmpty);
      expect(f.add(all.sublist(3, one.length + 5)), hasLength(1));
      expect(f.add(all.sublist(one.length + 5)).single.json, {'x': 1});
    });

    test('rechaza mensajes dañados o enormes', () {
      expect(
        () => CastFramer().add([0x7f, 0, 0, 0]),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CastMessage.decode(Uint8List.fromList([0x12, 50, 1])),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('descubrimiento', () {
    List<int> label(String s) => [
      for (final p in s.split('.')) ...[p.length, ...utf8.encode(p)],
    ];
    List<int> rr(List<int> name, int type, List<int> data) => [
      ...name,
      ...[0, type, 0, 1, 0, 0, 0, 120, 0, data.length],
      ...data,
    ];

    test('lee nombre, modelo, dirección y puerto', () {
      // La respuesta usa punteros (0xC0 0x0C = el nombre del comienzo).
      final service = [...label('_googlecast._tcp.local'), 0];
      final inst = [...label('Chromecast-abc'), 0xC0, 12];
      final host = [...label('abc.local'), 0];
      final txt = [
        for (final s in [
          'id=abc',
          'fn=TV del living',
          'md=Chromecast',
          'ca=5',
        ]) ...[s.length, ...utf8.encode(s)],
      ];
      final d = Uint8List.fromList([
        ...[0, 0, 0x84, 0, 0, 0, 0, 1, 0, 0, 0, 3],
        ...rr(service, 12, inst),
        ...rr(inst, 16, txt),
        ...rr(inst, 33, [0, 0, 0, 0, 0x1f, 0x49, ...host]),
        ...rr(host, 1, [192, 168, 1, 40]),
      ]);
      final x = CastDiscovery.parse(d, '192.168.1.99').single;
      expect(
        [x.id, x.name, x.model, x.host, x.port, x.hasScreen],
        ['abc', 'TV del living', 'Chromecast', '192.168.1.40', 8009, true],
      );
      // Cortado en cualquier punto no rompe nada.
      for (var n = 0; n < d.length; n++) {
        CastDiscovery.parse(d.sublist(0, n), '192.168.1.99');
      }
    });

    test('un paquete que se apunta a sí mismo no cuelga', () {
      final d = Uint8List.fromList([
        ...[0, 0, 0x84, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0xC0, 12],
        ...[0, 33, 0, 1, 0, 0, 0, 1, 0, 0],
      ]);
      expect(CastDiscovery.parse(d, '10.0.0.1'), isEmpty);
    });
  });

  test('rangos del servidor de audio', () {
    expect(CastServer.parseRange(null, 100), (0, 99, false));
    expect(CastServer.parseRange('bytes=0-', 100), (0, 99, true));
    expect(CastServer.parseRange('bytes=10-19', 100), (10, 19, true));
    expect(CastServer.parseRange('bytes=90-500', 100), (90, 99, true));
    expect(CastServer.parseRange('bytes=-5', 100), (95, 99, true));
    expect(CastServer.parseRange('bytes=100-', 100), isNull);
  });

  group('con un Chromecast simulado', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late FakeCast tv;
    late HttpServer net;
    late FakeEngine engine;
    late PlayerController p;
    late NetSource source;
    late CastService cast;

    setUp(() async {
      HttpOverrides.global = null;
      SharedPreferences.setMockInitialValues({});
      final lib = Library();
      await lib.load();
      final settings = Settings();
      await settings.load();
      net = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      net.listen((r) async {
        final x = CastServer.parseRange(r.headers.value('range'), 5000)!;
        r.response
          ..statusCode = x.$3 ? 206 : 200
          ..contentLength = x.$2 - x.$1 + 1
          ..headers.set('content-type', 'audio/mp4')
          ..add(List.filled(x.$2 - x.$1 + 1, 7));
        await r.response.close();
      });
      source = NetSource(Uri.parse('http://127.0.0.1:${net.port}'));
      engine = FakeEngine();
      p = PlayerController(
        source,
        lib,
        settings,
        Downloads(source, settings, lib.db),
        engine: engine,
      );
      cast = CastService(p);
      tv = await FakeCast.start();
    });

    tearDown(() async {
      await p.detachRemote(resumeHere: false);
      cast.dispose();
      await tv.close();
      await net.close(force: true);
      engine.dispose();
    });

    Future<void> until(bool Function() ok, String what) async {
      final sw = Stopwatch()..start();
      while (!ok()) {
        if (sw.elapsed > const Duration(seconds: 8)) fail('no pasó: $what');
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    Future<void> play(List<Track> q, {int start = 0}) async {
      await p.playList(q, start: start);
      await cast.connectTo(tv.device);
      await until(() => p.isRemote && !p.loading && p.playing, 'sonar');
    }

    test('pasa la música a la TV y la TV baja el audio de aquí', () async {
      await p.playList([a, b], start: 1);
      engine.position.add(const Duration(seconds: 42));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await cast.connectTo(tv.device);
      await until(() => !p.loading && p.playing, 'sonar');
      expect(cast.connected?.name, 'Living');
      expect(p.remoteName, 'Living');
      final l = tv.loads.single;
      expect((l['metadata'] as Map)['title'], 'B');
      expect(l['at'], 42);
      expect(tv.bodies, [5000]);
      expect(p.duration, const Duration(minutes: 3));
      expect(p.position.inSeconds, 42);
      expect(p.volume, closeTo(40, .01));
    });

    test('pausa, reanuda, busca y cambia el volumen', () async {
      await play([a]);
      await p.togglePlay();
      expect(p.playing, isFalse);
      await until(() => tv.state == 'PAUSED', 'pausa en la TV');
      await p.togglePlay();
      await until(() => tv.state == 'PLAYING', 'seguir en la TV');
      await p.seek(const Duration(seconds: 90));
      await until(() => tv.time == 90, 'salto en la TV');
      expect(p.position.inSeconds, 90);
      await p.setVolume(70);
      await until(() => (tv.level - .7).abs() < .001, 'volumen de la TV');
      expect(p.volume, 70);
    });

    test('al terminar pasa a la siguiente y cuenta en el historial', () async {
      await play([a, b]);
      tv.push('PLAYING', at: 179);
      tv.finish();
      await until(() => tv.loads.length == 2 && !p.loading, 'la segunda');
      expect(p.current, b);
      expect(p.library.history.first, b);
    });

    test('un fin a mitad de canción retoma en el mismo segundo', () async {
      await play([a, b]);
      tv.push('PLAYING', at: 60);
      await until(() => p.position.inSeconds == 60, 'posición');
      tv.finish();
      await until(() => tv.loads.length == 2 && !p.loading, 'reintento');
      expect(p.current, a);
      expect(tv.loads.last['at'], closeTo(60, 1));
    });

    test('repetir una y repetir todas', () async {
      await play([a, b], start: 1);
      p.cycleRepeat();
      final first = p.repeat;
      expect(first, isNot(LoopMode.off));
      tv.push('PLAYING', at: 179);
      tv.finish();
      await until(() => tv.loads.length == 2 && !p.loading, 'repetir');
      expect(p.current, first == LoopMode.one ? b : a);
    });

    test('al terminar la cola sigue con parecidas', () async {
      source.more = const [a, c];
      await play([a]);
      tv.push('PLAYING', at: 179);
      tv.finish();
      await until(() => tv.loads.length == 2 && !p.loading, 'radio');
      expect(p.queue, [a, c]);
      expect(p.current, c);
    });

    test('pausar desde el control de la TV se refleja aquí', () async {
      await play([a]);
      tv.push('PAUSED', at: 30);
      await until(() => !p.playing, 'pausa');
      expect(p.position.inSeconds, 30);
    });

    test('agregar y sacar de la cola no corta lo que suena', () async {
      await play([a]);
      p.addToQueue(b);
      p.playNext(c);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(tv.loads, hasLength(1));
      await p.next();
      await until(() => tv.loads.length == 2 && !p.loading, 'siguiente');
      expect(p.current, c);
      expect(p.queue, [a, c, b]);
    });

    test('dos saltos seguidos: suena la última pedida', () async {
      await play([a, b, c]);
      unawaited(p.next());
      await p.jumpTo(2);
      await until(() => p.current == c && !p.loading, 'la tercera');
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(p.current, c);
      expect((tv.loads.last['metadata'] as Map)['title'], 'C');
    });

    test('se corta la red: retoma el control sin cortar la música', () async {
      await play([a]);
      tv.cut();
      await until(() => tv.connections == 2, 'reconectar');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(p.isRemote, isTrue);
      expect(tv.loads, hasLength(1));
      await p.pause();
      await until(() => tv.state == 'PAUSED', 'pausa en la TV');
    });

    test('si abren otra app en la TV, la música queda aquí en pausa', () async {
      await play([a, b]);
      tv.push('PLAYING', at: 50);
      await until(() => p.position.inSeconds == 50, 'posición');
      final opened = engine.opened.length;
      tv.otherApp();
      await until(() => !p.isRemote, 'soltar');
      expect(p.playing, isFalse);
      expect(p.current, a);
      expect(p.position.inSeconds, 50);
      expect(engine.opened, hasLength(opened));
      expect(cast.connected, isNull);
      expect(p.lastNotice.value?.message, contains('Living'));
    });

    test('volver a este equipo cierra la TV y sigue donde iba', () async {
      p.volume = 85;
      await play([a]);
      tv.push('PLAYING', at: 70);
      await until(() => p.position.inSeconds == 70, 'posición');
      await p.detachRemote();
      expect(tv.running, isFalse);
      expect(p.volume, 85);
      expect(engine.opened.last, contains('/a'));
    });

    test('la TV no llega a este equipo: avisa y no recorre la cola', () async {
      tv
        ..rejectLoads = true
        ..fetch = false;
      await p.playList([a, b, c]);
      await cast.connectTo(tv.device);
      await until(() => p.error != null, 'aviso');
      expect(p.error, contains('misma Wi-Fi'));
      expect(p.current, a);
      expect(p.playing, isFalse);
      expect(tv.loads, hasLength(2));
    });

    test('sin nada en la cola conecta y después suena', () async {
      await cast.connectTo(tv.device);
      expect(p.isRemote, isTrue);
      await p.playTrack(a);
      await until(() => p.playing && !p.loading, 'sonar');
      expect(tv.loads, hasLength(1));
    });

    test('un equipo apagado da un error claro', () async {
      final d = tv.device;
      await tv.close();
      await expectLater(cast.connectTo(d), throwsA(isA<Exception>()));
      expect(p.isRemote, isFalse);
      expect(cast.connectingTo, isNull);
      expect(cast.connected, isNull);
    });
  });
}
