// v1.43: arranque que no se cuelga, último perfil y aviso de conexión.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/net_status.dart';
import 'package:sonora/core/startup_guard.dart';
import 'package:sonora/ui/startup_error.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ajustes dañados', () {
    late Directory dir;
    late File prefs;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('sonora');
      prefs = File('${dir.path}/${StartupGuard.file}');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('sin archivo no hace nada', () {
      expect(StartupGuard.repairIn(dir), isFalse);
      expect(dir.listSync(), isEmpty);
    });

    test('recupera la última copia buena y aparta el dañado', () {
      prefs.writeAsStringSync('{"flutter.a":1}');
      expect(StartupGuard.repairIn(dir), isFalse);
      prefs.writeAsBytesSync(List.filled(512, 0));
      expect(StartupGuard.repairIn(dir), isTrue);
      expect(prefs.readAsStringSync(), '{"flutter.a":1}');
      expect(
        dir.listSync().where((f) => f.path.contains('ajustes-danados')),
        hasLength(1),
      );
    });

    test('sin copia empieza de cero', () {
      prefs.writeAsStringSync('{"flutter.a":');
      expect(StartupGuard.repairIn(dir), isTrue);
      expect(prefs.existsSync(), isFalse);
    });
  });

  group('último perfil', () {
    Future<Library> open(LibraryDb db) async {
      SharedPreferences.setMockInitialValues({});
      final l = Library();
      await l.load(db: db);
      return l;
    }

    test('entra con el último usado, no con el primero', () async {
      final db = LibraryDb.memory();
      final a = await open(db);
      final ana = a.addProfile('Ana');
      a.selectProfile(ana);
      final b = await open(db);
      expect(b.needsPick, isTrue, reason: 'la TV sigue preguntando');
      b.resumeLast();
      expect(b.current?.name, 'Ana');
    });

    test('con PIN no se saltea la pregunta', () async {
      final db = LibraryDb.memory();
      final a = await open(db);
      final ana = a.addProfile('Ana');
      a
        ..setProfilePin(ana, '1234')
        ..selectProfile(ana);
      final b = await open(db)
        ..resumeLast();
      expect(b.needsPick, isTrue);
    });

    test('nadie usado todavía: pregunta', () async {
      final db = LibraryDb.memory();
      final a = await open(db);
      a.addProfile('Ana');
      db.set('', 'lastProfile', 'no-existe');
      final b = await open(db)
        ..resumeLast();
      expect(b.needsPick, isTrue);
    });
  });

  testWidgets('una falla suelta no avisa «Sin conexión»', (t) async {
    final answers = [false, true, false, false, true];
    final n = NetStatus(probe: () async => answers.removeAt(0));
    Future<void> check() async {
      final f = n.check();
      await t.pump(NetStatus.confirmDelay);
      await f;
    }

    await check();
    expect(n.online, isTrue);
    await check();
    expect(n.online, isFalse);
    await t.pump(NetStatus.offlineEvery);
    expect(n.online, isTrue, reason: 'vuelve sola en segundos');
    n.dispose();
  });

  testWidgets('si no arranca, muestra el motivo y deja reintentar', (t) async {
    var retries = 0, resets = 0;
    await t.pumpWidget(
      StartupErrorApp(
        error: const FormatException('ajustes'),
        onRetry: () async => retries++,
        onReset: () async => resets++,
      ),
    );
    expect(find.textContaining('ajustes'), findsOneWidget);
    await t.tap(find.text('Reintentar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Abrir como nueva'));
    await t.pumpAndSettle();
    expect((retries, resets), (1, 1));
  });
}
