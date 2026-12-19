import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/playlist_tools.dart';
import 'package:sqlite3/sqlite3.dart';

Track _t(String id, String artist, {String? title, int d = 200}) =>
    Track(id: id, title: title ?? id, artist: artist, durationSec: d);

Future<Library> _lib([LibraryDb? db]) async {
  SharedPreferences.setMockInitialValues({});
  final lib = Library();
  await lib.load(db: db ?? LibraryDb.memory());
  return lib;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'filtros: texto, artista (con colaboraciones), estilo, duración y orden',
    () {
      final ts = [
        _t('1', 'Bad Bunny', title: 'Tití Me Preguntó', d: 240),
        _t('2', 'Soda Stereo', title: 'De Música Ligera', d: 210),
        _t('3', 'Karol G & Bad Bunny', title: 'Ahora Me Llama', d: 170),
        _t('4', 'Los Palmeras', title: 'Bombón Asesino (Cumbia)', d: 330),
      ];
      String? style(Track t) =>
          {'1': 'Reggaetón', '3': 'Reggaetón', '2': 'Rock'}[t.id] ??
          guessStyle(t);
      List<String> ids(TrackFilter f) =>
          f.apply(ts, styleOf: style).map((t) => t.id).toList();
      expect(ids(const TrackFilter(query: 'musica')), ['2']); // sin tildes
      expect(ids(const TrackFilter(artists: {'Bad Bunny'})), ['1', '3']);
      expect(ids(const TrackFilter(styles: {'Cumbia'})), ['4']);
      expect(ids(const TrackFilter(duration: DurationFilter.short)), ['3']);
      expect(ids(const TrackFilter(duration: DurationFilter.long)), ['4']);
      expect(ids(const TrackFilter(sort: TrackSort.title)), [
        '3',
        '4',
        '2',
        '1',
      ]);
      expect(
        ids(
          const TrackFilter(styles: {'Reggaetón'}, sort: TrackSort.durationAsc),
        ),
        ['3', '1'],
      );
      expect(const TrackFilter(styles: {'x'}, onlyFavorites: true).count, 2);
    },
  );

  test(
    'listas: mover, copiar, quitar varias y deshacer, unir y repetidas',
    () async {
      final lib = await _lib();
      final a = lib.createPlaylist(
        'A',
        tracks: [_t('1', 'X'), _t('2', 'Y'), _t('3', 'Z')],
      );
      final b = lib.createPlaylist('B', tracks: [_t('3', 'Z')]);
      // Mover 1 y 3: 3 ya estaba en B (no se duplica) y ambas salen de A.
      expect(lib.moveTracks(a, b, [_t('1', 'X'), _t('3', 'Z')]), 1);
      expect(a.tracks.map((t) => t.id), ['2']);
      expect(b.tracks.map((t) => t.id), ['3', '1']);
      // Copiar deja la original.
      lib.moveTracks(b, a, [_t('3', 'Z')], copy: true);
      expect(b.tracks.length, 2);
      expect(a.tracks.map((t) => t.id), ['2', '3']);
      // Quitar varias y deshacer en su lugar.
      final removed = lib.removeTracksFrom(b, {'3', '1'});
      expect(b.tracks, isEmpty);
      lib.restoreTracks(b, removed);
      expect(b.tracks.map((t) => t.id), ['3', '1']);
      // Unir en una nueva sin repetir.
      final c = lib.createPlaylist('C');
      expect(lib.mergePlaylists(c, [a, b], deleteSources: true), 3);
      expect(lib.playlists.map((l) => l.name), ['C']);
      // Repetidas por título y artista (otra versión del mismo tema).
      lib.addManyToPlaylist(c, [_t('9', 'X', title: '1')]);
      expect(lib.removeDuplicates(c), 1);
      // Duplicar y fijar.
      final d = lib.duplicatePlaylist(c);
      lib.togglePin(d);
      expect(lib.sortedPlaylists.first, d);
    },
  );

  test('editar, fijar y fecha de agregado se guardan en la base', () async {
    final db = LibraryDb.memory();
    final lib = await _lib(db);
    final l = lib.createPlaylist('Gym', tracks: [_t('1', 'X')]);
    lib.updatePlaylist(l, name: 'Gym 2026', description: 'Para correr');
    lib.togglePin(l);
    final again = await _lib(db);
    final r = again.playlists.single;
    expect(
      (r.name, r.description, r.pinned),
      ('Gym 2026', 'Para correr', true),
    );
    expect(r.added['1'], isNotNull);
  });

  test('estilos: manual, heredado por artista y adivinado', () async {
    final db = LibraryDb.memory();
    final lib = await _lib(db);
    final a1 = _t('1', 'Damas Gratis');
    final a2 = _t('2', 'Damas Gratis');
    lib.createPlaylist(
      'x',
      tracks: [
        a1,
        a2,
        _t('3', 'Grupo', title: 'Cumbia del sol'),
      ],
    );
    lib.setStyle([a1], 'Cumbia villera');
    expect(lib.styleOf(a1), 'Cumbia villera');
    expect(lib.styleIsManual(a2), isFalse);
    expect(lib.styleOf(a2), 'Cumbia villera'); // mismo artista
    expect(lib.styleOf(_t('3', 'Grupo', title: 'Cumbia del sol')), 'Cumbia');
    expect(lib.knownStyles, contains('Cumbia villera'));
    final again = await _lib(db);
    expect(again.styleOf(a1), 'Cumbia villera');
    again.setStyle([a1], null);
    expect(again.styleIsManual(a1), isFalse);
  });

  test('favoritos: quitar varias y deshacer', () async {
    final lib = await _lib();
    for (final id in ['1', '2', '3']) {
      lib.toggleFavorite(_t(id, 'X'));
    }
    final r = lib.removeFavorites({'1', '3'});
    expect(lib.favorites.map((t) => t.id), ['2']);
    lib.restoreFavorites(r);
    expect(lib.favorites.map((t) => t.id), ['3', '2', '1']);
  });

  test('migración de base v2 → v3 conserva las listas', () {
    final raw = sqlite3.openInMemory();
    final v2 = LibraryDb(raw, upTo: 2);
    v2.saveProfiles([Profile('p', 'Yo', 0)]);
    raw.execute(
      "INSERT INTO tracks VALUES('1', '{\"id\":\"1\",\"title\":\"T\",\"artist\":\"A\"}')",
    );
    raw.execute(
      "INSERT INTO playlists(id, profile_id, name, src, pos) VALUES('l', 'p', 'Vieja', NULL, 0)",
    );
    raw.execute(
      "INSERT INTO playlist_items(playlist_id, pos, track_id) VALUES('l', 0, '1')",
    );
    final v3 = LibraryDb(raw);
    expect(v3.userVersion, LibraryDb.schemaVersion);
    final l = v3.playlists('p').single;
    expect(
      (l.name, l.pinned, l.description, l.tracks.single.title),
      ('Vieja', false, null, 'T'),
    );
  });
}
