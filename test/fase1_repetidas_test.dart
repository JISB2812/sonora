import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/playlist_tools.dart';

Track _t(String id, String title, String artist, [int d = 200]) =>
    Track(id: id, title: title, artist: artist, durationSec: d);

/// Plan 2 · 05.50: la misma canción con ids distintos.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('qué es la misma grabación y qué no', () {
    final a = _t('1', 'Corazón', 'Ana López');
    bool same(Track b) => sameRecording(a, b);
    expect(same(_t('2', 'corazon (Official Video)', 'Ana Lopez')), isTrue);
    expect(same(_t('3', 'Corazón', 'Ana López, Beto', 203)), isTrue);
    expect(same(_t('4', 'Corazón', 'Ana López', 204)), isFalse);
    expect(same(_t('5', 'Corazón', 'Ana López', 0)), isTrue);
    expect(same(_t('6', 'Corazón (En vivo)', 'Ana López')), isFalse);
    expect(same(_t('7', 'Corazón (Remix)', 'Ana López')), isFalse);
    expect(same(_t('8', 'Corazón', 'Otro')), isFalse);
    // En otro alfabeto o todo entre paréntesis no se confunden.
    expect(sameRecording(_t('a', '夜明け', '花'), _t('b', '朝', '花')), isFalse);
    expect(sameRecording(_t('a', '夜明け', '花'), _t('b', '夜明け', '花')), isTrue);
    expect(
      sameRecording(_t('a', '(Intro)', 'X'), _t('b', '(Final)', 'X')),
      isFalse,
    );
    // Una radio no es una canción.
    const r = Track(
      id: 'r',
      title: 'Corazón',
      artist: 'Ana López',
      kind: 'radio',
    );
    expect(sameRecording(a, r), isFalse);
  });

  group('en la biblioteca', () {
    late Library lib;
    final a = _t('1', 'Luz', 'Ana'), b = _t('2', 'Luz', 'Ana', 202);
    final c = _t('3', 'Mar', 'Beto');
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      lib = Library();
      await lib.load(db: LibraryDb.memory());
    });

    test('favorita con un id, el corazón queda marcado con el otro', () {
      lib.toggleFavorite(a);
      expect(lib.isFavorite(b), isTrue);
      expect(lib.isFavorite(c), isFalse);
      lib.toggleFavorite(b);
      expect(lib.favorites, isEmpty);
    });

    test('el historial no la muestra dos veces y las escuchas suman', () {
      lib
        ..addToHistory(a)
        ..addToHistory(c)
        ..addToHistory(b);
      expect([for (final t in lib.history) t.id], ['2', '3']);
      expect(lib.topTracks().first.$2, 2);
      expect(lib.topTracks().length, 2);
      expect(lib.totalPlays, 3);
    });

    test('las que ya estaban repetidas se unen y se puede deshacer', () {
      lib.db.setFavorites(lib.current!.id, [a, c, b]);
      lib.reloadAfterSync();
      expect(lib.repeatedFavorites, [b]);
      final gone = lib.removeFavorites({'2'});
      expect(lib.repeatedFavorites, isEmpty);
      lib.restoreFavorites(gone);
      expect(lib.favorites.length, 3);
    });
  });
}
