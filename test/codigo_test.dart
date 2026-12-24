import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/pair_code.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/core/sync_service.dart';
import 'package:sonora/ui/pair_code_dialog.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

String wrong(String code) => code == '000000' ? '111111' : '000000';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PairCodes', () {
    var t = DateTime(2026);
    PairCodes make() => PairCodes(now: () => t);

    test('vale una vez y solo para quien lo pidió', () {
      final p = make();
      final c = p.request('cel', 'Celular')!;
      expect(c.code, matches(RegExp(r'^\d{6}$')));
      expect(p.request('cel', 'Celular')!.code, c.code);
      expect(p.request('otro', 'Otro'), isNull);
      expect(p.verify('otro', c.code), isFalse);
      expect(p.verify('cel', c.code), isTrue);
      expect(p.verify('cel', c.code), isFalse);
    });

    test('vence a los 2 minutos', () {
      final p = make();
      final c = p.request('cel', '')!;
      t = t.add(const Duration(minutes: 2, seconds: 1));
      expect(p.active, isNull);
      expect(p.verify('cel', c.code), isFalse);
    });

    test('5 errores lo anulan y hay que esperar, cada vez más', () {
      final p = make();
      for (final minutes in [1, 2, 4]) {
        final c = p.request('cel', '')!;
        for (var i = 0; i < 5; i++) {
          expect(p.verify('cel', wrong(c.code)), isFalse);
        }
        expect(p.locked, isTrue);
        expect(p.verify('cel', c.code), isFalse);
        expect(p.request('cel', ''), isNull);
        t = t.add(Duration(minutes: minutes, seconds: -1));
        expect(p.locked, isTrue);
        t = t.add(const Duration(seconds: 2));
        expect(p.locked, isFalse);
      }
    });
  });

  group('entre dos equipos', () {
    late ConnectService tv, cel;
    late SyncService tvSync, celSync;
    late RemoteDevice toTv;
    final players = <PlayerController>[];

    Future<(ConnectService, SyncService)> device(String id) async {
      final lib = Library();
      await lib.load();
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

    Future<Map> hello(int port) async {
      final c = HttpClient();
      final r = await (await c.get('127.0.0.1', port, '/hello')).close();
      return jsonDecode(await utf8.decodeStream(r)) as Map;
    }

    /// Lo que ve el celular del anuncio de la TV.
    Future<void> refresh() async =>
        toTv.code = (await hello(toTv.port))['c'] == 1;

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
      // Como en una TV: acepta sin preguntar.
      await tv.setAutoAccept(true);
    });

    tearDown(() async {
      for (final p in players) {
        await p.detachRemote(resumeHere: false);
      }
      // Que terminen de cerrarse las conexiones.
      for (var i = 0; i < 100 && tv.controllers > 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      tv.dispose();
      cel.dispose();
      players.clear();
    });

    test('apagado (por defecto): el celular entra directo', () async {
      await refresh();
      expect(toTv.code, isFalse);
      expect(await cel.needsCode(toTv), isFalse);
      await cel.connectTo(toTv);
      expect(cel.player.isRemote, isTrue);
      expect(tv.showCode.value, isNull);
    });

    test('activado: sin código no entra ni se vincula', () async {
      tv.trust('cel'); // tener permiso de antes no alcanza
      await tv.setRequireCode(true);
      await refresh();
      expect(toTv.code, isTrue);
      await expectLater(cel.connectTo(toTv), throwsException);
      await expectLater(celSync.pair(toTv), throwsException);
      expect(cel.player.isRemote, isFalse);
      expect(tvSync.peers, isEmpty);
    });

    test('con el código entra, se vincula y no lo vuelve a pedir', () async {
      await tv.setRequireCode(true);
      await refresh();
      expect(await cel.needsCode(toTv), isTrue);
      final code = tv.showCode.value!;
      expect(code.name, 'cel');
      expect(await cel.sendCode(toTv, wrong(code.code)), isFalse);
      expect(tv.showCode.value, isNotNull);
      expect(await cel.sendCode(toTv, code.spaced), isTrue);
      expect(tv.showCode.value, isNull);
      await cel.connectTo(toTv);
      expect(cel.player.isRemote, isTrue);
      await celSync.pair(toTv);
      expect(tvSync.peers.keys, ['cel']);
      expect(await cel.needsCode(toTv), isFalse);
      // Hacerse pasar por ese equipo sin su permiso no sirve.
      cel.deviceId = 'cel';
      final fake = RemoteDevice('x', 'x', toTv.address, toTv.port, '')
        ..code = true;
      expect(await cel.needsCode(fake), isTrue);
      await expectLater(cel.connectTo(fake), throwsException);
    });

    test('quitar el permiso lo desconecta y pide otro código', () async {
      await tv.setRequireCode(true);
      await refresh();
      await cel.needsCode(toTv);
      await cel.sendCode(toTv, tv.showCode.value!.code);
      await cel.connectTo(toTv);
      expect(tv.controllers, 1);
      tv.untrust('cel');
      for (var i = 0; i < 100 && tv.controllers > 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(tv.controllers, 0);
      expect(await cel.needsCode(toTv), isTrue);
      tv.hideCode();
      expect(tv.showCode.value, isNull);
    });

    test('con muchos errores avisa que hay que esperar', () async {
      await tv.setRequireCode(true);
      await refresh();
      await cel.needsCode(toTv);
      final bad = wrong(tv.showCode.value!.code);
      for (var i = 0; i < 4; i++) {
        expect(await cel.sendCode(toTv, bad), isFalse);
      }
      await expectLater(cel.sendCode(toTv, bad), throwsException);
      await expectLater(cel.needsCode(toTv), throwsException);
      expect(tv.showCode.value, isNull);
    });
  });

  testWidgets('el diálogo pide el código y avisa si no es', (t) async {
    final c = _FakeConnect();
    late BuildContext ctx;
    await t.pumpWidget(
      ChangeNotifierProvider<ConnectService>.value(
        value: c,
        child: MaterialApp(
          home: Builder(
            builder: (x) {
              ctx = x;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    final d = RemoteDevice(
      'tv',
      'TV del living',
      InternetAddress.loopbackIPv4,
      1,
      '',
    );
    bool? result;
    enterCode(ctx, d).then((v) => result = v);
    await t.pumpAndSettle();
    expect(find.text('Código de TV del living'), findsOneWidget);
    await t.enterText(find.byType(TextField), '111111');
    await t.pumpAndSettle();
    expect(find.textContaining('No es ese código'), findsOneWidget);
    await t.enterText(find.byType(TextField), '123456');
    await t.pumpAndSettle();
    expect(result, isTrue);
    expect(find.byType(AlertDialog), findsNothing);
  });
}

class _FakeConnect extends ChangeNotifier implements ConnectService {
  @override
  Future<bool> needsCode(RemoteDevice d) async => true;
  @override
  Future<bool> sendCode(RemoteDevice d, String code) async => code == '123456';
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
