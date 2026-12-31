// Ajuste de sincronía de la letra por canción (plan 2 · 06.53).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/lyrics.dart';
import 'package:sonora/core/lyrics_offset.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/ui/lyrics_view.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource;

const _song = Track(id: 'letra001', title: 'T', artist: 'A', durationSec: 60);

class FixedLyrics extends LyricsService {
  @override
  Future<Lyrics> get(Track t) async => const Lyrics(
    synced: [
      LyricLine(Duration.zero, 'uno'),
      LyricLine(Duration(seconds: 5), 'dos'),
      LyricLine(Duration(seconds: 10), 'tres'),
    ],
  );
}

void main() {
  test('se guarda por canción, con tope, y se lee igual', () async {
    SharedPreferences.setMockInitialValues({});
    await LyricsOffset.set('a', const Duration(milliseconds: 1500));
    await LyricsOffset.set('b', const Duration(seconds: 30));
    expect(await LyricsOffset.of('a'), const Duration(milliseconds: 1500));
    expect(await LyricsOffset.of('b'), LyricsOffset.limit);
    expect(await LyricsOffset.of('c'), Duration.zero);
    await LyricsOffset.set('a', Duration.zero);
    expect(await LyricsOffset.of('a'), Duration.zero);
    expect(LyricsOffset.label(const Duration(milliseconds: 1500)), '+1,5 s');
    expect(LyricsOffset.label(const Duration(milliseconds: -500)), '−0,5 s');
  });

  testWidgets('los botones corren la letra y la vuelven a su lugar', (t) async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    final settings = Settings();
    await t.runAsync(() async {
      await lib.load(db: LibraryDb.memory());
      await settings.load();
    });
    final src = FakeSource();
    final p = PlayerController(
      src,
      lib,
      settings,
      Downloads(src, settings, lib.db),
      engine: FakeEngine(),
    );
    await t.pumpWidget(
      MultiProvider(
        providers: [
          Provider<LyricsService>.value(value: FixedLyrics()),
          ChangeNotifierProvider.value(value: p),
          ChangeNotifierProvider.value(value: settings),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SizedBox(height: 600, child: LyricsView(_song))),
        ),
      ),
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump();
    expect(find.text('dos'), findsOneWidget);
    await t.tap(find.byTooltip('Adelantar la letra medio segundo'));
    await t.tap(find.byTooltip('Adelantar la letra medio segundo'));
    await t.pump();
    expect(find.text('Letra +1,0 s'), findsOneWidget);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    expect(
      await t.runAsync(() => LyricsOffset.of(_song.id)),
      const Duration(seconds: 1),
    );
    // Tocar el aviso la deja como venía.
    await t.tap(find.text('Letra +1,0 s'));
    await t.pump();
    expect(find.textContaining('Letra'), findsNothing);
    await t.pumpWidget(const SizedBox());
    p.dispose();
  });
}
