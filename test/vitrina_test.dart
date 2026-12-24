// Vitrina: la app real (la misma SonoraApp de main.dart) con cada estilo, en
// las pantallas que más se usan. Sin CAPTURAS revisa que nada se desborde.
//
// Para mirarlas a ojo:
//   CAPTURAS=/tmp/v ESTILOS=gatsby,galaxia PANTALLAS=inicio,estilos \
//   FLUTTER_ROOT=$HOME/flutter flutter test --no-pub test/vitrina_test.dart
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/cast/cast_discovery.dart';
import 'package:sonora/core/cast/cast_service.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/device_form.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/image_cache.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/lyrics.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/net_status.dart';
import 'package:sonora/core/pair_code.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/core/sync_service.dart';
import 'package:sonora/core/updater.dart';
import 'package:sonora/core/web_share.dart';
import 'package:sonora/main.dart';
import 'package:sonora/ui/notices.dart';
import 'package:sonora/ui/now_playing.dart';
import 'package:sonora/ui/player_skins.dart';
import 'package:sonora/ui/app_shell.dart';
import 'package:sonora/ui/devices_sheet.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

final _shots = Platform.environment['CAPTURAS'];
List<String>? _env(String k) => Platform.environment[k]?.split(',');

const _names = [
  ('Corazón de vidrio', 'Mar & Sol'),
  ('Devuélveme la mañana', 'Bruno Lagos'),
  ('Ruta 40', 'Los del Sur'),
  ('A gritos de luna', 'Alma Ugarte'),
  ('Una canción con el título bastante largo', 'Artista de nombre largo'),
  ('Ñandú', 'Pampa'),
  ('Creo en vos', 'Riel'),
  ('Sin miedo a nada más', 'Alma Ugarte'),
  ('Neón de invierno', 'Costa Norte'),
  ('Hola, domingo', 'Mateo Paz'),
];
final _tracks = [
  for (final (i, n) in _names.indexed)
    Track(id: 'v$i', title: n.$1, artist: n.$2, durationSec: 180 + i * 9),
];

/// Portada dibujada: colores y formas distintas para cada canción.
Future<ui.Image> _cover(int i) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final r = math.Random(i * 7 + 3);
  final hue = i * 47.0 % 360;
  const s = 480.0;
  Color hsl(double h, double sat, double l) =>
      HSLColor.fromAHSL(1, h % 360, sat, l).toColor();
  c.drawRect(
    const Rect.fromLTWH(0, 0, s, s),
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(s, s), [
        hsl(hue, 0.55, 0.42),
        hsl(hue + 50, 0.6, 0.18),
      ]),
  );
  for (var k = 0; k < 4; k++) {
    c.drawCircle(
      Offset(r.nextDouble() * s, r.nextDouble() * s),
      50 + r.nextDouble() * 130,
      Paint()..color = hsl(hue + 30.0 * k, 0.7, 0.55).withValues(alpha: 0.45),
    );
  }
  c.drawRect(
    Rect.fromLTWH(40, s - 90, 180 + r.nextDouble() * 160, 14),
    Paint()..color = Colors.white70,
  );
  return rec.endRecording().toImage(480, 480);
}

class _Source extends FakeSource {
  @override
  Future<List<Track>> shelf(String query) async =>
      [..._tracks]..shuffle(math.Random(query.length));
  @override
  Future<List<Track>> related(Track t) async => _tracks.reversed.toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
    final l = FontLoader('Roboto');
    for (final f in ['Regular', 'Medium', 'Bold']) {
      l.addFont(
        File(
          '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-$f.ttf',
        ).readAsBytes().then(ByteData.sublistView),
      );
    }
    await l.load();
  });

  Future<Widget> build(String skin, DeviceForm form) async {
    SharedPreferences.setMockInitialValues({'onboarded': true});
    final lib = Library();
    await lib.load();
    final settings = Settings();
    await settings.load();
    DeviceInfo.choice = form.name;
    settings.setPlayerSkin(skin);
    final source = _Source();
    final dl = Downloads(source, settings, lib.db);
    final p = PlayerController(source, lib, settings, dl, engine: FakeEngine());
    for (final t in _tracks) {
      if (!lib.isFavorite(t)) lib.toggleFavorite(t);
      await p.playList([t]);
    }
    await p.playList(_tracks);
    for (final (i, t) in _tracks.indexed) {
      for (final u in {
        t.thumb,
        t.thumbHigh,
        for (final px in [100, 250, 600]) t.thumbFor(px),
      }) {
        final img = await _cover(i);
        PaintingBinding.instance.imageCache.putIfAbsent(
          CachedNetImage(u),
          () => OneFrameImageStreamCompleter(
            SynchronousFuture(ImageInfo(image: img)),
          ),
        );
      }
    }
    final connect = ConnectService(p)..deviceName = 'Celular de Ana';
    return MultiProvider(
      providers: [
        Provider<MusicSource>.value(value: source),
        Provider(create: (_) => LyricsService(fallback: source.lyrics)),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: dl),
        ChangeNotifierProvider.value(value: lib),
        ChangeNotifierProvider.value(value: p),
        ChangeNotifierProvider.value(value: connect),
        ChangeNotifierProvider(
          create: (_) => CastService(p)
            ..add(const CastDevice(id: '1', name: 'Living', host: '10.0.0.2'))
            ..add(
              const CastDevice(
                id: '2',
                name: 'Parlante de la cocina con nombre largo',
                host: '10.0.0.3',
                hasScreen: false,
              ),
            ),
        ),
        ChangeNotifierProvider(create: (_) => SyncService(connect, lib)),
        ChangeNotifierProvider(create: (_) => Updater()),
        ChangeNotifierProvider(
          create: (_) => NetStatus(probe: () async => true),
        ),
        ChangeNotifierProvider(create: (_) => WebShare()),
      ],
      child: const RepaintBoundary(key: ValueKey('shot'), child: SonoraApp()),
    );
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await t.pump(const Duration(milliseconds: 350));
    }
  }

  void push(Widget page) => unawaited(
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => page),
    ),
  );

  Future<void> scroll(WidgetTester t, double dy) async {
    final s = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    await t.drag(s.last, Offset(0, -dy), warnIfMissed: false);
    await settle(t);
  }

  Future<void> openStyles(WidgetTester t) async {
    shellTab.value = 4;
    await settle(t);
    final entry = find.text('Personalización').last;
    await t.ensureVisible(entry);
    await t.pump();
    await t.tap(entry);
  }

  // Pantalla → cómo llegar a ella.
  final screens = <String, Future<void> Function(WidgetTester)>{
    'inicio': (t) async => shellTab.value = 0,
    'inicio2': (t) async {
      shellTab.value = 0;
      await settle(t);
      await scroll(t, 620);
    },
    'buscar': (t) async => shellTab.value = 1,
    'biblioteca': (t) async => shellTab.value = 2,
    'ajustes': (t) async => shellTab.value = 4,
    'sonando': (t) async => push(const NowPlayingPage()),
    'estilos': openStyles,
    'codigo': (t) async =>
        navigatorKey.currentContext!.read<ConnectService>().showCode.value =
            PairCode('1', 'Celular de Ana', '482913', DateTime(2100)),
    'equipos': (t) async =>
        unawaited(showDevicesSheet(navigatorKey.currentContext!)),
    'estilos2': (t) async {
      await openStyles(t);
      await settle(t);
      await scroll(t, 700);
    },
    'ajustar': (t) async {
      await openStyles(t);
      await settle(t);
      await t.tap(find.text('Ajustar'));
    },
    'ajustar2': (t) async {
      await openStyles(t);
      await settle(t);
      await t.tap(find.text('Ajustar'));
      await settle(t);
      await scroll(t, 700);
    },
    'general': (t) async {
      await openStyles(t);
      await settle(t);
      await t.tap(find.text('General'));
    },
  };
  const forms = {
    DeviceForm.phone: Size(411, 890),
    DeviceForm.tv: Size(960, 540),
    DeviceForm.desktop: Size(1280, 760),
  };

  final only = _env('ESTILOS');
  final wantScreens = _env('PANTALLAS');
  final wantForms = _env('EQUIPOS');
  for (final skin in PlayerSkin.all) {
    if (only != null && !only.contains(skin.id)) continue;
    for (final f in forms.entries) {
      if (wantForms != null
          ? !wantForms.contains(f.key.name)
          : f.key != DeviceForm.phone) {
        continue;
      }
      for (final e in screens.entries) {
        if (wantScreens != null
            ? !wantScreens.contains(e.key)
            : !{
                'inicio',
                'ajustes',
                if (skin.id == 'original') ...['equipos', 'codigo'],
              }.contains(e.key)) {
          continue;
        }
        testWidgets('${skin.id} · ${e.key} · ${f.key.name}', (t) async {
          late Widget w;
          debugDisableShadows = _shots == null;
          await t.runAsync(() async => w = await build(skin.id, f.key));
          t.view.devicePixelRatio = _shots == null ? 1 : 1.5;
          t.view.physicalSize = f.value * t.view.devicePixelRatio;
          addTearDown(t.view.reset);
          shellTab.value = 0;
          await t.pumpWidget(w);
          await settle(t);
          await e.value(t);
          await settle(t);
          expect(t.takeException(), isNull);
          if (_shots != null) {
            await t.runAsync(() async {
              final img = await t
                  .renderObject<RenderRepaintBoundary>(
                    find.byKey(const ValueKey('shot')),
                  )
                  .toImage(pixelRatio: 1.5);
              final png = await img.toByteData(format: ui.ImageByteFormat.png);
              File('$_shots/${skin.id}_${e.key}_${f.key.name}.png')
                ..createSync(recursive: true)
                ..writeAsBytesSync(png!.buffer.asUint8List());
            });
          }
          debugDisableShadows = true;
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(minutes: 3));
        });
      }
    }
  }
}
