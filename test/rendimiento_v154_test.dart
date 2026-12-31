// Plan 2 · 04.59 (pruebas de rendimiento de scroll) y 04.51 (atrás
// predictivo). La lista de 1.000 canciones arma solo lo que se ve y se
// recorre entera sin errores.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/ui/theme.dart';
import 'package:sonora/ui/track_list_editor.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

void main() {
  testWidgets('1.000 favoritas: solo se arma lo visible', (t) async {
    late Library lib;
    late Settings settings;
    late FakeSource source;
    late Downloads dl;
    late PlayerController p;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      lib = Library();
      await lib.load(db: LibraryDb.memory());
      settings = Settings();
      await settings.load();
      source = FakeSource();
      dl = Downloads(source, settings, lib.db);
      p = PlayerController(source, lib, settings, dl, engine: FakeEngine());
      for (var i = 0; i < 1000; i++) {
        lib.toggleFavorite(
          Track(id: 'v$i', title: 'Canción $i', artist: 'Artista ${i % 40}'),
        );
      }
    });
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MusicSource>.value(value: source),
          ChangeNotifierProvider.value(value: lib),
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: dl),
          ChangeNotifierProvider.value(value: p),
          ChangeNotifierProvider(create: (_) => ConnectService(p)),
        ],
        child: MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: const Scaffold(body: TrackListEditor()),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);
    final built = find.byType(ListTile).evaluate().length;
    expect(built, lessThan(60), reason: 'arma $built filas');

    for (var i = 0; i < 20; i++) {
      await t.fling(
        find.byType(Scrollable).first,
        const Offset(0, -3000),
        8000,
      );
      await t.pump(const Duration(milliseconds: 500));
    }
    expect(t.takeException(), isNull);
    expect(find.byType(ListTile).evaluate().length, lessThan(60));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 2));
  });

  test('Android usa el atrás predictivo (04.51)', () {
    final theme = buildTheme(Brightness.dark);
    expect(
      theme.pageTransitionsTheme.builders[TargetPlatform.android],
      isA<PredictiveBackPageTransitionsBuilder>(),
    );
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:enableOnBackInvokedCallback="true"'));
  });
}
