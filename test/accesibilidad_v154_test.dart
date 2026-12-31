// Las pantallas nuevas de la v1.54 con letra grande, en un celular chico, y
// con las pautas de toque y etiquetas.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/party.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/ui/party_page.dart';
import 'package:sonora/ui/playlists_page.dart' show TrashPage;
import 'package:sonora/ui/privacy_page.dart';
import 'package:sonora/ui/theme.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

const _t = Track(
  id: 'dQw4w9WgXcQ',
  title: 'Una canción con nombre largo',
  artist: 'Artista',
);

void main() {
  late Library lib;
  late Settings settings;
  late PlayerController player;
  late PartyService party;
  late ConnectService connect;

  Future<void> setup() async {
    SharedPreferences.setMockInitialValues({});
    lib = Library();
    await lib.load(db: LibraryDb.memory());
    settings = Settings();
    await settings.load();
    final src = FakeSource();
    player = PlayerController(
      src,
      lib,
      settings,
      Downloads(src, settings, lib.db),
      engine: FakeEngine(),
    );
    party = PartyService(player, src)..start();
    party.requests.add(
      PartyRequest('Invitada con nombre largo', _t, DateTime(2026)),
    );
    connect = ConnectService(player);
    lib
      ..addToHistory(_t)
      ..deletePlaylist(
        lib.createPlaylist('Lista para el viaje largo', tracks: [_t]),
      );
  }

  Widget app(Widget page, double scale) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: lib),
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: party),
      ChangeNotifierProvider.value(value: connect),
    ],
    child: MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 720),
          textScaler: TextScaler.linear(scale),
        ),
        child: page,
      ),
    ),
  );

  final pages = <String, Widget>{
    'privacidad': const PrivacyPage(),
    'papelera': const TrashPage(),
    'fiesta': const PartyPage(),
  };

  for (final MapEntry(key: name, value: page) in pages.entries) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('$name al ${(scale * 100).round()} % sin desbordes', (
        t,
      ) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(360, 720);
        addTearDown(t.view.reset);
        await t.runAsync(setup);
        await t.pumpWidget(app(page, scale));
        await t.pump();
        expect(t.takeException(), isNull);
      });
    }
    testWidgets('$name: toque y etiquetas', (t) async {
      final h = t.ensureSemantics();
      await t.runAsync(setup);
      await t.pumpWidget(app(page, 1));
      await t.pump();
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      h.dispose();
    });
  }
}
