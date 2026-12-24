// Plan 2 · 03.24: la portada viaja de la tarjeta a la página del álbum.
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
import 'package:sonora/ui/album_page.dart';
import 'package:sonora/ui/widgets.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

class _Source extends FakeSource {
  @override
  Future<(Album, List<Track>)> album(String browseId) async =>
      (Album(id: browseId, title: 'Disco', artist: 'Ana'), const <Track>[]);
}

void main() {
  late List<ChangeNotifier> state;
  late _Source source;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    final s = Settings();
    await s.load();
    source = _Source();
    final d = Downloads(source, s, lib.db);
    state = [
      lib,
      s,
      d,
      PlayerController(source, lib, s, d, engine: FakeEngine()),
    ];
  });

  testWidgets('va y vuelve, aun con el mismo álbum en dos filas', (t) async {
    const album = Album(id: 'x', title: 'Disco', artist: 'Ana');
    await t.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MusicSource>.value(value: source),
          ChangeNotifierProvider.value(value: state[0] as Library),
          ChangeNotifierProvider.value(value: state[1] as Settings),
          ChangeNotifierProvider.value(value: state[2] as Downloads),
          ChangeNotifierProvider.value(value: state[3] as PlayerController),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ListView(
              children: const [
                AlbumRow(title: 'Álbumes', albums: [album, album]),
                AlbumRow(title: 'Sencillos', albums: [album]),
              ],
            ),
          ),
        ),
      ),
    );
    final from = t.getRect(find.byType(CoverHero).first);
    expect(from.width, 140);
    await t.tap(find.text('Disco').first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    // A mitad de camino hay una portada en vuelo, entre los dos tamaños.
    expect(t.takeException(), isNull);
    final sizes = [
      for (final e in find.byType(ClipRRect).evaluate()) e.size!.width,
    ];
    expect(sizes.any((w) => w > 141 && w < 199), isTrue, reason: '$sizes');
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(CoverHero)).width, 200);
    expect(t.widget<CoverHero>(find.byType(CoverHero)).tag, isNotNull);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(CoverHero).first), from);
    expect(t.takeException(), isNull);
  });
}
