// Controles multimedia de Windows (plan 2 · 04.38 y 07.27): las teclas
// funcionan con la app minimizada y Windows muestra qué suena.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/player_controller.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/core/windows_media.dart';

import 'fase1_reproduccion_test.dart' show song;
import 'player_controller_test.dart' show FakeEngine, FakeSource;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late PlayerController p;
  late List<Map<Object?, Object?>> sent;
  late DateTime clock;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load(db: LibraryDb.memory());
    final settings = Settings();
    await settings.load();
    final src = FakeSource();
    p = PlayerController(
      src,
      lib,
      settings,
      Downloads(src, settings, lib.db),
      engine: FakeEngine(),
    );
    sent = [];
    clock = DateTime(2026, 12, 31, 10);
    WindowsMedia.forceSupported = true;
    messenger.setMockMethodCallHandler(WindowsMedia.channel, (c) async {
      if (c.method == 'media') sent.add(c.arguments as Map);
      return true;
    });
  });
  tearDown(() {
    WindowsMedia.forceSupported = false;
    messenger.setMockMethodCallHandler(WindowsMedia.channel, null);
    p.dispose();
  });

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 30));

  Future<void> press(String button) async {
    await messenger.handlePlatformMessage(
      WindowsMedia.channel.name,
      WindowsMedia.channel.codec.encodeMethodCall(
        MethodCall('mediaButton', button),
      ),
      (_) {},
    );
    await settle();
  }

  test('sin canción los controles de Windows quedan apagados', () async {
    final m = WindowsMedia(p, MediaCommands(p, now: () => clock))..start();
    await settle();
    expect(sent.last['active'], isFalse);
    m.stop();
  });

  test('muestra la canción y si suena, sin repetir envíos', () async {
    final m = WindowsMedia(p, MediaCommands(p, now: () => clock))..start();
    await p.playList([song('a', title: 'Gracias a la vida')]);
    await settle();
    expect(sent.last, {
      'active': true,
      'playing': true,
      'title': 'Gracias a la vida',
      'artist': 'X',
    });
    final n = sent.length;
    p.notifyListeners();
    await settle();
    expect(sent.length, n, reason: 'nada cambió: no se vuelve a enviar');
    await p.pause();
    await settle();
    expect(sent.last['playing'], isFalse);
    m.stop();
  });

  test('las teclas del sistema manejan la música', () async {
    final m = WindowsMedia(p, MediaCommands(p, now: () => clock))..start();
    await p.playList([song('a'), song('b'), song('c')]);
    await settle();
    await press('next');
    expect(p.current?.id, 'b');
    clock = clock.add(const Duration(seconds: 1));
    await press('pause');
    expect(p.playing, isFalse);
    clock = clock.add(const Duration(seconds: 1));
    await press('play');
    expect(p.wantsPlay, isTrue);
    m.stop();
  });

  test('la misma tecla por dos caminos actúa una sola vez', () async {
    final c = MediaCommands(p, now: () => clock);
    await p.playList([song('a'), song('b'), song('c')]);
    await settle();
    // Teclado (ventana activa) y enseguida el sistema.
    expect(c.run('next'), isTrue);
    expect(c.run('next'), isFalse);
    await settle();
    expect(p.current?.id, 'b');
    // Pasado un rato, es otra pulsación.
    clock = clock.add(const Duration(milliseconds: 400));
    expect(c.run('next'), isTrue);
    await settle();
    expect(p.current?.id, 'c');
    // Reproducir/pausa por el teclado y «pausa» del sistema: una sola.
    clock = clock.add(const Duration(seconds: 1));
    expect(c.run('toggle'), isTrue);
    expect(c.run('pause'), isFalse);
    expect(c.run('desconocida'), isFalse);
  });

  test('si Windows no tiene controles, no se insiste', () async {
    messenger.setMockMethodCallHandler(WindowsMedia.channel, (c) async {
      sent.add(c.arguments as Map);
      return false;
    });
    final m = WindowsMedia(p, MediaCommands(p, now: () => clock))..start();
    await settle();
    await p.playList([song('a')]);
    await settle();
    expect(sent, hasLength(1));
    m.stop();
  });
}
