// Proxy de audio con red caída, servidores que no se encuentran y direcciones
// vencidas (registro del usuario, 22/12/2026: «Failed host lookup» sin fin).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/audio_proxy.dart';
import 'package:sonora/core/diag.dart';

void main() {
  final px = AudioProxy.instance;
  final client = HttpClient();
  final realLookup = AudioProxy.lookup;
  tearDown(() => AudioProxy.lookup = realLookup);

  Future<int> get(Uri u) async {
    final r = await (await client.getUrl(u)).close();
    await r.drain<void>();
    return r.statusCode;
  }

  test('proxy: precargar no borra de memoria la que suena', () async {
    var hits = 0;
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final body = List<int>.filled(2000, 7)..setAll(4, 'ftyp'.codeUnits);
    srv.listen((req) async {
      hits++;
      await req.drain<void>();
      req.response.headers.contentType = ContentType('audio', 'mp4');
      req.response.add(body);
      await req.response.close();
    });
    Uri u(String id) => Uri.parse(
      'http://127.0.0.1:${srv.port}/v?id=$id&clen=2000&mime=audio/mp4',
    );
    final px = AudioProxy.instance;
    final client = HttpClient();
    Future<void> play(Uri local) async =>
        (await (await client.getUrl(local)).close()).drain<void>();
    final x = await px.wrap(u('x'), const {});
    await play(x);
    for (final id in ['y', 'z']) {
      await play(await px.wrap(u(id), const {}));
    }
    // Se vuelve a poner «x» y se precargan otras dos.
    expect(await px.wrap(u('x'), const {}), x);
    await px.wrap(u('p1'), const {});
    await px.wrap(u('p2'), const {});
    final before = hits;
    expect(before, 3);
    await play(x);
    expect(hits, before, reason: 'sale de memoria, sin volver a bajar');
    client.close(force: true);
    await srv.close(force: true);
  });

  test('sin internet: corta rápido, lo marca y no insiste sin fin', () async {
    var lookups = 0;
    AudioProxy.lookup = (_) {
      lookups++;
      throw const SocketException('Failed host lookup');
    };
    final u = await px.wrap(
      Uri.parse('http://rr1---sn-aaa.invalid/v?clen=5000000&mime=audio/mp4'),
      const {},
    );
    final sw = Stopwatch()..start();
    expect(await get(u), HttpStatus.badGateway);
    expect(sw.elapsed, lessThan(const Duration(seconds: 8)));
    expect(px.isOffline(u), isTrue);
    final seen = lookups;
    final lines = Diag.lines.length;
    await Future<void>.delayed(const Duration(seconds: 4));
    expect(lookups, seen, reason: 'nadie sigue insistiendo de fondo');
    expect(Diag.lines.length, lines);
  });

  test('se corta la red a mitad: la descarga de fondo para sola', () async {
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    AudioProxy.lookup = (_) =>
        throw const SocketException('Failed host lookup');
    const clen = 4 * 1024 * 1024;
    var n = 0;
    srv.listen((req) async {
      await req.drain<void>();
      final res = req.response;
      if (n++ == 0) {
        res.headers.contentType = ContentType('audio', 'mp4');
        res.add(List<int>.filled(1024 * 1024, 7)..setAll(4, 'ftyp'.codeUnits));
      } else {
        // De ahí en más el audio «vive» en un servidor que no se encuentra.
        res.statusCode = 302;
        res.headers.set('location', 'http://rr1---sn-aaa.invalid/v?clen=$clen');
      }
      await res.close();
    });
    final u = await px.wrap(
      Uri.parse('http://127.0.0.1:${srv.port}/v?clen=$clen&mime=audio/mp4'),
      const {},
    );
    await expectLater(get(u), throwsA(isA<HttpException>()));
    expect(px.isOffline(u), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final lines = Diag.lines.length;
    await Future<void>.delayed(const Duration(seconds: 5));
    expect(Diag.lines.length, lines);
    await srv.close(force: true);
  });

  test('403: no insiste y avisa que hace falta otra dirección', () async {
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var n = 0;
    srv.listen((req) async {
      n++;
      await req.drain<void>();
      req.response.statusCode = 403;
      await req.response.close();
    });
    final u = await px.wrap(
      Uri.parse('http://127.0.0.1:${srv.port}/v?clen=9000&mime=audio/mp4'),
      const {},
    );
    expect(await get(u), HttpStatus.badGateway);
    expect(n, 3, reason: 'un intento por modo');
    expect(px.isRejected(u), isTrue);
    expect(px.isOffline(u), isFalse);
    await srv.close(force: true);
  });

  test('servidores alternativos para la misma canción', () {
    final u = Uri.parse(
      'https://rr1---sn-bg0e6nee.googlevideo.com/videoplayback'
      '?mn=sn-bg0e6nee%2Csn-x1x7dn7s&fvip=4&clen=10',
    );
    expect(AudioProxy.altHosts(u), [
      'rr4---sn-x1x7dn7s.googlevideo.com',
      'redirector.googlevideo.com',
    ]);
    expect(
      AudioProxy.altHosts(
        Uri.parse('https://redirector.googlevideo.com/videoplayback'),
      ),
      isEmpty,
    );
  });
}
