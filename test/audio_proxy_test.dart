import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/audio_proxy.dart';

/// Servidor falso tipo googlevideo: solo acepta POST con &range=a-b.
Future<HttpServer> fakeUpstream(List<int> data) async {
  final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  s.listen((req) async {
    final r = RegExp(r'(\d+)-(\d+)').firstMatch(req.uri.queryParameters['range'] ?? '');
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
}
