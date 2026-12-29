// Descargas con la app cerrada (plan 2 · 05.27): el trabajo de Android baja
// solo lo que quedó anotado, por tramos y con reintentos.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import '../test/fakes/fake_youtube.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Android termina las descargas pendientes', (t) async {
    await t.runAsync(() async {
      final yt = await FakeYouTube.start(seconds: 30)
        ..cutEvery = 4;
      final dir = Directory(
        '${(await getApplicationSupportDirectory()).path}/downloads',
      )..createSync(recursive: true);
      final files = [
        for (final id in ['fondo1', 'fondo2']) File('${dir.path}/$id.m4a'),
      ];
      final queue = File('${dir.path}/queue.json');
      queue.writeAsStringSync(
        jsonEncode({
          'wifi': false,
          'items': [
            for (final id in ['fondo1', 'fondo2'])
              {
                't': {'id': id, 'title': id, 'artist': 'x'},
                'q': 'high',
                'auto': true,
                'u': '${yt.audioUrl(id)}',
              },
          ],
        }),
      );
      const ch = MethodChannel('sonora/platform');
      await ch.invokeMethod('bgDownloads', {
        'alive': false,
        'pending': 2,
        'wifiOnly': false,
        'delay': 0,
      });
      final sw = Stopwatch()..start();
      while (files.any((f) => !f.existsSync()) && sw.elapsed.inSeconds < 90) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      for (final f in files) {
        expect(f.existsSync(), isTrue, reason: 'bajó ${f.path}');
        expect(f.readAsBytesSync(), yt.audio);
        f.deleteSync();
      }
      expect(yt.cuts, greaterThan(0), reason: 'se probó con cortes');
      queue.deleteSync();
      await yt.close();
    });
  }, timeout: const Timeout(Duration(minutes: 3)));
}
