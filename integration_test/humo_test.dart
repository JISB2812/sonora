// Prueba de humo (plan 2 · 08.24): la app entera en Android contra un YouTube
// simulado. Abre, busca, toca una canción, suena 30 s, salta y pasa a otra.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/diag.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/main.dart' as app;
import 'package:sonora/ui/app_shell.dart';
import 'package:sonora/ui/profiles_page.dart';

import '../test/fakes/fake_youtube.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('abrir, buscar y sonar 30 segundos', (t) async {
    final yt = await FakeYouTube.start(seconds: 45)
      ..latency = const Duration(milliseconds: 80)
      ..install();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarded', true);
    // main() pone sus propios avisos de error; la prueba necesita los suyos.
    final onError = FlutterError.onError;
    final onPlatform = PlatformDispatcher.instance.onError;

    Future<void> until(
      bool Function() ok,
      String what, [
      int seconds = 40,
    ]) async {
      final sw = Stopwatch()..start();
      while (!ok()) {
        if (sw.elapsed.inSeconds > seconds) {
          // ignore: avoid_print
          print(Diag.lines.join('\n'));
          fail('no pasó: $what');
        }
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    try {
      app.main();
      final shell = find.byType(AppShell), ask = find.byType(ProfilesPage);
      await until(
        () => shell.evaluate().isNotEmpty || ask.evaluate().isNotEmpty,
        'abrir la app',
        90,
      );
      if (shell.evaluate().isEmpty) {
        await t.tap(find.text('Yo').first);
        await until(() => shell.evaluate().isNotEmpty, 'entrar al perfil');
      }
      shellTab.value = 1;
      await until(
        () => find.byType(SearchBar).evaluate().isNotEmpty,
        'abrir Buscar',
      );
      await t.enterText(find.byType(SearchBar), 'marea');
      await t.testTextInput.receiveAction(TextInputAction.search);
      final row = find.text('Marea falsa');
      await until(() => row.evaluate().isNotEmpty, 'encontrar la canción');
      await t.tap(row.first);
      final p = t.element(shell).read<PlayerController>();
      await until(() => p.playing && p.position.inSeconds >= 1, 'que suene');
      expect(p.current?.title, 'Marea falsa');

      final sw = Stopwatch()..start();
      final from = p.position;
      await until(() => p.position.inSeconds >= 31, 'sonar 30 s', 60);
      final played = p.position - from;
      expect(
        (sw.elapsed - played).inSeconds.abs(),
        lessThan(6),
        reason: 'sonó sin parones: $played en ${sw.elapsed}',
      );

      await p.seek(const Duration(seconds: 10));
      await until(
        () => p.position.inSeconds >= 11 && p.position.inSeconds < 20,
        'saltar',
      );
      final before = p.current;
      await p.next();
      await until(
        () => p.current != before && p.playing && p.position.inSeconds >= 2,
        'pasar a la siguiente',
      );
      await p.pause();
      await until(() => !p.playing, 'pausar');
      // ignore: avoid_print
      print('HUMO: ${yt.blocks} tramos de audio, motor ${p.engine?.name}');
    } finally {
      FlutterError.onError = onError;
      PlatformDispatcher.instance.onError = onPlatform;
      FakeYouTube.uninstall();
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 500));
  }, timeout: const Timeout(Duration(minutes: 6)));
}
