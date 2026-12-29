// La app contra un YouTube simulado (plan 2 · 08.28) y con la red mal
// (08.31): demora, cortes, 403 y servicio caído.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/audio_proxy.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/net_pool.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/ui/search_page.dart';

import 'fakes/fake_youtube.dart';
import 'player_controller_test.dart' show FakeEngine;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  late FakeYouTube yt;
  final client = HttpClient();

  setUp(() async {
    HttpOverrides.global = null;
    yt = await FakeYouTube.start(seconds: 40);
    yt.install();
  });
  tearDown(() async {
    AudioProxy.instance.focus(null);
    FakeYouTube.uninstall();
    await yt.close();
  });

  T net<T>(T Function() f) => http.runWithClient(f, PooledClient.create);

  Future<List<int>> get(Uri u) async {
    final r = await (await client.getUrl(u)).close();
    return r.fold<List<int>>([], (a, b) => a..addAll(b));
  }

  test('el tono es un archivo de audio de verdad', () {
    expect(AudioProxy.looksLikeMedia(yt.audio), isTrue);
    expect(yt.audio.length, greaterThan(3 * 1024 * 1024));
    final out = Platform.environment['TONO'];
    if (out != null) File(out).writeAsBytesSync(yt.audio);
  });

  group('catálogo', () {
    late MusicSource src;
    setUp(() => src = net(MusicSource.new));

    test('búsqueda, radio, ficha, volumen, capítulos y sugerencias', () async {
      final r = await src.search('simulados');
      expect(
        [for (final t in r) t.title],
        ['Río de prueba', 'Luz de emulador'],
      );
      expect(r.first.artist, 'Los Simulados');
      expect(r.first.durationSec, 45);
      expect(r.first.album, 'MPREb_uno');
      final rel = await src.related(r.first);
      expect(rel, hasLength(3));
      expect(rel, isNot(contains(r.first)));
      final t = await src.trackById(r.first.id);
      expect((t.title, t.artist), ('Río de prueba', 'Los Simulados'));
      expect(await src.loudness(r.first.id), -3.5);
      expect(await src.chapters(r.first), hasLength(3));
      expect(await src.suggestions('ma'), contains('marea falsa'));
    });

    test('con el servicio caído un momento, reintenta y encuentra', () async {
      yt.apiFails = 2;
      expect(await src.search('marea'), hasLength(1));
      expect(yt.apiFails, 0);
    });
  });

  group('audio con la red mal', () {
    late MusicSource src;
    setUp(() => src = net(MusicSource.new));
    Future<void> whole(String id, {int maxSec = 25}) async {
      final sw = Stopwatch()..start();
      final a = await src.audioUrl(id);
      expect(AudioProxy.isLocal(a.url), isTrue);
      expect(await get(a.url), yt.audio);
      expect(sw.elapsed.inSeconds, lessThan(maxSec));
    }

    test('normal', () => whole('n1'));

    test('demora de medio segundo por pedido', () async {
      yt.latency = const Duration(milliseconds: 500);
      await whole('n2');
    });

    test('uno de cada tres tramos se corta por la mitad', () async {
      yt.cutEvery = 3;
      await whole('n3');
      expect(yt.cuts, greaterThan(0));
    });

    test('la dirección vence a mitad de canción: pide otra', () async {
      yt.denyAfter = 1024 * 1024;
      await whole('n4');
      expect(yt.denied, greaterThan(0));
      expect(yt.links, greaterThan(1));
    });

    test('todo junto', () async {
      yt
        ..latency = const Duration(milliseconds: 150)
        ..cutEvery = 4
        ..denyAfter = 2 * 1024 * 1024;
      await whole('n5');
    });

    test('la red se cae y vuelve en el medio', () async {
      final a = await src.audioUrl('n6');
      yt.latency = const Duration(milliseconds: 200);
      final got = get(a.url);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      yt.down = true;
      await Future<void>.delayed(const Duration(seconds: 2));
      yt.down = false;
      expect(await got, yt.audio);
    });
  });

  testWidgets('buscar y tocar, de punta a punta', (t) async {
    late PlayerController p;
    late Widget app;
    final engine = FakeEngine();
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final lib = Library();
      await lib.load(db: LibraryDb.memory());
      final s = Settings();
      await s.load();
      final src = net(MusicSource.new);
      final dl = Downloads(src, s, lib.db);
      p = PlayerController(src, lib, s, dl, engine: engine);
      app = MultiProvider(
        providers: [
          Provider<MusicSource>.value(value: src),
          ChangeNotifierProvider.value(value: lib),
          ChangeNotifierProvider.value(value: s),
          ChangeNotifierProvider.value(value: dl),
          ChangeNotifierProvider.value(value: p),
          ChangeNotifierProvider(create: (_) => ConnectService(p)),
        ],
        child: const MaterialApp(home: Scaffold(body: SearchPage())),
      );
    });
    await t.pumpWidget(app);
    Future<void> until(bool Function() ok, String what) async {
      for (var i = 0; i < 200 && !ok(); i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(ok(), isTrue, reason: what);
    }

    await t.enterText(find.byType(SearchBar), 'marea');
    await t.testTextInput.receiveAction(TextInputAction.search);
    final row = find.text('Marea falsa');
    await until(() => row.evaluate().isNotEmpty, 'resultados');
    await t.tap(row.first);
    await until(() => engine.opened.isNotEmpty, 'el motor abre la canción');
    expect(p.current?.title, 'Marea falsa');
    expect(AudioProxy.isLocal(Uri.parse(engine.opened.first)), isTrue);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 2));
  });
}
