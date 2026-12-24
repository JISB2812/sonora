// Plan 2 · 04.25: el avance de la canción no redibuja la app entera.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/ui/kit/watch_player.dart';

import 'player_controller_test.dart' show FakeEngine, FakeSource, a, b;

void main() {
  late FakeEngine engine;
  late PlayerController p;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    final s = Settings();
    await s.load();
    final src = FakeSource();
    engine = FakeEngine();
    p = PlayerController(
      src,
      lib,
      s,
      Downloads(src, s, lib.db),
      engine: engine,
    );
  });

  testWidgets('avanzar no redibuja; pausar y cambiar de canción sí', (t) async {
    var builds = 0;
    final bar = <double>[];
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: p,
        child: MaterialApp(
          home: Column(
            children: [
              Builder(
                builder: (c) {
                  builds++;
                  final w = watchPlayer(c);
                  return Text('${w.current?.id} ${w.playing}');
                },
              ),
              PlayerProgress((_, v) {
                bar.add(v);
                return const SizedBox();
              }),
            ],
          ),
        ),
      ),
    );
    unawaited(p.playList([a, b]));
    await t.pump(const Duration(milliseconds: 10));
    engine.dur.add(const Duration(seconds: 100));
    engine.playing.add(true);
    await t.pump(const Duration(milliseconds: 10));
    expect(find.text('a true'), findsOneWidget);
    final before = builds;
    for (var i = 1; i <= 50; i++) {
      engine.position.add(Duration(milliseconds: 200 * i));
      await t.pump(const Duration(milliseconds: 10));
    }
    expect(builds, before);
    expect(bar.last, closeTo(0.1, 0.001));
    engine.playing.add(false);
    await t.pump(const Duration(milliseconds: 10));
    expect(find.text('a false'), findsOneWidget);
    unawaited(p.next());
    await t.pump(const Duration(milliseconds: 10));
    expect(find.textContaining('b '), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(engine.dispose);
    await t.pump(const Duration(minutes: 1));
  });
}
