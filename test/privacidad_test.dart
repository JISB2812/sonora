// Panel de privacidad (plan 2 · 09.33): qué se guarda y botones de borrado.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/audio_cache.dart';
import 'package:sonora/core/diag.dart';
import 'package:sonora/core/image_cache.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/ui/privacy_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('tamaños legibles', () {
    expect(readableBytes(512), '512 B');
    expect(readableBytes(850 * 1024), '850 KB');
    expect(readableBytes(12 * 1024 * 1024), '12 MB');
    expect(readableBytes(3 * 1024 * 1024 * 1024 ~/ 2), '1.5 GB');
  });

  test('el registro se borra y sigue guardando', () async {
    final dir = Directory.systemTemp.createTempSync('sonora_priv_log');
    await Diag.attachFile(dir);
    Diag.log('algo viejo');
    expect(await Diag.bytes(), greaterThan(0));
    await Diag.clear();
    Diag.log('algo nuevo');
    await Diag.flush();
    final text = File('${dir.path}/sonora.jsonl').readAsStringSync();
    expect(text, isNot(contains('algo viejo')));
    expect(text, contains('algo nuevo'));
    expect(Diag.lines.any((l) => l.contains('algo viejo')), isFalse);
    await Diag.detachFile();
    dir.deleteSync(recursive: true);
  });

  test('las portadas se miden y se vacían', () async {
    final dir = Directory.systemTemp.createTempSync('sonora_priv_img');
    File('${dir.path}/a').writeAsBytesSync(Uint8List(1000));
    File('${dir.path}/b').writeAsBytesSync(Uint8List(500));
    ImageDiskCache.dirForTest = dir;
    expect(await ImageDiskCache.bytes(), 1500);
    await ImageDiskCache.clear();
    expect(await ImageDiskCache.bytes(), 0);
    ImageDiskCache.dirForTest = null;
    dir.deleteSync(recursive: true);
  });

  testWidgets('muestra lo guardado y borra con confirmación', (t) async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    final settings = Settings();
    final dir = Directory.systemTemp.createTempSync('sonora_priv');
    late AudioCache cache;
    await t.runAsync(() async {
      await lib.load(db: LibraryDb.memory());
      await settings.load();
      cache = AudioCache(settings, dir: dir);
      await cache.load();
      await cache.store('s1', AudioQuality.high, 'audio/mp4', [
        Uint8List(2048),
      ]);
    });
    lib.addToHistory(
      const Track(id: 'h1', title: 'Arriba', artist: 'X', durationSec: 9),
    );
    settings.setGeminiKey('clave-de-prueba');
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: lib),
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider<AudioCache?>.value(value: cache),
        ],
        child: const MaterialApp(home: PrivacyPage()),
      ),
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pump();
    expect(find.text('1 canciones'), findsOneWidget);
    expect(find.textContaining('1 canciones · 2 KB'), findsOneWidget);
    expect(find.textContaining('Gemini'), findsOneWidget);

    // Historial: pide confirmación y borra.
    await t.tap(find.widgetWithText(TextButton, 'Borrar').first);
    await t.pumpAndSettle();
    expect(find.text('¿Borrar el historial?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Borrar'));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pumpAndSettle();
    expect(lib.history, isEmpty);

    // Claves: se quitan.
    await t.scrollUntilVisible(find.text('Quitar'), 200);
    await t.tap(find.text('Quitar'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Quitar'));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pumpAndSettle();
    expect(settings.geminiKey, isEmpty);
    dir.deleteSync(recursive: true);
  });
}
