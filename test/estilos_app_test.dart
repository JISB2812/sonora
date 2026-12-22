// Cada estilo aplicado a la app de verdad: reproductor, listas y ajustes sin
// desbordes en celular, tablet y TV, y controles que siguen funcionando.
//
// Para mirar las pantallas a ojo:
//   CAPTURAS=/tmp/estilos flutter test test/estilos_app_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
import 'package:sonora/ui/player_skins.dart';
import 'package:sonora/ui/theme.dart';
import 'package:sonora/ui/track_list_editor.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

final _shots = Platform.environment['CAPTURAS'];

const _tracks = [
  Track(
    id: 'a',
    title: 'Corazón de vidrio',
    artist: 'Mar & Sol',
    durationSec: 180,
  ),
  Track(
    id: 'b',
    title: 'Una canción con el título bastante largo',
    artist: 'Artista de nombre largo',
    durationSec: 215,
  ),
  Track(id: 'c', title: 'Ruta 40', artist: 'Los del Sur', durationSec: 244),
  Track(id: 'd', title: 'Ñandú', artist: 'Pampa', durationSec: 198),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeEngine engine;
  late PlayerController p;
  late Library lib;
  late Settings settings;
  late Downloads dl;
  late FakeSource source;

  setUpAll(() async {
    if (_shots == null) return;
    // Letras reales para las capturas.
    final man = await rootBundle.loadStructuredData<String>(
      'FontManifest.json',
      (s) async => s,
    );
    for (final m in RegExp(
      r'"family":"([^"]+)","fonts":\[(.*?)\]\}',
    ).allMatches(man.replaceAll(RegExp(r'\s'), ''))) {
      final l = FontLoader(m[1]!);
      for (final a in RegExp(r'"asset":"([^"]+)"').allMatches(m[2]!)) {
        l.addFont(rootBundle.load(a[1]!));
      }
      await l.load();
    }
    final dir =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final l = FontLoader('Roboto');
    for (final f in [
      'Roboto-Regular.ttf',
      'Roboto-Medium.ttf',
      'Roboto-Bold.ttf',
    ]) {
      l.addFont(
        File('$dir/$f').readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    }
    await l.load();
  });

  Future<void> setUpApp(
    String skin, [
    Map<String, Object?> opts = const {},
  ]) async {
    SharedPreferences.setMockInitialValues({});
    lib = Library();
    await lib.load();
    settings = Settings();
    await settings.load();
    settings
      ..setPlayerSkin(skin)
      ..setPlayerLayout('clasico');
    opts.forEach((k, v) => settings.setSkinOpt(skin, k, v));
    source = FakeSource();
    engine = FakeEngine();
    dl = Downloads(source, settings, lib.db);
    p = PlayerController(source, lib, settings, dl, engine: engine);
    for (final t in _tracks) {
      if (!lib.isFavorite(t)) lib.toggleFavorite(t);
    }
    await p.playList(_tracks);
    engine.dur.add(const Duration(minutes: 3));
    engine.position.add(const Duration(seconds: 74));
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  Widget app(Widget child) {
    final o = SkinOpts.of(settings);
    return MultiProvider(
      providers: [
        Provider<MusicSource>.value(value: source),
        ChangeNotifierProvider.value(value: lib),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: dl),
        ChangeNotifierProvider.value(value: p),
        ChangeNotifierProvider(create: (_) => ConnectService(p)),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.dark, skin: o, seed: o.color),
          home: child,
        ),
      ),
    );
  }

  void size(WidgetTester t, Size s) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = s;
    addTearDown(t.view.reset);
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (_shots == null) return;
    await t.runAsync(() async {
      final b = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')),
      );
      final img = await b.toImage();
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 2));
  }

  const sizes = {
    'celular': Size(360, 740),
    'tablet': Size(800, 1100),
    'tv': Size(960, 540),
  };

  for (final skin in PlayerSkin.all) {
    for (final e in sizes.entries) {
      testWidgets('reproductor ${skin.id} en ${e.key}', (t) async {
        await t.runAsync(() => setUpApp(skin.id));
        size(t, e.value);
        await t.pumpWidget(app(const NowPlayingPage()));
        await t.pump(const Duration(milliseconds: 1400));
        expect(t.takeException(), isNull);
        await shot(t, 'play_${e.key}_${skin.id}');
        await finish(t);
      });
    }

    testWidgets('favoritos ${skin.id}', (t) async {
      await t.runAsync(() => setUpApp(skin.id));
      size(t, const Size(360, 560));
      final o = SkinOpts.of(settings);
      await t.pumpWidget(
        app(
          Stack(
            children: [
              if (skin.id != 'original')
                Positioned.fill(child: SkinBackground(o.calm)),
              Positioned.fill(
                child: ColoredBox(
                  color: (o.light ? Colors.white : Colors.black).withValues(
                    alpha: o.light ? 0.38 : 0.55,
                  ),
                ),
              ),
              const Scaffold(
                backgroundColor: Colors.transparent,
                body: TrackListEditor(),
              ),
            ],
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      expect(find.text('Ñandú'), findsOneWidget);
      await shot(t, 'favs_${skin.id}');
      await finish(t);
    });
  }

  for (final core in SkinCore.values) {
    testWidgets('objeto central ${core.name} con otro estilo', (t) async {
      await t.runAsync(() => setUpApp('club', {'core': core.name}));
      size(t, const Size(360, 740));
      await t.pumpWidget(app(const NowPlayingPage()));
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      expect(SkinOpts.of(settings).core, core);
      await finish(t);
    });
  }

  testWidgets('la barra dibujada se sigue tocando para adelantar', (t) async {
    await t.runAsync(() => setUpApp('sistema'));
    size(t, const Size(360, 740));
    await t.pumpWidget(app(const NowPlayingPage()));
    await t.pump(const Duration(milliseconds: 400));
    await t.tapAt(t.getCenter(find.byType(SkinSeekTrack)));
    await t.pump();
    expect(engine.seeks.last.inSeconds, closeTo(90, 3));
    await finish(t);
  });

  testWidgets('la galería guarda variante, regulador y objeto', (t) async {
    await t.runAsync(() => setUpApp('oceano'));
    size(t, const Size(400, 5200));
    await t.pumpWidget(
      app(const Scaffold(body: SingleChildScrollView(child: SkinPicker()))),
    );
    await t.pump(const Duration(milliseconds: 400));
    expect(t.takeException(), isNull);
    await shot(t, 'galeria');
    await t.tap(find.text('Bosque acuarela'));
    await t.pump(const Duration(milliseconds: 400));
    expect(settings.playerSkin, 'bosque');
    await t.tap(find.text('Personalizar Bosque acuarela'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Lluvia'));
    await t.tap(find.widgetWithText(ChoiceChip, 'Runas'));
    await t.tap(find.widgetWithText(TextButton, 'Usar'));
    await t.pump(const Duration(milliseconds: 400));
    final o = SkinOpts.of(settings);
    expect((o.variant, o.core), (1, SkinCore.runas));
    expect(settings.eqPreset, 'Acústico');
    await finish(t);
  });

  group('datos del catálogo', () {
    test('ids únicos y ecualizadores que existen', () {
      final ids = PlayerSkin.all.map((s) => s.id);
      expect(ids.toSet().length, ids.length);
      for (final s in PlayerSkin.all) {
        expect(eqPresets.containsKey(s.fx.eq), isTrue, reason: s.id);
      }
    });

    test('rangos según las veces que la escuchaste', () {
      final l = SkinLook(SkinOpts(PlayerSkin.byId('sistema'), null));
      expect([0, 1, 5, 10, 20].map((n) => l.tag(0, n)), [
        'D',
        'C',
        'B',
        'A',
        'S',
      ]);
      final v = SkinLook(SkinOpts(PlayerSkin.byId('vinilo'), null));
      expect([v.tag(0, 0), v.tag(5, 0), v.tag(6, 0)], ['A1', 'A6', 'B1']);
    });

    test('opciones guardadas por versiones viejas o rotas no fallan', () {
      final o = SkinOpts(PlayerSkin.byId('lava'), {
        'core': 'no-existe',
        'amount': 9,
        'variant': 40,
      });
      expect((o.core, o.amount, o.variant), (SkinCore.lava, 2.0, 1));
    });
  });
}
