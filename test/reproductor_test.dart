// Reproductor a pantalla completa: cada estilo en los diseños «Clásico»,
// «Disco» y «Letra», y el menú «Más» con todo lo que salió de la vista.
//
// Para mirarlo a ojo (con portada, letra y sombras de verdad):
//   CAPTURAS=/tmp/r ESTILOS=gatsby,zen DISENOS=clasico,letra \
//   TAMANOS=celular,tv FLUTTER_ROOT=$HOME/flutter \
//   flutter test --no-pub test/reproductor_test.dart --plain-name diseño
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/device_form.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/image_cache.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/lyrics.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/ui/controls.dart';
import 'package:sonora/ui/now_playing.dart';
import 'package:sonora/ui/player_skins.dart';
import 'package:sonora/ui/theme.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

final _shots = Platform.environment['CAPTURAS'];
List<String>? _env(String k) => Platform.environment[k]?.split(',');

const _tracks = [
  Track(
    id: 'a',
    title: 'Corazón de vidrio',
    artist: 'Mar & Sol',
    durationSec: 180,
  ),
  Track(
    id: 'b',
    title: 'Una canción con el título bastante largo (en vivo)',
    artist: 'Artista de nombre largo',
    durationSec: 215,
  ),
];

class _Lyrics extends LyricsService {
  static const lines = [
    'Se apaga la ciudad detrás del vidrio',
    'y vos seguís bailando en el balcón',
    'La noche tiene un mapa de tu risa',
    'y yo no sé leerlo sin tu voz',
    'Quedate un rato más, que falta poco',
    'para que el sol nos cuente la canción',
    'Quedate un rato más',
  ];

  @override
  Future<Lyrics> get(Track t) => SynchronousFuture(
    Lyrics(
      synced: [
        for (final (i, l) in lines.indexed)
          LyricLine(Duration(seconds: 60 + i * 5), l),
      ],
    ),
  );
}

/// Portada de prueba con cara, texto y bordes: deja ver si se recorta mal.
Future<ui.Image> _art() {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  const r = Rect.fromLTWH(0, 0, 600, 600);
  c.drawRect(
    r,
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, r.bottomRight, const [
        Color(0xFF17304F),
        Color(0xFFB4483C),
      ]),
  );
  c.drawCircle(
    const Offset(300, 250),
    130,
    Paint()..color = const Color(0xFFF0B66A),
  );
  c.drawPath(
    Path()
      ..moveTo(0, 600)
      ..lineTo(210, 330)
      ..lineTo(330, 470)
      ..lineTo(430, 380)
      ..lineTo(600, 600)
      ..close(),
    Paint()..color = const Color(0xFF0F2036),
  );
  TextPainter(
      textDirection: TextDirection.ltr,
      text: const TextSpan(
        text: 'MAR & SOL',
        style: TextStyle(
          fontFamily: 'Rajdhani',
          fontSize: 70,
          color: Colors.white,
        ),
      ),
    )
    ..layout()
    ..paint(c, const Offset(160, 490));
  return rec.endRecording().toImage(600, 600);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PlayerController p;
  late Library lib;
  late Settings settings;
  late Downloads dl;
  late FakeSource source;

  setUpAll(() async {
    if (_shots == null) return;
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
    // Las genéricas del sistema no existen en las pruebas: se usa Roboto.
    for (final family in ['Roboto', 'serif', 'monospace']) {
      final l = FontLoader(family);
      for (final f in ['Regular', 'Medium', 'Bold']) {
        l.addFont(
          File(
            '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-$f.ttf',
          ).readAsBytes().then(ByteData.sublistView),
        );
      }
      await l.load();
    }
  });

  Future<void> setUpApp(String skin, String layout, {int index = 0}) async {
    SharedPreferences.setMockInitialValues({});
    lib = Library();
    await lib.load();
    settings = Settings();
    await settings.load();
    settings
      ..setPlayerSkin(skin)
      ..setPlayerLayout(layout);
    if (Platform.environment['INMERSIVO'] != null) settings.setImmersive(true);
    source = FakeSource();
    final engine = FakeEngine();
    dl = Downloads(source, settings, lib.db);
    p = PlayerController(source, lib, settings, dl, engine: engine);
    lib.toggleFavorite(_tracks[index]);
    await p.playList(_tracks, start: index);
    engine.dur.add(const Duration(minutes: 3));
    engine.position.add(const Duration(seconds: 74));
    if (_shots != null) {
      for (final t in _tracks) {
        for (final u in {t.thumb, t.thumbHigh, t.thumbFor(100)}) {
          final img = await _art();
          PaintingBinding.instance.imageCache.putIfAbsent(
            CachedNetImage(u),
            () => OneFrameImageStreamCompleter(
              SynchronousFuture(ImageInfo(image: img)),
            ),
          );
        }
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  Widget app() {
    final o = SkinOpts.of(settings);
    return MultiProvider(
      providers: [
        Provider<MusicSource>.value(value: source),
        Provider<LyricsService>(create: (_) => _Lyrics()),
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
          home: const NowPlayingPage(),
        ),
      ),
    );
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (_shots == null) return;
    await t.runAsync(() async {
      final img = await t
          .renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('shot')),
          )
          .toImage(pixelRatio: 1.5);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  void size(WidgetTester t, Size s) {
    t.view.devicePixelRatio = _shots == null ? 1 : 1.5;
    t.view.physicalSize = s * t.view.devicePixelRatio;
    addTearDown(t.view.reset);
  }

  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 2));
    DeviceInfo.choice = 'auto';
  }

  const sizes = {
    'chico': Size(360, 740),
    'celular': Size(411, 890),
    'tablet': Size(800, 1100),
    'tv': Size(960, 540),
    'pc': Size(1280, 760),
    // Celular acostado y ventana baja: se desplaza, no se corta.
    'acostado': Size(740, 360),
  };
  final only = _env('ESTILOS');
  final layouts = _env('DISENOS') ?? const ['disco', 'letra'];
  final forms = _env('TAMANOS') ?? const ['chico'];
  final index = int.parse(Platform.environment['CANCION'] ?? '1');

  Future<void> open(
    WidgetTester t,
    String skin,
    String layout,
    String form,
  ) async {
    await t.runAsync(() => setUpApp(skin, layout, index: index));
    // Los ajustes pisan la forma al cargar: va después.
    DeviceInfo.choice = switch (form) {
      'tv' => 'tv',
      'pc' => 'desktop',
      'tablet' => 'tablet',
      _ => 'phone',
    };
    size(t, sizes[form]!);
    await t.pumpWidget(app());
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 400));
    }
  }

  for (final skin in PlayerSkin.all) {
    if (only != null && !only.contains(skin.id)) continue;
    for (final layout in layouts) {
      for (final form in forms) {
        testWidgets('diseño $layout ${skin.id} en $form', (t) async {
          debugDisableShadows = _shots == null;
          await open(t, skin.id, layout, form);
          expect(t.takeException(), isNull);
          if (layout == 'letra') {
            expect(find.text(_Lyrics.lines[2]), findsOneWidget);
          }
          await shot(t, '${skin.id}_${layout}_$form');
          debugDisableShadows = true;
          await finish(t);
        });
      }
    }
  }

  for (final form in ['tablet', 'pc', 'acostado']) {
    testWidgets('sin desbordes en $form', (t) async {
      for (final skin in ['original', 'pixel', 'rock', 'retro80']) {
        await open(t, skin, 'clasico', form);
        expect(t.takeException(), isNull, reason: skin);
        await finish(t);
      }
    });
  }

  testWidgets('«Más» guarda todo lo que no está a la vista', (t) async {
    await open(t, 'gatsby', 'clasico', 'celular');
    for (final tip in [
      'Cerrar',
      'Estilo del reproductor',
      'Ver letra',
      'Sonido y calidad',
      'Cola',
      'Dispositivos',
      'Aleatorio',
      'Repetir',
      'Quitar de favoritos',
    ]) {
      expect(find.byTooltip(tip), findsOneWidget, reason: tip);
    }
    await t.tap(find.byTooltip('Más opciones'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byTooltip('Me gusta'), findsOneWidget);
    expect(find.byTooltip('No me gusta'), findsOneWidget);
    for (final text in [
      'Añadir a una lista',
      'Compartir',
      'Temporizador para dormir',
      'Modo auto',
      'Modo inmersivo',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await t.tap(find.text('Modo inmersivo'));
    await t.pump();
    expect(settings.immersive, isTrue);
    await t.tap(find.text('30 min'));
    await t.pump();
    expect(p.sleepAt, isNotNull);
    await shot(t, 'mas');
    p.setSleepTimer(null);
    await finish(t);
  });

  testWidgets('áreas de toque de 44 o más y con nombre', (t) async {
    final h = t.ensureSemantics();
    await open(t, 'gatsby', 'clasico', 'chico');
    await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    h.dispose();
    await finish(t);
  });

  testWidgets('cargando: el botón no se mueve ni pierde el foco', (t) async {
    await open(t, 'gatsby', 'clasico', 'tv');
    final before = t.getRect(find.byTooltip('Pausa'));
    p.loading = true;
    p.setVolume(50); // avisa a la pantalla
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(t.getRect(find.byTooltip('Pausa')), before);
    p.loading = false;
    expect(find.byType(TransportControls), findsOneWidget);
    await finish(t);
  });
}
