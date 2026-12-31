// v1.54: nombres de equipo amigables y revisión del manifiesto de Android.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sonora/core/csv_export.dart';
import 'package:sonora/core/deezer_import.dart';
import 'package:sonora/core/device_form.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/spotify_import.dart';
import 'package:sonora/ui/playlists_page.dart' show TrashPage;
import 'package:sonora/core/settings.dart';
import 'package:sonora/ui/welcome_page.dart';

void main() {
  group('nombre del equipo en la red (11.50)', () {
    test('tipo y marca', () {
      expect(friendlyDeviceName(DeviceForm.tv, 'TCL', 'ab12cd'), 'TV TCL');
      expect(
        friendlyDeviceName(DeviceForm.phone, 'samsung', 'ab12cd'),
        'Celular Samsung',
      );
      expect(
        friendlyDeviceName(DeviceForm.tablet, ' Lenovo ', 'x'),
        'Tablet Lenovo',
      );
    });

    test('sin marca: tipo y un código corto', () {
      expect(friendlyDeviceName(DeviceForm.tv, '', 'ab12cd'), 'TV AB12');
      expect(
        friendlyDeviceName(DeviceForm.phone, 'unknown', 'ff00aa'),
        'Celular FF00',
      );
      expect(friendlyDeviceName(DeviceForm.phone, '', 'ab'), 'Celular ab');
    });
  });

  group('manifiesto de Android (08.46)', () {
    final m = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    test('la TV lo acepta: sin táctil obligatorio, con banner y lanzador', () {
      expect(
        m,
        contains(
          '<uses-feature android:name="android.hardware.touchscreen" '
          'android:required="false"/>',
        ),
      );
      expect(
        m,
        contains(
          '<uses-feature android:name="android.software.leanback" '
          'android:required="false"/>',
        ),
      );
      expect(m, contains('android.intent.category.LEANBACK_LAUNCHER'));
      expect(m, contains('android:banner="@drawable/banner"'));
      expect(
        File('android/app/src/main/res/drawable-xhdpi/banner.png').existsSync(),
        isTrue,
      );
    });

    test('la música sigue en segundo plano', () {
      expect(
        m,
        contains('android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK'),
      );
      expect(m, contains('android:foregroundServiceType="mediaPlayback"'));
      expect(m, contains('android.permission.WAKE_LOCK'));
    });

    test('no pide permisos que no usa', () {
      for (final p in const [
        'RECORD_AUDIO',
        'ACCESS_FINE_LOCATION',
        'ACCESS_COARSE_LOCATION',
        'READ_CONTACTS',
        'CAMERA',
        'READ_EXTERNAL_STORAGE',
        'WRITE_EXTERNAL_STORAGE',
        'READ_PHONE_STATE',
      ]) {
        expect(m, isNot(contains('android.permission.$p')), reason: p);
      }
    });

    test('cada componente dice si se abre desde afuera (Android 12+)', () {
      final tags = RegExp(
        r'<(activity|service|receiver|provider)\b[^>]*>',
        dotAll: true,
      ).allMatches(m).map((e) => e[0]!).toList();
      expect(tags, isNotEmpty);
      for (final t in tags) {
        expect(t, contains('android:exported='), reason: t);
      }
    });
  });

  group('importar de Deezer (07.30)', () {
    test('reconoce los enlaces', () {
      for (final l in const [
        'https://www.deezer.com/es/playlist/1479458365',
        'https://deezer.com/album/302127',
        'https://www.deezer.com/en-us/playlist/908622995?utm_source=x',
        'https://link.deezer.com/s/30Ab1cD',
        'mirá esta lista https://www.deezer.com/playlist/1 está buena',
      ]) {
        expect(DeezerImport.isDeezerLink(l), isTrue, reason: l);
      }
      expect(DeezerImport.isDeezerLink('https://open.spotify.com/x'), isFalse);
      expect(DeezerImport.isDeezerLink('https://www.deezer.com/es/'), isFalse);
    });

    test('lee una lista de varias páginas', () async {
      final asked = <String>[];
      final c = MockClient((r) async {
        asked.add(r.url.toString());
        final u = r.url.toString();
        Object body;
        if (u == 'https://api.deezer.com/playlist/77') {
          body = {'title': 'Para el auto', 'nb_tracks': 3};
        } else if (u.endsWith('/playlist/77/tracks?limit=100&index=0')) {
          body = {
            'data': [
              {
                'title': 'Té para tres',
                'artist': {'name': 'Soda Stereo'},
              },
              {
                'title': 'Lamento boliviano',
                'artist': {'name': 'Enanitos Verdes'},
              },
            ],
            'next':
                'https://api.deezer.com/playlist/77/tracks?limit=100&index=2',
          };
        } else if (u.endsWith('index=2')) {
          body = {
            'data': [
              {
                'title': 'Mariposa tecknicolor',
                'artist': {'name': 'Fito Páez'},
              },
              'basura',
            ],
            // Un «next» que lleva a otro lado no se sigue.
            'next': 'https://otro.sitio/robar',
          };
        } else {
          return http.Response('no', 404);
        }
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      });
      final l = await DeezerImport.fetch(
        'https://www.deezer.com/es/playlist/77',
        client: c,
      );
      expect(l.name, 'Para el auto');
      expect(
        [for (final s in l.songs) s.query],
        [
          'Té para tres Soda Stereo',
          'Lamento boliviano Enanitos Verdes',
          'Mariposa tecknicolor Fito Páez',
        ],
      );
      expect(l.partial, isFalse);
      expect(asked.where((u) => u.contains('otro.sitio')), isEmpty);
    });

    test(
      'un álbum usa el artista del disco si falta el de la canción',
      () async {
        final c = MockClient((r) async {
          final u = r.url.toString();
          final body = u.endsWith('/album/5')
              ? {
                  'title': 'Clics modernos',
                  'artist': {'name': 'Charly García'},
                }
              : {
                  'data': [
                    {'title': 'Nos siguen pegando abajo'},
                  ],
                };
          return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
        });
        final l = await DeezerImport.fetch('deezer.com/album/5', client: c);
        expect(l.songs.single.artist, 'Charly García');
      },
    );

    test('lista privada o que no existe: aviso claro', () async {
      final c = MockClient(
        (r) async => http.Response(
          jsonEncode({
            'error': {
              'type': 'DataException',
              'message': 'no data',
              'code': 800,
            },
          }),
          200,
        ),
      );
      expect(
        () =>
            DeezerImport.fetch('https://www.deezer.com/playlist/9', client: c),
        throwsA(predicate((e) => '$e'.contains('¿Es pública?'))),
      );
    });

    test('enlace corto de la app: sigue la redirección', () async {
      final c = MockClient((r) async {
        final u = r.url.toString();
        if (u.startsWith('https://link.deezer.com/')) {
          return http.Response(
            '',
            302,
            headers: {'location': 'https://www.deezer.com/es/playlist/12?h=1'},
          );
        }
        final body = u.endsWith('/playlist/12')
            ? {'title': 'Corta'}
            : {
                'data': [
                  {
                    'title': 'Persiana americana',
                    'artist': {'name': 'Soda Stereo'},
                  },
                ],
              };
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      });
      final l = await DeezerImport.fetch(
        'https://link.deezer.com/s/30Ab1cD',
        client: c,
      );
      expect(l.name, 'Corta');
      expect(l.songs, hasLength(1));
    });
  });

  group('bienvenida en la TV (11.46)', () {
    Future<void> open(WidgetTester t, String form) async {
      SharedPreferences.setMockInitialValues({});
      final lib = Library();
      await t.runAsync(() => lib.load(db: LibraryDb.memory()));
      final s = Settings();
      await t.runAsync(s.load);
      // Después de leer los ajustes, que traen la elección guardada.
      DeviceInfo.choice = form;
      await t.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: lib),
            ChangeNotifierProvider.value(value: s),
          ],
          child: const MaterialApp(home: WelcomePage()),
        ),
      );
      await t.pump();
    }

    tearDown(() => DeviceInfo.choice = 'auto');

    testWidgets('explica el control remoto', (t) async {
      await open(t, 'tv');
      for (final (_, line) in tvRemoteHints) {
        expect(find.text(line), findsOneWidget);
      }
      expect(
        find.text('Pasá la música a la TV o la PC con un toque.'),
        findsNothing,
      );
    });

    testWidgets('en el celular cuenta qué hace la app', (t) async {
      await open(t, 'phone');
      expect(
        find.text('Pasá la música a la TV o la PC con un toque.'),
        findsOneWidget,
      );
      expect(find.text(tvRemoteHints.first.$2), findsNothing);
    });
  });
  group('exportar a CSV (06.46)', () {
    const a = Track(
      id: 'abc123def45',
      title: 'Gracias a la vida',
      artist: 'Violeta Parra',
      durationSec: 260,
    );
    const b = Track(
      id: 'zzz123def45',
      title: 'Hola, "mundo"',
      artist: '=Raro',
      durationSec: 0,
    );

    test('arma una planilla legible y que se vuelve a importar', () {
      final list = Playlist('p1', 'Viaje', [a, b])
        ..added['abc123def45'] = DateTime(2026, 12, 1).millisecondsSinceEpoch;
      final csv = CsvExport.build(
        plays: [(DateTime(2026, 12, 30, 21, 5), a)],
        favorites: [a],
        playlists: [list],
      );
      expect(csv.startsWith('\uFEFF'), isTrue, reason: 'acentos en Excel');
      final lines = csv.trim().split('\r\n');
      expect(lines, hasLength(5));
      expect(lines[1], startsWith('Favorita,,Gracias a la vida,Violeta Parra'));
      expect(
        lines[1],
        endsWith('https://music.youtube.com/watch?v=abc123def45'),
      );
      expect(lines[2], contains('2026-12-01T00:00:00'));
      // Comas y comillas entre comillas; lo que parece fórmula, apagado.
      expect(lines[3], contains('"Hola, ""mundo"""'));
      expect(lines[3], contains(",'=Raro,"));
      expect(lines[4], startsWith('Escuchada,,'));
      expect(lines[4], contains('2026-12-30T21:05:00'));

      final back = SpotifyImport.parseText(csv);
      expect(
        [for (final s in back) s.query],
        [
          'Gracias a la vida Violeta Parra',
          'Gracias a la vida Violeta Parra',
          'Hola, "mundo" =Raro',
          'Gracias a la vida Violeta Parra',
        ],
      );
    });

    test('vacío: solo los títulos', () {
      final csv = CsvExport.build(plays: [], favorites: [], playlists: []);
      expect(csv.trim().split('\r\n'), hasLength(1));
    });
  });
  group('papelera de listas (06.44)', () {
    const a = Track(id: 'a1', title: 'A', artist: 'X', durationSec: 100);
    const b = Track(id: 'b1', title: 'B', artist: 'X', durationSec: 100);

    Future<Library> lib0() async {
      SharedPreferences.setMockInitialValues({});
      final lib = Library();
      await lib.load(db: LibraryDb.memory());
      return lib;
    }

    test('lo borrado se recupera con sus canciones', () async {
      final lib = await lib0();
      final l = lib.createPlaylist('Viaje', tracks: [a, b])..pinned = true;
      lib.deletePlaylist(l);
      expect(lib.playlists, isEmpty);
      final trash = lib.trashedPlaylists();
      expect(trash.single.$2.name, 'Viaje');
      final back = lib.restorePlaylist(l.id)!;
      expect(lib.playlists.single.name, 'Viaje');
      expect(back.tracks, [a, b]);
      expect(back.pinned, isTrue);
      expect(lib.trashedPlaylists(), isEmpty);
      // Sobrevive a volver a abrir.
      final again = Library();
      await again.load(db: lib.db);
      expect(again.playlists.single.tracks, hasLength(2));
    });

    test('pasados 30 días ya no está', () async {
      final lib = await lib0();
      lib.deletePlaylist(lib.createPlaylist('Vieja', tracks: [a]));
      final later = DateTime.now().add(const Duration(days: 31));
      expect(lib.trashedPlaylists(now: later), isEmpty);
      expect(lib.trashedPlaylists(), hasLength(1));
    });

    test('si volvió otra con el mismo id, entra como copia', () async {
      final lib = await lib0();
      final l = lib.createPlaylist('Doble', tracks: [a]);
      lib.deletePlaylist(l);
      lib.playlists.add(Playlist(l.id, 'De otro equipo', [b]));
      final back = lib.restorePlaylist(l.id)!;
      expect(back.id, isNot(l.id));
      expect(lib.playlists.map((x) => x.name), ['De otro equipo', 'Doble']);
    });

    test('vaciar: una o todas', () async {
      final lib = await lib0();
      final x = lib.createPlaylist('X');
      final y = lib.createPlaylist('Y');
      lib
        ..deletePlaylist(x)
        ..deletePlaylist(y);
      expect(lib.trashedPlaylists().map((e) => e.$2.name), ['Y', 'X']);
      lib.emptyTrash(x.id);
      expect(lib.trashedPlaylists().map((e) => e.$2.name), ['Y']);
      lib.emptyTrash();
      expect(lib.trashedPlaylists(), isEmpty);
      expect(lib.restorePlaylist(y.id), isNull);
    });

    test('una papelera ilegible no frena nada', () async {
      final lib = await lib0();
      lib.db.set(lib.current!.id, 'trash:playlists', '[{"at": 1, "list"');
      expect(lib.trashedPlaylists(), isEmpty);
      lib.deletePlaylist(lib.createPlaylist('Z'));
      expect(lib.trashedPlaylists(), hasLength(1));
    });

    testWidgets('la pantalla recupera una lista', (t) async {
      final lib = (await t.runAsync(lib0))!;
      lib.deletePlaylist(lib.createPlaylist('Para correr', tracks: [a]));
      await t.pumpWidget(
        ChangeNotifierProvider.value(
          value: lib,
          child: const MaterialApp(home: TrashPage()),
        ),
      );
      expect(find.text('Para correr'), findsOneWidget);
      expect(find.textContaining('se borra en 30 días'), findsOneWidget);
      await t.tap(find.text('Recuperar'));
      await t.pump();
      expect(lib.playlists.single.name, 'Para correr');
      expect(find.textContaining('No hay listas borradas'), findsOneWidget);
    });
  });
}
