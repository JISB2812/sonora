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
import 'package:sonora/ui/now_playing.dart';
import 'package:sonora/ui/theme.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

void main() {
  for (final size in const [Size(360, 640), Size(960, 540)]) {
    testWidgets('la nota se ve bajo la canción que suena ($size)', (t) async {
      late Library lib;
      late Settings settings;
      late FakeSource source;
      late Downloads dl;
      late PlayerController p;
      const song = Track(
        id: 'ns1',
        title: 'Gracias a la vida',
        artist: 'Violeta Parra',
        durationSec: 200,
      );
      await t.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        lib = Library();
        await lib.load(db: LibraryDb.memory());
        settings = Settings();
        await settings.load();
        settings.setPlayerLayout('clasico');
        source = FakeSource();
        dl = Downloads(source, settings, lib.db);
        p = PlayerController(source, lib, settings, dl, engine: FakeEngine());
        await p.playList([song]);
        lib.setNote(song, 'La que cantaba mi abuela');
      });
      t.view.physicalSize = size;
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
            home: const NowPlayingPage(),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 800));
      expect(t.takeException(), isNull);
      expect(find.text('La que cantaba mi abuela'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(minutes: 2));
    });
  }
}
