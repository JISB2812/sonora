// Otras versiones de una canción (plan 2 · 01.44).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/core/versions.dart';
import 'package:sonora/ui/widgets.dart' show VersionsSheet;

import 'player_controller_test.dart' show FakeEngine, FakeSource;

class VersionSource extends FakeSource {
  @override
  Future<List<Track>> search(String query) async => [
    t('1', 'Tren al Sur (En Vivo)', 'Los Prisioneros'),
  ];
}

Track t(String id, String title, String artist, {String kind = 'song'}) =>
    Track(id: id, title: title, artist: artist, durationSec: 200, kind: kind);

void main() {
  test('título base sin lo que cambia entre versiones', () {
    expect(Versions.base('Tren al Sur (En Vivo)'), 'tren al sur');
    expect(Versions.base('Tren al sur - Live at Viña 2011'), 'tren al sur');
    expect(Versions.base('Canción [Remastered 2019]'), 'cancion');
    expect(Versions.base('Mía feat. Otro'), 'mia');
    expect(Versions.base('Stay With Me'), 'stay with me');
    expect(Versions.base('Bailando con lobos'), 'bailando con lobos');
  });

  test('qué versión es', () {
    expect(Versions.kindOf('Tren al sur (En Vivo)'), 'En vivo');
    expect(Versions.kindOf('Tren al sur - Acústico'), 'Acústica');
    expect(Versions.kindOf('Tren al Sur (Remix)'), 'Remix');
    expect(Versions.kindOf('Tren al sur slowed + reverb'), 'Lenta');
    expect(Versions.kindOf('Tren al sur (Cover)'), 'Cover');
    expect(Versions.kindOf('Tren al sur'), 'Otra versión');
  });

  test('entre los resultados, las del mismo tema y artista', () {
    final song = t('o', 'Tren al sur', 'Los Prisioneros');
    final found = Versions.among(song, [
      song,
      t('1', 'Tren al Sur (En Vivo)', 'Los Prisioneros'),
      t('2', 'Tren al sur - Acústico', 'Los Prisioneros, Jorge González'),
      t('1', 'Tren al Sur (En Vivo)', 'Los Prisioneros'), // repetida
      t('3', 'Tren al sur', 'Otra Banda'), // otro artista, no dice cover
      t('4', 'Tren al sur (Cover)', 'Otra Banda'),
      t('5', 'Estrechez de corazón', 'Los Prisioneros'), // otra canción
      t('6', 'Tren al sur', 'Radio', kind: 'radio'),
    ]);
    expect(
      [for (final v in found) '${v.track.id}:${v.kind}'],
      ['1:En vivo', '2:Acústica', '4:Cover'],
    );
  });

  testWidgets('la hoja cambia la que suena por la versión elegida', (tt) async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    final settings = Settings();
    await tt.runAsync(() async {
      await lib.load(db: LibraryDb.memory());
      await settings.load();
    });
    final src = VersionSource();
    final p = PlayerController(
      src,
      lib,
      settings,
      Downloads(src, settings, lib.db),
      engine: FakeEngine(),
    );
    final song = t('o', 'Tren al sur', 'Los Prisioneros');
    final after = t('z', 'Otra', 'X');
    await tt.runAsync(() => p.playList([song, after]));
    await tt.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MusicSource>.value(value: src),
          ChangeNotifierProvider.value(value: p),
          ChangeNotifierProvider.value(value: lib),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: c,
                  builder: (_) => VersionsSheet(track: song),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tt.tap(find.text('abrir'));
    await tt.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tt.pumpAndSettle();
    expect(find.textContaining('En vivo · Los Prisioneros'), findsOneWidget);
    await tt.tap(find.text('Tren al Sur (En Vivo)'));
    await tt.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tt.pumpAndSettle();
    expect(p.current?.id, '1');
    expect(p.queue.map((x) => x.id), ['o', '1', 'z'], reason: 'la cola sigue');
    await tt.pumpWidget(const SizedBox());
    p.dispose();
    // Los relojes del reproductor (vigilante de carga) se terminan de correr.
    await tt.pump(const Duration(minutes: 5));
  });
}
