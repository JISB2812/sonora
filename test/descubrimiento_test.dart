// Descubrimiento semanal (plan 2 · 01.42).
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/weekly_discovery.dart';

import 'player_controller_test.dart' show FakeSource;

Track t(String id, String artist, {String? title, String kind = 'song'}) =>
    Track(
      id: id,
      title: title ?? 'Canción $id',
      artist: artist,
      durationSec: 200,
      kind: kind,
    );

class RadioSource extends FakeSource {
  final Map<String, List<Track>> radios = {};
  int calls = 0;
  @override
  Future<List<Track>> related(Track seed) async {
    calls++;
    return radios[seed.id] ?? const [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('la semana empieza el lunes, como en el calendario', () {
    expect(WeeklyDiscovery.weekKey(DateTime(2026, 12, 31)), '2026-W53');
    expect(WeeklyDiscovery.weekKey(DateTime(2027, 1, 3)), '2026-W53');
    expect(WeeklyDiscovery.weekKey(DateTime(2027, 1, 4)), '2027-W01');
    expect(WeeklyDiscovery.weekKey(DateTime(2021, 1, 1)), '2020-W53');
    expect(WeeklyDiscovery.weekKey(DateTime(2026, 6, 15)), '2026-W25');
  });

  test('se turna entre radios, sin repetir ni lo ya escuchado', () {
    final list = WeeklyDiscovery.pick(
      [
        [t('1', 'A'), t('2', 'A'), t('3', 'A'), t('4', 'B')],
        [t('1', 'A'), t('5', 'C'), t('6', 'D', kind: 'radio'), t('7', 'E')],
        [t('8', 'F', title: 'Canción 5'), t('9', 'F'), t('10', 'G')],
      ],
      known: {'4'},
      seedArtists: {'g'},
    );
    // 1 (A) · 5 (C) · 8 (F) · 2 (A) · 7 (E) · 9 (F): A llega a 2 y no más.
    expect([for (final x in list) x.id], ['1', '5', '8', '2', '7', '9']);
  });

  test('arma la de la semana, la guarda y la cambia el lunes', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load(db: LibraryDb.memory());
    final seed = t('s1', 'Los Bunkers');
    lib
      ..addToHistory(seed)
      ..addToHistory(seed);
    final src = RadioSource()
      ..radios['s1'] = [
        seed,
        for (var i = 0; i < 12; i++) t('n$i', 'Artista $i'),
      ];
    final thu = DateTime(2026, 12, 31, 12);
    final first = await WeeklyDiscovery.of(lib, src, now: thu);
    expect(first, hasLength(12));
    expect(first.any((x) => x.id == 's1'), isFalse, reason: 'ya la escuchó');
    // Misma semana: la guardada, sin pedir nada.
    final again = await WeeklyDiscovery.of(lib, src, now: DateTime(2027, 1, 3));
    expect(again.map((x) => x.id), first.map((x) => x.id));
    expect(src.calls, 1);
    // El lunes se arma otra.
    await WeeklyDiscovery.of(lib, src, now: DateTime(2027, 1, 4));
    expect(lib.db.get(lib.current!.id, 'discover'), contains('"2027-W01"'));
  });

  test('sin red no guarda una vacía', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load(db: LibraryDb.memory());
    lib.addToHistory(t('s1', 'X'));
    final src = RadioSource();
    expect(await WeeklyDiscovery.of(lib, src), isEmpty);
    src.radios['s1'] = [for (var i = 0; i < 12; i++) t('n$i', 'Y$i')];
    expect(await WeeklyDiscovery.of(lib, src), hasLength(12));
  });

  test('sin escuchas todavía: vacía', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load(db: LibraryDb.memory());
    expect(await WeeklyDiscovery.of(lib, RadioSource()), isEmpty);
  });

  test('se arma sola en segundo plano y una vez por semana (05.44)', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load(db: LibraryDb.memory());
    final src = RadioSource();
    expect(
      await WeeklyDiscovery.prepare(lib, src),
      isFalse,
      reason: 'sin escuchas no hay de dónde armarla',
    );
    lib.addToHistory(t('s1', 'X'));
    src.radios['s1'] = [for (var i = 0; i < 12; i++) t('n$i', 'Y$i')];
    expect(WeeklyDiscovery.ready(lib), isFalse);
    expect(await WeeklyDiscovery.prepare(lib, src), isTrue);
    expect(WeeklyDiscovery.ready(lib), isTrue);
    expect(await WeeklyDiscovery.prepare(lib, src), isFalse);
    expect(src.calls, 1);
  });
}
