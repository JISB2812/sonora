import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/auto_downloads.dart';
import 'package:sonora/core/downloads.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/lyrics.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/core/ytmusic.dart';
import 'package:sonora/ui/kit/tv_focus.dart';
import 'package:sonora/ui/kit/tv_keyboard.dart';

Track tr(String id, [int d = 200]) =>
    Track(id: id, title: id, artist: 'X', durationSec: d);

/// Sirve [body] desde un servidor local, como haría el proxy.
class FileSource extends MusicSource {
  FileSource(this.base);
  final Uri base;

  @override
  Future<AudioSource> downloadUrl(String id, AudioQuality quality) async =>
      AudioSource(base.resolve(id));
}

Map<String, dynamic> _text(String t) => {
  'runs': [
    {'text': t},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('guardado automático', () {
    const mb = 1024 * 1024;

    test('respeta el límite y prefiere las más escuchadas', () {
      final p = AutoDownloads.plan(
        wanted: [tr('a'), tr('b'), tr('c'), tr('d')],
        have: {'vieja': 4 * mb, 'b': 4 * mb},
        manual: {'c'},
        limit: 10 * mb,
      );
      // a entra; b ya está; c la guardó la persona; d no entra.
      expect(p.get.map((t) => t.id), ['a']);
      expect(p.drop, ['vieja']);
    });

    test('con lugar de sobra no borra nada', () {
      final p = AutoDownloads.plan(
        wanted: [tr('a')],
        have: {'vieja': 4 * mb},
        manual: {},
        limit: 100 * mb,
      );
      expect(p.get, hasLength(1));
      expect(p.drop, isEmpty);
    });

    test('lo recién bajado no se borra en la vuelta siguiente', () {
      const limit = 5 * mb;
      final first = AutoDownloads.plan(
        wanted: [tr('a')],
        have: {},
        manual: {},
        limit: limit,
      );
      expect(first.get, hasLength(1));
      final again = AutoDownloads.plan(
        wanted: [tr('a')],
        have: {'a': (AutoDownloads.estimate(tr('a')) * 1.2).round()},
        manual: {},
        limit: limit,
      );
      expect(again.get, isEmpty);
      expect(again.drop, isEmpty);
    });
  });

  group('descargas', () {
    late Directory dir;
    late HttpServer server;
    late Library lib;
    late Downloads dl;
    late FileSource source;
    late Settings settings;
    final m4a = [0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, ...List.filled(500, 7)];

    setUp(() async {
      HttpOverrides.global = null;
      dir = await Directory.systemTemp.createTemp('sonora_dl');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => dir.path,
          );
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) async {
        if (r.uri.path == '/html') {
          r.response.write('<!DOCTYPE html><html>no sos humano</html>');
        } else {
          r.response.add(m4a);
        }
        await r.response.close();
      });
      SharedPreferences.setMockInitialValues({});
      lib = Library();
      await lib.load();
      settings = Settings();
      await settings.load();
      source = FileSource(Uri.parse('http://127.0.0.1:${server.port}/'));
      dl = Downloads(source, settings, lib.db);
      await dl.load();
    });
    tearDown(() async {
      await server.close(force: true);
      await dir.delete(recursive: true);
    });

    test('guarda en m4a y sobrevive a reiniciar', () async {
      expect(await dl.download(tr('a'), auto: true), isTrue);
      expect(dl.localPath('a'), endsWith('a.m4a'));
      expect(dl.autoSizes, {'a': m4a.length});
      final again = Downloads(source, settings, lib.db);
      await again.load();
      expect(again.isAuto('a'), isTrue);
      expect(again.localPath('a'), endsWith('a.m4a'));
    });

    test('pedirla a mano la protege del borrado automático', () async {
      await dl.download(tr('a'), auto: true);
      await dl.download(tr('a'));
      expect(dl.isAuto('a'), isFalse);
      expect(dl.isDownloaded(tr('a')), isTrue);
    });

    test('una página de error no se guarda como canción', () async {
      expect(await dl.download(tr('html'), auto: true), isFalse);
      expect(dl.isDownloaded(tr('html')), isFalse);
      // Solo queda la lista de pendientes (05.27): ningún audio a medias.
      expect([
        for (final f in Directory('${dir.path}/downloads').listSync())
          if (!f.path.endsWith('queue.json')) f.path,
      ], isEmpty);
    });

    test('un archivo dañado deja de usarse', () async {
      await dl.download(tr('a'), auto: true);
      await dl.download(tr('b'));
      await dl.reportBroken(tr('a'));
      await dl.reportBroken(tr('b'));
      expect(dl.localPath('a'), isNull);
      expect(dl.localPath('b'), isNull);
      // La manual no se borra sin preguntar.
      expect(dl.isDownloaded(tr('a')), isFalse);
      expect(dl.isDownloaded(tr('b')), isTrue);
    });
  });

  group('letras (07.23)', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('usa YouTube Music si LRCLIB no tiene', () async {
      final s = LyricsService(
        client: MockClient((_) async => http.Response('[]', 200)),
        fallback: (_) async => 'una línea\notra',
      );
      expect((await s.get(tr('a'))).plain, 'una línea\notra');
    });

    test('un corte de red no se recuerda como «sin letra»', () async {
      var up = false;
      final s = LyricsService(
        client: MockClient((_) async {
          if (!up) throw const SocketException('sin red');
          return http.Response(
            '[{"syncedLyrics":"[00:01.00] hola","plainLyrics":"hola"}]',
            200,
          );
        }),
      );
      expect((await s.get(tr('b'))).isEmpty, isTrue);
      up = true;
      expect((await s.get(tr('b'))).synced.single.text, 'hola');
    });
  });

  test('momentos, listas, letra y sugerencias de YTM', () {
    final moods = YtMusic.parseMoods({
      'contents': {
        'gridRenderer': {
          'header': {
            'gridHeaderRenderer': {'title': _text('Géneros')},
          },
          'items': [
            {
              'musicNavigationButtonRenderer': {
                'buttonText': _text('Rock'),
                'solid': {'leftStripeColor': 4294901760},
                'clickCommand': {
                  'browseEndpoint': {'browseId': 'x', 'params': 'p1'},
                },
              },
            },
          ],
        },
      },
    });
    expect(moods.single.title, 'Rock');
    expect(moods.single.section, 'Géneros');
    expect(moods.single.color, 0xFFFF0000);

    Map<String, dynamic> two(String id) => {
      'musicTwoRowItemRenderer': {
        'title': _text('Lista $id'),
        'subtitle': _text('YouTube Music'),
        'navigationEndpoint': {
          'browseEndpoint': {'browseId': id},
        },
      },
    };
    expect(
      YtMusic.parseMoodPlaylists({
        'contents': [two('VLabc'), two('MPREalbum'), two('VLabc')],
      }).map((l) => l.id),
      ['VLabc'],
    );
    expect(
      YtMusic.lyricsId({
        'contents': [
          {
            'browseEndpoint': {'browseId': 'MPTRx'},
          },
          {
            'browseEndpoint': {'browseId': 'MPLYt_1'},
          },
        ],
      }),
      'MPLYt_1',
    );
    expect(
      YtMusic.parseLyrics({
        'contents': {
          'musicDescriptionShelfRenderer': {'description': _text('a\r\nb')},
        },
      }),
      'a\nb',
    );
    expect(
      YtMusic.parseSuggestions({
        'contents': [
          {
            'searchSuggestionRenderer': {
              'suggestion': {
                'runs': [
                  {'text': 'soda '},
                  {'text': 'stereo'},
                ],
              },
            },
          },
        ],
      }),
      ['soda stereo'],
    );
  });

  testWidgets('teclado de TV: se escribe solo con flechas y OK (01.26)', (
    t,
  ) async {
    final c = TextEditingController();
    addTearDown(c.dispose);
    final typed = <String>[];
    String? sent;
    await t.pumpWidget(
      MaterialApp(
        home: DpadNavigator(
          child: Scaffold(
            body: SizedBox(
              width: 340,
              child: TvKeyboard(
                controller: c,
                onChanged: typed.add,
                onSubmitted: (v) => sent = v,
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> press(LogicalKeyboardKey k) async {
      await t.sendKeyEvent(k);
      await t.pump();
    }

    Focus.of(t.element(find.text('A'))).requestFocus();
    await t.pump();
    await press(LogicalKeyboardKey.enter); // a
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.enter); // b
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter); // i
    expect(c.text, 'abi');
    expect(typed, ['a', 'ab', 'abi']);
    await t.tap(find.byIcon(Icons.backspace_outlined));
    await t.tap(find.byIcon(Icons.space_bar));
    expect(c.text, 'ab ');
    await t.tap(find.byIcon(Icons.search));
    expect(sent, 'ab ');
    await t.tap(find.byIcon(Icons.clear));
    expect(c.text, '');
  });
}
