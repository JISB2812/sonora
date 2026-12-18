import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'dart:typed_data';

import 'package:sonora/core/audio_proxy.dart';

/// Servidor falso tipo googlevideo: solo acepta POST con &range=a-b.
Future<HttpServer> fakeUpstream(List<int> data) async {
  final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  s.listen((req) async {
    final r = RegExp(r'(\d+)-(\d+)')
        .firstMatch(req.uri.queryParameters['range'] ?? '');
    if (req.method != 'POST' || r == null) {
      req.response.statusCode = 403;
      await req.response.close();
      return;
    }
    await req.drain<void>();
    final a = int.parse(r[1]!), b = int.parse(r[2]!);
    req.response.add(data.sublist(a, b + 1));
    await req.response.close();
  });
  return s;
}

void main() {
  test('proxy convierte GET+Range en POST+&range por bloques', () async {
    final data = List<int>.generate(2500000, (i) => i % 251);
    data.setRange(0, 8, [0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70]); // 'ftyp'
    final up = await fakeUpstream(data);
    final src = Uri.parse(
      'http://127.0.0.1:${up.port}/videoplayback?clen=${data.length}&mime=audio%2Fmp4&c=VISIONOS',
    );
    final local = await AudioProxy.instance.wrap(src, {'User-Agent': 'x'});
    final c = HttpClient();
    // Completo
    final r1 = await (await c.getUrl(local)).close();
    final all = await r1.fold<List<int>>([], (a, b) => a..addAll(b));
    expect(r1.statusCode, 200);
    expect(all.length, data.length);
    expect(all.sublist(1048570, 1048580), data.sublist(1048570, 1048580));
    // Rango (seek)
    final q = await c.getUrl(local);
    q.headers.set(HttpHeaders.rangeHeader, 'bytes=2000000-');
    final r2 = await q.close();
    final part = await r2.fold<List<int>>([], (a, b) => a..addAll(b));
    expect(r2.statusCode, 206);
    expect(part.length, data.length - 2000000);
    expect(part.first, data[2000000]);
    await up.close(force: true);
  });

  test('UMP: extrae solo las partes MEDIA', () {
    // [tipo 20 len 2 'hh'] [tipo 21 len 4: cabecera 0x00 + 'abc'] [tipo 21 len 3: 0x00 + 'de']
    final ump = Uint8List.fromList([
      20,
      2,
      104,
      104,
      21,
      4,
      0,
      97,
      98,
      99,
      21,
      3,
      0,
      100,
      101,
    ]);
    expect(String.fromCharCodes(AudioProxy.decodeUmp(ump)), 'abcde');
  });

  test('UMP: enteros de 2 bytes', () {
    final payload = List<int>.filled(100, 7);
    // tamaño 101 = 0x80 | (101 % 64), 101 ~/ 64
    final ump = Uint8List.fromList([
      21,
      0x80 | (101 % 64),
      101 ~/ 64,
      0,
      ...payload,
    ]);
    expect(AudioProxy.decodeUmp(ump).length, 100);
  });

  test('detecta si los bytes son audio', () {
    expect(
      AudioProxy.looksLikeMedia([0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70]),
      isTrue,
    );
    expect(AudioProxy.looksLikeMedia([0x1A, 0x45, 0xDF, 0xA3]), isTrue);
    expect(AudioProxy.looksLikeMedia('<html><body>'.codeUnits), isFalse);
  });

  test('proxy pasa a otro modo si el servidor devuelve HTML y sigue redirecciones', () async {
    final data = List<int>.generate(300000, (i) => i % 251);
    data.setRange(0, 8, [0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70]);
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    s.listen((req) async {
      await req.drain<void>();
      final res = req.response;
      if (req.uri.path == '/videoplayback') {
        // Primero redirige a otro servidor.
        res.statusCode = 302;
        res.headers.set('Location', '/final?${req.uri.query}');
        await res.close();
        return;
      }
      if (req.method == 'POST') {
        // POST devuelve una página HTML con 200: debe descartarse.
        res.headers.contentType = ContentType.html;
        res.write('<html>no</html>');
        await res.close();
        return;
      }
      final r = RegExp(r'(\d+)-(\d+)')
          .firstMatch(req.uri.queryParameters['range'] ?? '');
      final a = int.parse(r![1]!), b = int.parse(r[2]!);
      res.headers.contentType = ContentType('audio', 'mp4');
      res.add(data.sublist(a, b + 1));
      await res.close();
    });
    final local = await AudioProxy.instance.wrap(
      Uri.parse(
        'http://127.0.0.1:${s.port}/videoplayback?clen=${data.length}&mime=audio%2Fmp4&c=VISIONOS',
      ),
      {'User-Agent': 'x'},
    );
    final r = await (await HttpClient().getUrl(local)).close();
    final all = await r.fold<List<int>>([], (a, b) => a..addAll(b));
    expect(r.statusCode, 200);
    expect(all, data);
    await s.close(force: true);
  });

  test('proxy reintenta bloques que fallan y guarda la canción entera', () async {
    final data = List<int>.generate(3500000, (i) => (i * 7) % 253);
    data.setRange(0, 8, [0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70]);
    var n = 0;
    var down = false;
    final up = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    up.listen((req) async {
      await req.drain<void>();
      final r = RegExp(r'(\d+)-(\d+)')
          .firstMatch(req.uri.queryParameters['range'] ?? '');
      // Cada 3ª petición falla (red inestable); "down" = sin red.
      if (down || r == null || ++n % 3 == 0) {
        req.response.statusCode = 503;
        await req.response.close();
        return;
      }
      final a = int.parse(r[1]!), b = int.parse(r[2]!);
      req.response.add(data.sublist(a, b + 1));
      await req.response.close();
    });
    final src = Uri.parse(
      'http://127.0.0.1:${up.port}/videoplayback?clen=${data.length}&mime=audio%2Fmp4',
    );
    final local = await AudioProxy.instance.wrap(src, {'User-Agent': 'x'});
    final c = HttpClient();
    final r1 = await (await c.getUrl(local)).close();
    final all = await r1.fold<List<int>>([], (a, b) => a..addAll(b));
    expect(all.length, data.length);
    expect(all, data);
    // Sin red: lo ya bajado se sirve desde memoria (un salto atrás).
    down = true;
    final req = await c.getUrl(local);
    req.headers.set('Range', 'bytes=1500000-1500099');
    final r2 = await req.close();
    final part = await r2.fold<List<int>>([], (a, b) => a..addAll(b));
    expect(part, data.sublist(1500000, 1500100));
    c.close();
    await up.close(force: true);
  });
}
