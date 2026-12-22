// Pantallas nuevas de v1.41 sin desbordes en los tamaños límite.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/device_form.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/ui/drive_page.dart';
import 'package:sonora/ui/kit/tv_keyboard.dart';
import 'package:sonora/ui/player_bar.dart';
import 'package:sonora/ui/queue_page.dart';
import 'package:sonora/ui/search_page.dart';

import 'player_controller_test.dart' show FakeEngine;

class _Source extends MusicSource {
  @override
  Future<AudioSource> audioUrl(
    String id, {
    AudioQuality quality = AudioQuality.high,
    bool skipNative = false,
  }) async => AudioSource(Uri.parse('http://audio.test/$id'));
  @override
  Future<List<Track>> search(String query) async {
    searched.add(query);
    return [tr('r-$query')];
  }

  @override
  Future<List<Track>> nextPage() async => const [];
  @override
  Future<List<ArtistInfo>> searchArtists(String query) async => const [];
  @override
  Future<List<String>> suggestions(String input) async => ['$input stereo'];
  final searched = <String>[];

  @override
  void prefetch(String id, AudioQuality quality) {}
  @override
  Future<double?> loudness(String id) async => null;
  @override
  Future<List<Track>> shelf(String query) async => const [];
  @override
  Future<List<Track>> related(Track t) async => const [];
}

Track tr(String id) => Track(
  id: id,
  title: 'Una canción con el título bastante largo $id',
  artist: 'Artista de nombre largo',
  durationSec: 180,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeEngine engine;
  late PlayerController p;
  late Library lib;
  late Settings settings;
  late Downloads dl;
  late _Source source;

  Future<void> setUpApp() async {
    SharedPreferences.setMockInitialValues({});
    lib = Library();
    await lib.load();
    settings = Settings();
    await settings.load();
    source = _Source();
    engine = FakeEngine();
    dl = Downloads(source, settings, lib.db);
    p = PlayerController(source, lib, settings, dl, engine: engine);
    await p.playList([tr('a'), tr('b'), tr('c')]);
  }

  Widget app(Widget child) => MultiProvider(
    providers: [
      Provider<MusicSource>.value(value: source),
      ChangeNotifierProvider.value(value: lib),
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: dl),
      ChangeNotifierProvider.value(value: p),
      ChangeNotifierProvider(create: (_) => ConnectService(p)),
    ],
    child: MaterialApp(home: child),
  );

  void size(WidgetTester t, Size s) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = s;
    addTearDown(t.view.reset);
  }

  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 2));
  }

  for (final s in const [Size(360, 640), Size(740, 360)]) {
    testWidgets('modo auto en ${s.width.toInt()}×${s.height.toInt()}', (
      t,
    ) async {
      await t.runAsync(setUpApp);
      size(t, s);
      await t.pumpWidget(app(const DrivePage()));
      expect(t.takeException(), isNull);
      expect(find.textContaining('título bastante largo a'), findsOneWidget);
      expect(t.getSize(find.byIcon(Icons.skip_next_rounded)).height, 80);
      await t.runAsync(() async {
        await t.tap(find.byIcon(Icons.skip_next_rounded));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      expect(p.current!.id, 'b');
      await finish(t);
    });
  }

  for (final w in const [900.0, 1280.0]) {
    testWidgets('panel de cola y barra a ${w.toInt()} px (01.38)', (t) async {
      await t.runAsync(setUpApp);
      size(t, Size(w, 700));
      await t.pumpWidget(
        app(
          const Scaffold(
            body: Row(
              children: [
                SizedBox(width: 80), // barra lateral
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(child: SizedBox()),
                            QueuePanel(),
                          ],
                        ),
                      ),
                      PlayerBar(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
      expect(find.byType(QueuePage), findsOneWidget);
      await t.tap(find.byTooltip('Ocultar la cola'));
      await t.pump();
      expect(find.byType(QueuePage), findsNothing);
      expect(QueuePanel.isOpen(lib), isFalse);
      await t.tap(find.byTooltip('Mostrar u ocultar la cola'));
      await t.pump();
      expect(find.byType(QueuePage), findsOneWidget);
      await finish(t);
    });
  }

  testWidgets('buscar en TV: teclado propio y resultados en vivo (01.26)', (
    t,
  ) async {
    await t.runAsync(setUpApp);
    DeviceInfo.choice = 'tv';
    addTearDown(() => DeviceInfo.choice = 'auto');
    size(t, const Size(880, 460));
    await t.pumpWidget(app(const Scaffold(body: SearchPage())));
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
    expect(find.byType(TvKeyboard), findsOneWidget);
    expect(find.byType(SearchBar), findsNothing);
    for (final k in ['S', 'O']) {
      await t.tap(find.text(k));
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(seconds: 1));
    // Una sola búsqueda, sin guardarla en las recientes todavía.
    expect(source.searched, ['so']);
    expect(lib.recentSearches, isEmpty);
    expect(find.text('so stereo'), findsOneWidget);
    expect(find.textContaining('largo r-so'), findsOneWidget);
    expect(t.takeException(), isNull);
    await finish(t);
  });
}
