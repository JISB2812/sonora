import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/backup.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';

const _a = Track(id: 'a', title: 'Canción A', artist: 'Uno', durationSec: 200);
const _b = Track(id: 'b', title: 'Canción B', artist: 'Dos');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'migra los datos de SharedPreferences (v1.7–v1.14) sin pérdida',
    () async {
      const pid = 'p1';
      SharedPreferences.setMockInitialValues({
        'profiles': jsonEncode([
          {'id': pid, 'name': 'Jere', 'color': 0xFF4FC3F7, 'pin': 'h'},
          {'id': 'p2', 'name': 'Ana', 'color': 0xFF81C784},
        ]),
        'favorites:$pid': jsonEncode([_a.toJson()]),
        'history:$pid': jsonEncode([_b.toJson(), _a.toJson()]),
        'playlists:$pid': jsonEncode([
          {
            'id': 'l1',
            'name': 'Gym',
            'src': 'Spotify',
            'tracks': [_b.toJson(), _a.toJson()],
          },
        ]),
        'follow:$pid': ['Uno'],
        'searches:$pid': ['hola'],
        'plays:$pid': jsonEncode({'Uno': 5, 'Dos': 1}),
        'total:$pid': 6,
        'months:$pid': jsonEncode({'2026-11': 6}),
        'metrics:$pid': jsonEncode({
          'sec': 600,
          'skips': 2,
          'errors': 1,
          'yearSec': {'2026': 600},
          'yearArtists': {
            '2026': {'Uno': 5},
          },
        }),
        'podsubs:$pid': jsonEncode([
          {'title': 'Pod', 'feed': 'https://x/feed'},
        ]),
        'podpos:$pid:ep1': 120,
        'podplayed:$pid': ['ep2'],
        'radios:$pid': jsonEncode([
          const Track(
            id: 'r',
            title: 'Radio',
            artist: '',
            kind: 'radio',
          ).toJson(),
        ]),
      });
      final db = LibraryDb.memory();
      final lib = Library();
      await lib.load(db: db);
      expect(lib.profiles.map((p) => p.name), ['Jere', 'Ana']);
      expect(lib.profiles.first.hasPin, isTrue);
      lib.selectProfile(lib.profiles.first);
      expect(lib.favorites, [_a]);
      expect(lib.history, [_b, _a]);
      expect(lib.playlists.single.name, 'Gym');
      expect(lib.playlists.single.source, 'Spotify');
      expect(lib.playlists.single.tracks, [_b, _a]);
      expect(lib.followed, ['Uno']);
      expect(lib.recentSearches, ['hola']);
      expect(lib.artistPlays['Uno'], 5);
      expect(lib.totalPlays, 6);
      expect(lib.monthPlays['2026-11'], 6);
      expect(lib.listenSec, 600);
      expect(lib.skips, 2);
      expect(lib.loadErrors, 1);
      expect(lib.topArtistOf(2026), 'Uno');
      expect(lib.isSubscribed('https://x/feed'), isTrue);
      expect(lib.podcastPosition('ep1'), 120);
      expect(lib.podcastPlayed('ep2'), isTrue);
      expect(lib.favoriteRadios.single.isRadio, isTrue);
      // Las canciones se guardan una sola vez aunque estén en varias tablas.
      expect(db.db.select('SELECT count(*) n FROM tracks').first['n'], 2);

      // Lo nuevo se suma a la base importada.
      lib.addToHistory(_a);
      expect(lib.artistPlays['Uno'], 6);
      expect(lib.totalPlays, 7);

      // Al volver a abrir no se importa dos veces.
      final again = Library();
      await again.load(db: db);
      again.selectProfile(again.profiles.first);
      expect(again.totalPlays, 7);
      expect(again.profiles.length, 2);
    },
  );

  test('versión sin perfiles: crea "Yo" con lo guardado', () async {
    SharedPreferences.setMockInitialValues({
      'favorites': jsonEncode([_a.toJson()]),
    });
    final lib = Library();
    await lib.load(db: LibraryDb.memory());
    expect(lib.profiles.single.name, 'Yo');
    expect(lib.favorites, [_a]);
  });

  test(
    'historial ilimitado: cada reproducción con lo escuchado y saltos',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = LibraryDb.memory();
      final lib = Library();
      await lib.load(db: db);
      lib.addToHistory(_a);
      lib.addListen(40);
      lib.addToHistory(_b);
      lib.addListen(5);
      lib.addSkip();
      lib.addToHistory(_a);
      final rows = db.db.select(
        'SELECT track_id, listened, skipped FROM plays ORDER BY id',
      );
      expect([for (final r in rows) r['track_id']], ['a', 'b', 'a']);
      expect(rows[0]['listened'], 40);
      expect(rows[1]['skipped'], 1);
      expect(lib.topTracks().first.$1, _a);
      expect(lib.skipsByTrack(), {'b': 1});
      // Reabrir: las cifras salen de la base.
      final again = Library();
      await again.load(db: db);
      expect(again.totalPlays, 3);
      expect(again.listenSec, 45);
      expect(again.skips, 1);
      expect(again.history, [_a, _b]);
    },
  );

  test('borrar perfil borra todo lo suyo (cascada)', () async {
    SharedPreferences.setMockInitialValues({});
    final db = LibraryDb.memory();
    final lib = Library();
    await lib.load(db: db);
    final ana = lib.addProfile('Ana');
    lib.selectProfile(ana);
    lib.toggleFavorite(_a);
    lib.createPlaylist('x', tracks: [_a, _b]);
    lib.addToHistory(_b);
    lib.deleteProfile(ana);
    for (final t in ['favorites', 'playlists', 'playlist_items', 'plays']) {
      expect(
        db.db.select('SELECT count(*) n FROM $t').first['n'],
        0,
        reason: t,
      );
    }
  });

  test('copia de seguridad incluye la base y la restaura', () async {
    SharedPreferences.setMockInitialValues({'accent': 3});
    final db = LibraryDb.memory();
    final lib = Library();
    await lib.load(db: db);
    lib.toggleFavorite(_a);
    lib.createPlaylist('Viaje', tracks: [_b]);
    lib.addToHistory(_a);
    final prefs = await SharedPreferences.getInstance();
    final text = Backup.export(prefs, db: db);
    expect(jsonDecode(text)['version'], 2);

    final other = LibraryDb.memory();
    await Backup.restore(prefs, text, db: other);
    final lib2 = Library();
    await lib2.load(db: other);
    expect(lib2.favorites, [_a]);
    expect(lib2.playlists.single.name, 'Viaje');
    expect(lib2.totalPlays, 1);
  });

  test('transacción: si algo falla no queda nada a medias', () {
    final db = LibraryDb.memory();
    expect(
      () => db.tx(() {
        db.putTrack(_a);
        throw StateError('corte');
      }),
      throwsStateError,
    );
    expect(db.db.select('SELECT count(*) n FROM tracks').first['n'], 0);
    expect(db.integrity(), 'ok');
    expect(db.userVersion, LibraryDb.schemaVersion);
  });

  test('estadísticas de fuentes', () {
    final db = LibraryDb.memory();
    db.recordSource('newpipe', true, 800);
    db.recordSource('newpipe', false, 0);
    db.recordSource('explode', true, 2000);
    final s = db.sourceStats();
    expect(s['newpipe']!.$1, 1);
    expect(s['newpipe']!.$2, 1);
    expect(s['explode']!.$3, 2000);
  });
}
