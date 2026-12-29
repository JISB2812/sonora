import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/db.dart' show OwnSkin;
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/listenbrainz.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/outbox.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/core/sync_merge.dart';
import 'package:sonora/core/sync_service.dart';
import 'package:sqlite3/sqlite3.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

Track _t(int i) => Track(id: 't$i', title: 'Canción $i', artist: 'Artista $i');

LibraryDb _dev(String id) => LibraryDb.memory()
  ..deviceId = id
  ..saveProfiles([Profile('p$id', 'Yo', 1)]);

Map<String, dynamic> _wire(Map<String, dynamic> m) =>
    jsonDecode(jsonEncode(m)) as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('versión por elemento (06.32) y envío de lo que cambió (05.36)', () {
    test('una canción nueva no manda toda la biblioteca', () {
      final a = _dev('a'), b = _dev('b');
      a.setFavorites('pa', [for (var i = 0; i < 400; i++) _t(i)]);
      for (var i = 0; i < 400; i++) {
        a.addPlay('pa', _t(i), at: DateTime(2026, 1, 1, 0, i));
      }
      final full = _wire(a.syncSnapshot());
      b.syncMerge(full);
      final since = a.syncMeta.rev;
      a.setFavorites('pa', [_t(900), ...a.favorites('pa')]);
      final delta = _wire(a.syncSnapshot(since: since));
      expect((delta['favorites'] as List).length, 1);
      expect((delta['tracks'] as List).length, 1);
      expect(delta['plays'], isEmpty);
      expect(
        jsonEncode(delta).length,
        lessThan(jsonEncode(full).length ~/ 100),
      );
      expect(b.syncMerge(delta), 1);
      expect(b.favorites('pb').first.id, 't900');
      expect(b.favorites('pb').length, 401);
      // Borrar también viaja como un solo cambio.
      final s2 = a.syncMeta.rev;
      a.setFavorites('pa', a.favorites('pa').skip(1).toList());
      expect(b.syncMerge(_wire(a.syncSnapshot(since: s2))), 1);
      expect(b.favorites('pb').length, 400);
    });

    test('sin cambios no hay nada que mandar', () {
      final a = _dev('a');
      a.setFavorites('pa', [_t(1)]);
      a.syncSnapshot();
      final since = a.syncMeta.rev;
      a.setFavorites('pa', [_t(1)]);
      final d = a.syncSnapshot(since: since);
      for (final k in ['tracks', 'favorites', 'plays', 'playlists', 'kv']) {
        expect(d[k], isEmpty, reason: k);
      }
    });

    test('al autor no se le devuelve su propio cambio', () {
      final a = _dev('a'), b = _dev('b');
      a.setFavorites('pa', [_t(1)]);
      b.syncSnapshot();
      final since = b.syncMeta.rev;
      b.syncMerge(_wire(a.syncSnapshot()));
      expect(b.syncSnapshot(since: since, to: 'a')['favorites'], isEmpty);
      expect(b.syncSnapshot(since: since, to: 'c')['favorites'], hasLength(1));
    });

    for (var seed = 1; seed <= 25; seed++) {
      test('de a cambios también quedan todos iguales (semilla $seed)', () {
        final r = Random(seed);
        final ids = ['a', 'b', 'c'];
        final db = [for (final i in ids) _dev(i)];
        // Hasta qué versión de x tiene y.
        final has = {
          for (final x in [0, 1, 2])
            for (final y in [0, 1, 2]) (x, y): -1,
        };
        void send(int x, int y) {
          final rev = db[x].syncMeta.rev;
          final snap = _wire(
            db[x].syncSnapshot(since: has[(x, y)]!, to: ids[y]),
          );
          db[y].syncMerge(snap);
          has[(x, y)] = rev;
        }

        var plays = 0;
        for (var step = 0; step < 60; step++) {
          final d = r.nextInt(3), pid = 'p${ids[d]}';
          final f = db[d].favorites(pid), l = db[d].playlists(pid);
          switch (r.nextInt(7)) {
            case 0:
              final t = _t(r.nextInt(10));
              if (!f.contains(t)) db[d].setFavorites(pid, [t, ...f]);
            case 1:
              if (f.isNotEmpty) {
                db[d].setFavorites(pid, f..removeAt(r.nextInt(f.length)));
              }
            case 2:
              db[d].addPlay(
                pid,
                _t(r.nextInt(10)),
                at: DateTime(2026).add(Duration(minutes: plays++)),
              );
            case 3:
              db[d].setPlaylists(pid, [
                ...l,
                Playlist('l$seed-$step', 'L$step', [_t(r.nextInt(10))]),
              ]);
            case 4:
              if (l.isNotEmpty) {
                l[r.nextInt(l.length)].tracks.add(_t(20 + step));
                db[d].setPlaylists(pid, l);
              }
            case 5:
              db[d].putOwnSkin(
                pid,
                OwnSkin('s${r.nextInt(4)}', 'E$step', 'aurora', {
                  'motion': r.nextInt(3),
                }, 1),
              );
            case 6:
              final o = (d + 1 + r.nextInt(2)) % 3;
              send(d, o);
              send(o, d);
          }
        }
        for (var k = 0; k < 3; k++) {
          for (var x = 0; x < 3; x++) {
            for (var y = 0; y < 3; y++) {
              if (x != y) send(x, y);
            }
          }
        }
        Object state(int i) {
          final pid = 'p${ids[i]}';
          return {
            'fav': {for (final t in db[i].favorites(pid)) t.id},
            'listas': {
              for (final l in db[i].playlists(pid))
                l.id: '${l.name} ${[for (final t in l.tracks) t.id]}',
            },
            'estilos': {
              for (final s in db[i].ownSkins(pid)) s.id: '${s.name} ${s.spec}',
            },
            'escuchas': db[i].playCount(pid),
          };
        }

        expect(state(1), state(0));
        expect(state(2), state(0));
        expect(db[0].playCount('pa'), plays);
        // Y nadie quedó mandando ecos para siempre.
        final rev = db[0].syncMeta.rev;
        send(1, 0);
        send(2, 0);
        expect(db[0].syncMeta.rev, rev);
      });
    }

    test('un equipo con la versión anterior se entiende igual', () {
      final a = _dev('a'), b = _dev('b');
      a.setFavorites('pa', [_t(1), _t(2)]);
      final snap = _wire(a.syncSnapshot());
      final kv = {
        for (final e in snap['kv'] as List)
          (e as Map)['key']: jsonDecode(e['value'] as String),
      };
      // Formato que usaba v1.52: {canción: {t, h}}.
      expect((kv['sync:favorites'] as Map).keys, containsAll(['t1', 't2']));
      b.syncMerge(snap..remove('skins'));
      expect(b.favorites('pb').length, 2);
    });
  });

  group('migración del esquema 6 al 7', () {
    test('conserva las fechas y los borrados', () {
      final v6 = LibraryDb(sqlite3.openInMemory(), upTo: 6);
      v6.db
        ..execute(
          "INSERT INTO profiles(id, name, color, pos) VALUES('p','Yo',1,0)",
        )
        ..execute(
          "INSERT INTO tracks(id, json) VALUES('t1', '{\"id\":\"t1\",\"title\":\"x\",\"artist\":\"y\"}')",
        )
        ..execute("INSERT INTO favorites VALUES('p', 't1', 0)")
        ..execute(
          "INSERT INTO kv VALUES('p', 'sync:favorites', "
          "'{\"t1\":{\"t\":50,\"h\":\"\"},\"t2\":{\"t\":70,\"h\":null}}')",
        );
      final v7 = LibraryDb(v6.db);
      expect(v7.userVersion, LibraryDb.schemaVersion);
      expect(v7.syncState('p', 'favorites'), {
        't1': {'t': 50, 'h': ''},
        't2': {'t': 70, 'h': null},
      });
      expect(v7.get('p', 'sync:favorites'), isNull);
      expect(v7.favorites('p').single.id, 't1');
    });

    test('restaurar un respaldo hace que los demás pidan todo', () {
      final a = _dev('a');
      a.setFavorites('pa', [_t(1)]);
      a.setJson('', 'sync:peer:b', {'e': 'x', 'got': 5, 'sent': 5});
      final before = a.syncMeta.epoch;
      final dump = _wire(a.dump());
      a.restore(dump);
      expect(a.syncMeta.epoch, isNot(before));
      expect(a.getJson('', 'sync:peer:b'), isNull);
      expect(a.favorites('pa').single.id, 't1');
      expect(a.syncState('pa', 'favorites'), contains('t1'));
    });
  });

  group('reloj (05.57)', () {
    test('un equipo atrasado igual pisa lo anterior', () {
      final a = _dev('a'), tv = _dev('tv')..clockOffset = -400 * 86400000;
      a.setFavorites('pa', [_t(1)]);
      tv.syncMerge(_wire(a.syncSnapshot()));
      tv.setFavorites('ptv', []);
      a.syncMerge(_wire(tv.syncSnapshot()));
      expect(a.favorites('pa'), isEmpty);
    });

    test('hora común del grupo', () {
      expect(SyncService.commonClock([]), 0);
      expect(SyncService.commonClock([500]), 0);
      // La TV volvió a 2015: el celular (más adelantado) manda en los dos.
      expect(SyncService.commonClock([360000000]), 360000000);
      expect(SyncService.commonClock([-360000000]), 0);
      // De tres, el del medio: uno solo no corre a los demás.
      expect(SyncService.commonClock([100, 90000000]), 0);
    });
  });

  group('pendientes (05.48, 06.31)', () {
    late DateTime now;
    late Outbox box;
    setUp(() {
      now = DateTime(2026, 12, 29);
      box = Outbox(LibraryDb.memory(), now: () => now);
    });

    test('reintenta espaciado y no repite', () async {
      var up = false, calls = 0;
      box.handlers['x'] = (p) async {
        calls++;
        return up ? Sent.done : Sent.retry;
      };
      box
        ..put('x', 'uno')
        ..put('x', 'uno');
      expect(box.count(), 1);
      await box.run();
      await box.run(); // todavía no toca
      expect(calls, 1);
      now = now.add(const Duration(seconds: 31));
      await box.run();
      expect(calls, 2);
      now = now.add(const Duration(seconds: 31));
      await box.run(); // la segunda espera es de 1 minuto
      expect(calls, 2);
      up = true;
      now = now.add(const Duration(seconds: 31));
      expect(await box.run(), 1);
      expect(box.count(), 0);
      expect(Outbox.wait(50), const Duration(hours: 1));
    });

    test('una escucha sin red sale después con su hora', () async {
      ListenBrainz.outbox = box;
      addTearDown(() => ListenBrainz.outbox = null);
      final at = DateTime(2026, 12, 28, 21);
      await http.runWithClient(
        () => ListenBrainz.submit('tk', _t(1), at),
        () => MockClient((_) async => throw const SocketException('sin red')),
      );
      expect(box.count('escucha'), 1);
      Map? sent;
      box.handlers['escucha'] = (p) => ListenBrainz.resend('tk', p);
      now = now.add(const Duration(minutes: 1));
      await http.runWithClient(
        box.run,
        () => MockClient((r) async {
          sent = jsonDecode(r.body) as Map;
          return http.Response('{}', 200);
        }),
      );
      expect(box.count(), 0);
      final p = (sent!['payload'] as List).single as Map;
      expect(p['listened_at'], at.millisecondsSinceEpoch ~/ 1000);
    });
  });

  group('dos equipos de verdad por la red', () {
    final players = <PlayerController>[];
    late ConnectService tv, cel;
    late SyncService tvSync, celSync;
    late RemoteDevice toTv;

    Future<(ConnectService, SyncService)> device(String id) async {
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
      players.add(p);
      final c = ConnectService(p);
      final sync = SyncService(c, lib);
      await sync.start();
      await c.start();
      c
        ..deviceId = id
        ..deviceName = id;
      return (c, sync);
    }

    setUp(() async {
      HttpOverrides.global = null;
      SharedPreferences.setMockInitialValues({});
      (tv, tvSync) = await device('tv');
      (cel, celSync) = await device('cel');
      toTv = RemoteDevice(
        'tv',
        'tv',
        InternetAddress.loopbackIPv4,
        tv.serverPort,
        'android',
      );
      await tv.setAutoAccept(true);
      await celSync.pair(toTv);
    });

    tearDown(() {
      tv.dispose();
      cel.dispose();
      players.clear();
    });

    test('después de la primera vez van solo los cambios', () async {
      for (var i = 0; i < 200; i++) {
        celSync.library.db.addPlay(celSync.library.current!.id, _t(i));
      }
      await celSync.syncWith(toTv);
      final big = celSync.lastSent;
      celSync.library.toggleFavorite(_t(1));
      await celSync.syncWith(toTv);
      expect(celSync.lastSent, lessThan(big ~/ 2));
      expect(tvSync.library.favorites.map((t) => t.id), ['t1']);
      // De vuelta: la TV cambia algo y le llega al celular.
      tvSync.library.toggleFavorite(_t(2));
      await celSync.syncWith(toTv);
      expect(celSync.library.favorites.map((t) => t.id), contains('t2'));
    });

    test('si la TV pierde sus datos se le manda todo otra vez', () async {
      celSync.library.toggleFavorite(_t(1));
      await celSync.syncWith(toTv);
      final db = tvSync.library.db;
      db.clearProfile(tvSync.library.current!.id);
      db.db.execute('DELETE FROM kv');
      db.db.execute("UPDATE sync_meta SET rev = 0, epoch = 'nueva'");
      celSync.library.toggleFavorite(_t(2));
      await celSync.syncWith(toTv);
      expect({for (final t in tvSync.library.favorites) t.id}, {'t1', 't2'});
    });

    test('con el reloj corrido igual se sincroniza', () async {
      celSync.library.toggleFavorite(_t(3));
      toTv.clock = 3 * 3600 * 1000; // el celular firma con hora de la TV…
      expect(await celSync.syncWith(toTv), isNull); // …que no era esa
      toTv.clock = 0;
      expect(await celSync.syncWith(toTv), isNotNull);
    });

    test('con la TV apagada el cambio espera y sale solo', () async {
      final port = toTv.port;
      toTv.port = 1;
      celSync.library.toggleFavorite(_t(4));
      expect(celSync.outbox.has('sync', 'tv'), isTrue);
      expect(await celSync.syncWith(toTv), isNull);
      expect(celSync.outbox.waiting('sync', 'tv'), isTrue);
      toTv.port = port;
      celSync.outbox.db.db.execute('UPDATE outbox SET next = 0');
      // Los avisos de este entorno traen otra dirección: se usa la local.
      cel.devices['tv'] = RemoteDevice(
        'tv',
        'tv',
        InternetAddress.loopbackIPv4,
        port,
        'android',
      )..group = celSync.group;
      expect(await celSync.outbox.run(), 1);
      expect(celSync.outbox.count(), 0);
      expect(tvSync.library.favorites.map((t) => t.id), contains('t4'));
    });
  });
}
