// Plan 2 · fase 1, tanda B: descargas pendientes, planificador, batería,
// memoria de la TV y registro estructurado.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/diag.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/image_cache.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/power.dart';
import 'package:sonora/core/scheduler.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/core/ytdlp.dart';

import 'player_controller_test.dart' show FakeSource;

class FileSource extends FakeSource {
  FileSource(this.base);
  final Uri base;
  Object? fail;
  @override
  Future<AudioSource> downloadUrl(String id, AudioQuality q) async {
    if (fail != null) throw fail!;
    return AudioSource(base.resolve('/$id'));
  }
}

Track tr(String id) =>
    Track(id: id, title: id.toUpperCase(), artist: 'X', durationSec: 100);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('descargas que sobreviven al cierre (05.27)', () {
    late Directory dir;
    late HttpServer srv;
    late Library lib;
    late Settings settings;
    late FileSource source;
    final calls = <Map<Object?, Object?>>[];
    final audio = [0, 0, 0, 32, ...'ftypM4A '.codeUnits, ...List.filled(99, 7)];

    Future<Downloads> open() async {
      final d = Downloads(source, settings, lib.db);
      await d.load();
      return d;
    }

    Map<String, dynamic> queue() =>
        jsonDecode(File('${dir.path}/downloads/queue.json').readAsStringSync())
            as Map<String, dynamic>;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      dir = Directory.systemTemp.createTempSync('sonora_dl');
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (c) async => dir.path,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('sonora/platform'),
        (c) async {
          if (c.method == 'bgDownloads') calls.add(c.arguments as Map);
          return null;
        },
      );
      calls.clear();
      Downloads.tellInTests = true;
      srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      srv.listen((r) {
        r.response.add(audio);
        r.response.close();
      });
      lib = Library();
      await lib.load();
      settings = Settings();
      await settings.load();
      source = FileSource(Uri.parse('http://127.0.0.1:${srv.port}'));
    });
    tearDown(() async {
      Downloads.tellInTests = false;
      await srv.close(force: true);
      lib.db.close();
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        null,
      );
      dir.deleteSync(recursive: true);
    });

    test('se anota mientras baja y se borra al terminar', () async {
      final d = await open();
      final f = d.download(tr('a'));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(calls.first['pending'], 1);
      expect(calls.first['wifiOnly'], isFalse, reason: 'la pidió la persona');
      expect(await f, isTrue);
      expect(d.pending, isEmpty);
      expect(calls.last['pending'], 0);
    });

    test('si falla queda pendiente y se retoma al reabrir', () async {
      final d = await open();
      source.fail = const SocketException('sin red');
      expect(await d.download(tr('a')), isFalse);
      expect((queue()['items'] as List).single['t']['id'], 'a');
      source.fail = null;
      final d2 = await open();
      expect(d2.pending.single.track.title, 'A');
      await d2.resumePending();
      expect(d2.isDownloaded(tr('a')), isTrue);
      expect(d2.pending, isEmpty);
    });

    test('después de 5 fallas deja de insistir', () async {
      final d = await open();
      source.fail = Exception('no existe');
      for (var i = 0; i < Downloads.maxTries; i++) {
        await d.download(tr('a'));
      }
      expect(d.pending, isEmpty);
    });

    test('suma lo que se bajó con la app cerrada', () async {
      final d = await open();
      await d.planAuto([tr('a'), tr('b'), tr('c')]);
      expect(calls.last, containsPair('wifiOnly', true));
      // Lo que dejan el trabajo de Android o el proceso de Windows.
      File('${dir.path}/downloads/a.m4a').writeAsBytesSync(audio);
      File('${dir.path}/downloads/b.webm').writeAsStringSync('<html>error');
      File('${dir.path}/downloads/c.bg.part').writeAsBytesSync(audio);
      final d2 = await open();
      expect(d2.isDownloaded(tr('a')), isTrue);
      expect(d2.isAuto('a'), isTrue);
      expect(d2.localPath('a'), endsWith('a.m4a'));
      expect(d2.pending.map((p) => p.track.id), ['b', 'c']);
      expect(File('${dir.path}/downloads/b.webm').existsSync(), isFalse);
      // Un plan nuevo cambia las automáticas, no las de la persona.
      source.fail = Exception('x');
      await d2.download(tr('m'));
      await d2.planAuto([tr('z')]);
      expect(d2.pending.map((p) => p.track.id), ['m', 'z']);
    });

    test('Windows: el proceso aparte recibe todo lo pendiente', () {
      final a = YtDlp.backgroundArgs(r'C:\d', r'C:\bin', [
        PendingDownload(tr('aaaaaaaaaaa'), AudioQuality.high),
        PendingDownload(tr('-bbbbbbbbbb'), AudioQuality.high),
      ]);
      expect(a, contains(r'C:\d\%(id)s.%(ext)s'));
      expect(a, contains(r'deno:C:\bin\deno.exe'));
      expect(a.last, 'https://www.youtube.com/watch?v=-bbbbbbbbbb');
    });
  });

  group('planificador (05.31)', () {
    late DateTime now;
    late Scheduler s;
    final log = <String>[];
    setUp(() {
      now = DateTime(2027);
      s = Scheduler(now: () => now);
      log.clear();
      Scheduler.online = () => true;
      Power.saving.value = false;
    });
    tearDown(() {
      s.stop();
      Power.saving.value = false;
    });
    const min = Duration(minutes: 1);

    test('las pesadas van de a una y por importancia', () async {
      final gate = Completer<void>();
      s
        ..add('baja', min, () => log.add('baja'), priority: TaskPriority.low)
        ..add('alta', min, () {
          log.add('alta');
          return gate.future;
        }, priority: TaskPriority.high)
        ..add('liviana', min, () => log.add('liviana'), light: true);
      now = now.add(min);
      unawaited(s.tick());
      await Future<void>.delayed(Duration.zero);
      expect(log, unorderedEquals(['alta', 'liviana']));
      await s.tick();
      expect(log, isNot(contains('baja')), reason: 'la alta sigue en curso');
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(log.last, 'baja');
    });

    test('sin red o con poca batería espera', () async {
      s
        ..add('red', min, () => log.add('red'), needsNet: true)
        ..add('extra', min, () => log.add('extra'), pauseWhenSaving: true)
        ..add(
          'aviso',
          min,
          () => log.add('aviso'),
          light: true,
          savingFactor: 3,
        );
      Scheduler.online = () => false;
      Power.saving.value = true;
      now = now.add(min);
      await s.tick();
      expect(log, ['aviso']);
      now = now.add(min);
      expect(s.due().map((t) => t.name), isNot(contains('aviso')));
      Scheduler.online = () => true;
      Power.saving.value = false;
      expect(s.due().map((t) => t.name), ['red', 'extra']);
    });

    test('una falla no frena al resto y se puede adelantar', () async {
      s
        ..add('mala', min, () => throw Exception('x'))
        ..add('otra', const Duration(hours: 1), () => log.add('otra'));
      s.soon('otra', const Duration(seconds: 5));
      now = now.add(min);
      await s.tick();
      await s.tick();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(log, ['otra']);
      expect(s.tasks['mala']!.fails, 1);
    });
  });

  test('ahorro de batería: cuándo y aviso a quien lo usa (05.40)', () async {
    bool j(int? l, {bool c = false, bool s = false, bool on = true}) =>
        Power.judge(level: l, charging: c, saver: s, enabled: on);
    expect(j(19), isTrue);
    expect(j(20), isFalse);
    expect(j(5, c: true), isFalse);
    expect(j(80, s: true), isTrue);
    expect(j(null), isFalse);
    expect(j(5, on: false), isFalse);
    final before = Power.read;
    Power.read = () async => (12, false, false);
    await Power.check();
    expect(Power.saving.value, isTrue);
    Power.read = () async => throw Exception('app cerrada');
    await Power.check();
    expect(Power.saving.value, isTrue, reason: 'sin dato queda igual');
    Power.read = () async => (12, true, false);
    await Power.check();
    expect(Power.saving.value, isFalse);
    Power.read = before;
  });

  testWidgets('TV en segundo plano: suelta las portadas (05.51)', (t) async {
    final cache = PaintingBinding.instance.imageCache;
    final img = await t.runAsync(() => createTestImage(width: 64, height: 64));
    cache.putIfAbsent(
      'x',
      () => OneFrameImageStreamCompleter(
        SynchronousFuture(ImageInfo(image: img!)),
      ),
    );
    await t.pump();
    expect(cache.currentSize, 1);
    expect(ImageDiskCache.release(), 64 * 64 * 4);
    expect(cache.currentSize, 0);
  });

  group('registro estructurado (05.47)', () {
    test('nivel, módulo y canción', () {
      expect(Diag.moduleOf('proxy: bloque 1 falló: HTTP 403'), 'proxy');
      expect(Diag.moduleOf('audio dQw4w9WgXcQ: URL en 3 ms'), 'audio');
      expect(Diag.moduleOf('se abrió la app'), 'app');
      expect(Diag.levelOf('proxy: bloque 1 falló: HTTP 403'), DiagLevel.aviso);
      expect(Diag.levelOf('error al cargar: x'), DiagLevel.error);
      expect(Diag.levelOf('audio: URL en 3 ms'), DiagLevel.info);
      Diag.track = 'abc';
      Diag.log('proxy: hola https://x.test/a?key=1');
      final j = jsonDecode(Diag.entries.last.toJson()) as Map;
      expect(j['cancion'], 'abc');
      expect(j['modulo'], 'proxy');
      expect(j['mensaje'], 'proxy: hola <x.test>');
      expect(DateTime.parse(j['ts'] as String).isUtc, isTrue);
      expect(Diag.lines.last, matches(r'^\d\d:\d\d:\d\d proxy: hola'));
      Diag.track = null;
    });

    test('se guarda y se exporta un JSON por renglón', () async {
      final dir = Directory.systemTemp.createTempSync('sonora_log');
      File('${dir.path}/sonora.log').writeAsStringSync('viejo');
      await Diag.attachFile(dir);
      Diag.about = 'Sonora prueba';
      Diag.log('uno');
      Diag.log('dos', level: DiagLevel.error, module: 'm', track: 't1');
      final out = const LineSplitter().convert(await Diag.exportJsonl());
      final all = [for (final l in out) jsonDecode(l) as Map];
      expect(all.first['mensaje'], 'Sonora prueba');
      expect(all.last, containsPair('cancion', 't1'));
      expect(all.last, containsPair('nivel', 'error'));
      expect(File('${dir.path}/sonora.log').existsSync(), isFalse);
      await Diag.detachFile();
      dir.deleteSync(recursive: true);
    });
  });
}
