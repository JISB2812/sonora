// v1.54: estabilidad. Registro que sigue guardando tras cambiar de archivo,
// índice de la caché que no se rompe, arranque que se puede reintentar y
// listas viejas ilegibles que no impiden abrir.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/audio_cache.dart';
import 'package:sonora/core/audio_proxy.dart';
import 'package:sonora/core/auto_backup.dart';
import 'package:sonora/core/backup.dart';
import 'package:sonora/core/diag.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/scheduler.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/core/shutdown.dart';
import 'package:sonora/core/sync_service.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('registro en disco', () {
    test('al cambiar de archivo no se pierde nada y sigue guardando', () async {
      final dir = Directory.systemTemp.createTempSync('sonora_rot');
      await Diag.attachFile(dir);
      Diag.log('antes del cambio');
      final rotating = Diag.rotateForTest();
      // Llega mientras se suelta el archivo: espera y va al nuevo.
      Diag.log('durante el cambio');
      await rotating;
      Diag.log('después del cambio');
      await Diag.flush();
      String read(String n) => File('${dir.path}/$n').readAsStringSync();
      expect(read('sonora.1.jsonl'), contains('antes del cambio'));
      final now = read('sonora.jsonl');
      expect(now, isNot(contains('antes del cambio')));
      expect(
        now.indexOf('durante el cambio'),
        lessThan(now.indexOf('después del cambio')),
      );
      expect(now.indexOf('durante el cambio'), greaterThanOrEqualTo(0));
      for (final l in const LineSplitter().convert(now)) {
        expect(jsonDecode(l), isA<Map>());
      }
      await Diag.detachFile();
      dir.deleteSync(recursive: true);
    });

    test('dos cambios seguidos no se pisan', () async {
      final dir = Directory.systemTemp.createTempSync('sonora_rot2');
      await Diag.attachFile(dir);
      await Future.wait([Diag.rotateForTest(), Diag.rotateForTest()]);
      Diag.log('sigue');
      await Diag.flush();
      expect(
        File('${dir.path}/sonora.jsonl').readAsStringSync(),
        contains('sigue'),
      );
      await Diag.detachFile();
      dir.deleteSync(recursive: true);
    });
  });

  group('índice de la caché de canciones', () {
    late Directory dir;
    late Settings settings;
    final block = Uint8List(500);

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      settings = Settings();
      await settings.load();
      dir = Directory.systemTemp.createTempSync('sonora_cache');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('reconoce el nombre de sus archivos', () {
      final c = AudioCache.recover('abc-_12.normal.m4a', 10)!;
      expect(c.id, 'abc-_12');
      expect(c.quality, AudioQuality.normal);
      expect(c.size, 10);
      expect(
        AudioCache.recover('abc.high.webm', 3)!.quality,
        AudioQuality.high,
      );
      expect(AudioCache.recover('abc.normal.m4a.part', 10), isNull);
      expect(AudioCache.recover('index.json.tmp', 10), isNull);
      expect(AudioCache.recover('abc.normal.m4a', 0), isNull);
      expect(AudioCache.recover('abc.raro.m4a', 10), isNull);
    });

    test('si el índice se rompe, las canciones se recuperan', () async {
      final c = AudioCache(settings, dir: dir);
      await c.load();
      await c.store('a', AudioQuality.high, 'audio/mp4', [block]);
      await c.store('b', AudioQuality.low, 'audio/webm', [block, block]);
      File('${dir.path}/index.json').writeAsStringSync('[{"id": "a", "f');
      File('${dir.path}/c.normal.m4a.part').writeAsStringSync('x');
      final again = AudioCache(settings, dir: dir);
      await again.load();
      expect(again.count, 2);
      expect(again.pathOf('a', AudioQuality.high), endsWith('a.high.m4a'));
      expect(again.pathOf('b', AudioQuality.low), endsWith('b.low.webm'));
      expect(again.totalBytes, 1500);
      expect(File('${dir.path}/c.normal.m4a.part').existsSync(), isFalse);
      // Y el índice queda bien escrito otra vez.
      final idx = jsonDecode(File('${dir.path}/index.json').readAsStringSync());
      expect((idx as List).length, 2);
    });

    test('una entrada rara no borra las demás', () async {
      File('${dir.path}/a.high.m4a').writeAsBytesSync(block);
      File('${dir.path}/b.high.m4a').writeAsBytesSync(block);
      File('${dir.path}/index.json').writeAsStringSync(
        jsonEncode([
          {'id': 'a', 'f': 'a.high.m4a', 's': 500, 'q': 'high'},
          {'id': 'b', 'f': 'b.high.m4a', 's': 500, 'q': 'calidad-nueva'},
          'basura',
        ]),
      );
      final c = AudioCache(settings, dir: dir);
      await c.load();
      expect(c.count, 2);
      expect(c.pathOf('a', AudioQuality.high), isNotNull);
      expect(c.pathOf('b', AudioQuality.high), isNotNull);
    });

    test('muchos guardados juntos dejan un índice legible', () async {
      final c = AudioCache(settings, dir: dir);
      await c.load();
      for (final id in ['a', 'b', 'c', 'd']) {
        await c.store(id, AudioQuality.normal, 'audio/mp4', [block]);
      }
      for (var i = 0; i < 40; i++) {
        c.touch(['a', 'b', 'c', 'd'][i % 4]);
      }
      await c.remove('zzz'); // espera a que terminen los guardados
      await c.applyLimit();
      final idx = jsonDecode(File('${dir.path}/index.json').readAsStringSync());
      expect(
        [for (final e in idx as List) (e as Map)['id']],
        ['a', 'b', 'c', 'd'],
      );
      expect(File('${dir.path}/index.json.tmp').existsSync(), isFalse);
    });
  });

  group('arranque que se reintenta', () {
    test('el planificador vuelve a aceptar tareas tras cerrarse', () async {
      final s = Scheduler();
      s.stop();
      var runs = 0;
      s.add('x', const Duration(hours: 1), () => runs++, first: Duration.zero);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(runs, 0, reason: 'cerrado: no corre nada');
      s.restart();
      s.add('x', const Duration(hours: 1), () => runs++, first: Duration.zero);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(runs, 1);
      s.stop();
    });

    test('los pasos de cierre quedan en orden aunque se anoten tarde', () {
      Shutdown.reset();
      Shutdown.add('tareas', () {});
      Shutdown.add('proxy de audio', () {});
      Shutdown.add('base de datos', () {});
      const before = 'proxy de audio';
      Shutdown.addBefore(before, 'reproductor', () {});
      Shutdown.addBefore(before, 'descargas', () {});
      Shutdown.addBefore(before, 'Connect', () {});
      Shutdown.addBefore('no está', 'último', () {});
      expect(Shutdown.names, [
        'tareas',
        'reproductor',
        'descargas',
        'Connect',
        'proxy de audio',
        'base de datos',
        'último',
      ]);
      Shutdown.reset();
    });
  });

  group('datos viejos dañados', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('sonora_old');
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (c) async => dir.path,
      );
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        null,
      );
      dir.deleteSync(recursive: true);
    });

    test('una lista de descargas vieja ilegible no impide abrir', () async {
      SharedPreferences.setMockInitialValues({
        'downloads': '[{"id": "a", "title"',
      });
      final lib = Library();
      await lib.load();
      final settings = Settings();
      await settings.load();
      final d = Downloads(FakeSource(), settings, lib.db);
      await d.load();
      expect(d.tracks, isEmpty);
      expect(lib.db.get('', 'downloadsMigrated'), '1');
      lib.db.close();
    });

    test('la base se abre en un archivo y espera si está ocupada', () async {
      SharedPreferences.setMockInitialValues({});
      final lib = Library();
      await lib.load();
      expect(File('${dir.path}/sonora.db').existsSync(), isTrue);
      final wait = lib.db.db.select('PRAGMA busy_timeout').first.values.first;
      expect(wait, 3000);
      lib.db.close();
    });
  });

  group('proxy de audio', () {
    test('varios pedidos juntos abren un solo puerto', () async {
      final p = AudioProxy.instance;
      await p.close();
      final urls = await Future.wait([
        for (var i = 0; i < 5; i++)
          p.wrap(Uri.parse('https://x$i.googlevideo.com/v?id=$i'), const {}),
      ]);
      final ports = {for (final u in urls) u.port};
      expect(ports, hasLength(1));
      expect(ports.single, p.port);
      await p.close();
      expect(p.port, isNull);
      // Se vuelve a abrir solo.
      final again = await p.wrap(Uri.parse('https://y.googlevideo.com/v'), {});
      expect(again.port, p.port);
      await p.close();
    });
  });

  group('sincronización', () {
    test('una lista de equipos dañada no frena el arranque', () async {
      SharedPreferences.setMockInitialValues({
        'syncPeers': '[{"id": "tv", "name"',
        'syncKey': 'k',
      });
      final lib = Library();
      await lib.load(db: LibraryDb.memory());
      final s = Settings();
      await s.load();
      final src = FakeSource();
      final p = PlayerController(
        src,
        lib,
        s,
        Downloads(src, s, lib.db),
        engine: FakeEngine(),
      );
      final sync = SyncService(ConnectService(p), lib);
      await sync.start();
      expect(sync.peers, isEmpty);
      expect(sync.paired, isFalse);
      p.dispose();
    });
  });

  group('respaldos con huella (06.47)', () {
    const song = Track(id: 'a', title: 'A', artist: 'X', durationSec: 100);

    Future<(SharedPreferences, LibraryDb)> setup() async {
      SharedPreferences.setMockInitialValues({'accent': 3, 'vol': 0.5});
      final db = LibraryDb.memory();
      final lib = Library();
      await lib.load(db: db);
      lib.toggleFavorite(song);
      lib.createPlaylist('Viaje', tracks: [song]);
      return (await SharedPreferences.getInstance(), db);
    }

    test('una copia sana se restaura', () async {
      final (prefs, db) = await setup();
      final text = Backup.export(prefs, db: db);
      final j = jsonDecode(text) as Map;
      expect(j['sha256'], hasLength(64));
      final other = LibraryDb.memory();
      expect(await Backup.restore(prefs, text, db: other), greaterThan(0));
    });

    test('una copia cambiada o cortada no pisa nada', () async {
      final (prefs, db) = await setup();
      final j = jsonDecode(Backup.export(prefs, db: db)) as Map;
      (j['data'] as Map)['accent'] = 9;
      final other = LibraryDb.memory();
      await expectLater(
        Backup.restore(prefs, jsonEncode(j), db: other),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'mensaje',
            contains('dañada'),
          ),
        ),
      );
      expect(prefs.getInt('accent'), 3, reason: 'no se cambió nada');
    });

    test('las copias viejas, sin huella, se aceptan', () async {
      final (prefs, db) = await setup();
      final j = jsonDecode(Backup.export(prefs, db: db)) as Map
        ..remove('sha256');
      expect(
        await Backup.restore(prefs, jsonEncode(j), db: LibraryDb.memory()),
        greaterThan(0),
      );
    });

    test('el respaldo automático no deja archivos a medias', () async {
      final dir = Directory.systemTemp.createTempSync('sonora_bk');
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (c) async => dir.path,
      );
      final (prefs, db) = await setup();
      final folder = Directory('${dir.path}/respaldos')..createSync();
      File('${folder.path}/sonora-auto-20200101.json.part')
          .writeAsStringSync('{');
      await AutoBackup.run(prefs, db);
      final names = [for (final f in folder.listSync()) f.path.split('/').last];
      expect(names, hasLength(1));
      expect(names.single, matches(r'^sonora-auto-\d{8}\.json$'));
      final text = File('${folder.path}/${names.single}').readAsStringSync();
      expect(
        await Backup.restore(prefs, text, db: LibraryDb.memory()),
        greaterThan(0),
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        null,
      );
      dir.deleteSync(recursive: true);
    });
  });
}
