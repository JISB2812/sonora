// Los dos motores de audio de Android, sonando de verdad en un equipo (o en el
// emulador de .github/workflows/motores.yml):
//   flutter test integration_test/motores_test.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart' show Media, MediaKit;
import 'package:sonora/core/engine.dart';

/// Un tono de [sec] segundos en WAV.
Uint8List tone(int sec) {
  const rate = 22050;
  final n = rate * sec;
  final d = ByteData(44 + n * 2);
  void s(int at, String t) {
    for (var i = 0; i < t.length; i++) {
      d.setUint8(at + i, t.codeUnitAt(i));
    }
  }

  s(0, 'RIFF');
  d.setUint32(4, 36 + n * 2, Endian.little);
  s(8, 'WAVEfmt ');
  d
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  s(36, 'data');
  d.setUint32(40, n * 2, Endian.little);
  for (var i = 0; i < n; i++) {
    final v = math.sin(i * 440 * 2 * math.pi / rate) * 8000;
    d.setInt16(44 + i * 2, v.round(), Endian.little);
  }
  return d.buffer.asUint8List();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  late HttpServer server;
  late String url;

  setUpAll(() async {
    final audio = tone(8);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) async {
      final res = r.response;
      if (r.uri.path != '/a.wav') {
        res.statusCode = 404;
        await res.close();
        return;
      }
      final m = RegExp(r'bytes=(\d+)-(\d*)')
          .firstMatch(r.headers.value('range') ?? '');
      final from = int.parse(m?[1] ?? '0');
      final to = int.tryParse(m?[2] ?? '') ?? audio.length - 1;
      res.headers
        ..set('content-type', 'audio/wav')
        ..set('accept-ranges', 'bytes');
      if (m != null) {
        res.statusCode = 206;
        res.headers.set('content-range', 'bytes $from-$to/${audio.length}');
      }
      res.contentLength = to - from + 1;
      try {
        res.add(Uint8List.sublistView(audio, from, to + 1));
        await res.close();
      } catch (_) {}
    });
    url = 'http://127.0.0.1:${server.port}/a.wav';
  });

  Future<T> soon<T>(Future<T> f, String what) => f.timeout(
    const Duration(seconds: 25),
    onTimeout: () => fail('no pasó: $what'),
  );

  Future<void> tryOut(AudioEngine e) async {
    final dur = e.stream.duration.firstWhere((d) => d > Duration.zero);
    final moves = e.stream.position.firstWhere((p) => p.inMilliseconds > 900);
    await e.setProperty('af', 'lavfi=[equalizer=f=60:width_type=o:w=1:g=4.0]');
    await e.setVolume(150);
    await e.open(Media(url));
    expect((await soon(dur, 'duración')).inMilliseconds, closeTo(8000, 200));
    await soon(moves, 'avance');
    final paused = e.stream.playing.firstWhere((v) => !v);
    await e.pause();
    await soon(paused, 'pausa');
    final end = e.stream.completed.firstWhere((v) => v);
    final near = e.stream.position.firstWhere((p) => p.inSeconds >= 6);
    await e.seek(const Duration(milliseconds: 6500));
    await e.play();
    await soon(near, 'salto');
    await soon(end, 'final');
  }

  testWidgets('mpv suena, pausa, salta y termina', (t) async {
    await t.runAsync(() async {
      final e = MpvEngine();
      await tryOut(e);
      await e.dispose();
    });
  });

  testWidgets('ExoPlayer suena, pausa, salta y termina', (t) async {
    await t.runAsync(() async {
      final e = ExoEngine();
      await tryOut(e);
      expect(await e.getProperty('effects'), 'true', reason: 'ecualizador');
      await e.dispose();
    });
  });

  testWidgets('ExoPlayer avisa cuando no puede abrir', (t) async {
    await t.runAsync(() async {
      final e = ExoEngine();
      final err = e.stream.error.first;
      await e.open(Media('$url.no'));
      await soon(err, 'error');
      await e.dispose();
    });
  });

  testWidgets('el cambio de motor en marcha sigue sonando', (t) async {
    await t.runAsync(() async {
      final e = AudioEngine.create(first: 'mpv') as EngineSwitch;
      await tryOut(e);
      await e.use('exo');
      expect(e.name, 'ExoPlayer');
      await tryOut(e);
      await e.use('mpv');
      await tryOut(e);
      await e.dispose();
    });
  });
}
