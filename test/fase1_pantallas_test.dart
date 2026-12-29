import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/device_form.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/ui/app_shell.dart' show ReleaseNotes;
import 'package:sonora/ui/profiles_page.dart';

/// Plan 2 · 01.28 («Quién escucha» rápido en la TV) y 10.24 (notas con
/// capturas).
void main() {
  late Library lib;
  late Profile ana, beto;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final db = LibraryDb.memory();
    final a = Library();
    await a.load(db: db);
    ana = a.addProfile('Ana');
    beto = a.addProfile('Beto');
    a.selectProfile(beto);
    lib = Library();
    await lib.load(db: db);
    DeviceInfo.choice = 'tv';
  });
  tearDown(() => DeviceInfo.choice = 'auto');

  Future<void> show(WidgetTester t) => t.pumpWidget(
    ChangeNotifierProvider.value(
      value: lib,
      child: const MaterialApp(home: ProfilesPage()),
    ),
  );

  testWidgets('sin tocar nada entra la última persona', (t) async {
    await show(t);
    expect(find.textContaining('Entra Beto en 5 s'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    expect(lib.needsPick, isTrue);
    await t.pump(const Duration(milliseconds: 1200));
    expect(lib.current?.name, 'Beto');
  });

  testWidgets('con el control se elige sin apuro', (t) async {
    await show(t);
    await t.pump(const Duration(seconds: 2));
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pump(const Duration(seconds: 30));
    expect(lib.needsPick, isTrue);
    expect(find.textContaining('Entra Beto'), findsNothing);
    await t.tap(find.text('Ana'));
    expect(lib.current?.name, 'Ana');
  });

  testWidgets('OK entra enseguida con la última', (t) async {
    await show(t);
    await t.pump(const Duration(milliseconds: 300));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(lib.current?.name, 'Beto');
  });

  testWidgets('con PIN, en el celular o al cambiar de perfil no se apura', (
    t,
  ) async {
    lib.setProfilePin(lib.profiles.firstWhere((p) => p.id == beto.id), '1234');
    await show(t);
    await t.pump(const Duration(seconds: 20));
    expect(lib.needsPick, isTrue);
    await t.pumpWidget(const SizedBox());
    lib
      ..selectProfile(lib.profiles.firstWhere((p) => p.id == ana.id))
      ..signOut();
    await show(t);
    await t.pump(const Duration(seconds: 20));
    expect(lib.needsPick, isTrue);
  });

  testWidgets('las notas muestran las capturas y no su código', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReleaseNotes(
            '## Novedades\n\n- Algo nuevo\n\n'
            '![Inicio](https://ejemplo.test/a.png)\n'
            '![Reproductor](https://ejemplo.test/b.png)\n',
          ),
        ),
      ),
    );
    // Sin red en las pruebas: la que falla deja su lugar vacío.
    final list = t.widget<ListView>(find.byType(ListView));
    expect(list.childrenDelegate.estimatedChildCount, 3, reason: '2 y el aire');
    expect(find.byType(Image), findsWidgets);
    expect(find.text('Novedades\n\n- Algo nuevo'), findsOneWidget);
    expect(find.textContaining('!['), findsNothing);
  });
}
