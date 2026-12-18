import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/db.dart';
import 'package:sonora/core/device_form.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/sync_merge.dart';

const _a = Track(id: 'a', title: 'A', artist: 'Uno');
const _b = Track(id: 'b', title: 'B', artist: 'Dos');
const _c = Track(id: 'c', title: 'C', artist: 'Tres');

LibraryDb _dev(String pid) =>
    LibraryDb.memory()..saveProfiles([Profile(pid, 'Yo', 1)]);

/// Sincroniza como lo hacen dos equipos: A envía, B junta y responde.
void _sync(LibraryDb a, LibraryDb b) {
  b.syncMerge(a.syncSnapshot());
  a.syncMerge(b.syncSnapshot());
}

List<String> _ids(List<Track> l) => [for (final t in l) t.id];

void main() {
  test('la primera vez se suman las bibliotecas de los dos equipos', () {
    final tv = _dev('tv1'), cel = _dev('cel1');
    tv.setFavorites('tv1', [_a]);
    cel.setFavorites('cel1', [_b]);
    tv.setJson('tv1', 'follow', ['Uno']);
    cel.setJson('cel1', 'follow', ['Dos']);
    tv.addPlay('tv1', _a, at: DateTime(2026, 12, 1));
    cel.addPlay('cel1', _b, at: DateTime(2026, 12, 2));
    _sync(cel, tv);
    expect(_ids(tv.favorites('tv1'))..sort(), ['a', 'b']);
    expect(_ids(cel.favorites('cel1'))..sort(), ['a', 'b']);
    expect(cel.getJson('cel1', 'follow'), containsAll(['Uno', 'Dos']));
    expect(tv.playCount('tv1'), 2);
    expect(cel.playCount('cel1'), 2);
    // Sincronizar de nuevo no duplica nada.
    _sync(cel, tv);
    expect(tv.playCount('tv1'), 2);
    expect(tv.favorites('tv1').length, 2);
  });

  test('quitar un favorito en un equipo lo quita en el otro', () {
    final tv = _dev('tv1'), cel = _dev('cel1');
    tv.setFavorites('tv1', [_a, _b]);
    _sync(tv, cel);
    expect(cel.favorites('cel1').length, 2);
    cel.setFavorites('cel1', [_b]);
    tv.setFavorites('tv1', [_c, _a, _b]); // y en la TV agregan otra
    _sync(cel, tv);
    expect(_ids(tv.favorites('tv1')), ['c', 'b']);
    expect(_ids(cel.favorites('cel1')), ['c', 'b']);
  });

  test('listas: gana el cambio más nuevo y se propaga el borrado', () {
    final tv = _dev('tv1'), cel = _dev('cel1');
    tv.setPlaylists('tv1', [
      Playlist('l1', 'Gym', [_a]),
      Playlist('l2', 'Fiesta', [_b]),
    ]);
    _sync(tv, cel);
    expect(cel.playlists('cel1').map((l) => l.name), ['Gym', 'Fiesta']);
    cel.setPlaylists('cel1', [
      Playlist('l1', 'Gym', [_a, _c]),
    ]);
    _sync(tv, cel);
    final l = tv.playlists('tv1');
    expect(l.map((x) => x.name), ['Gym']);
    expect(_ids(l.first.tracks), ['a', 'c']);
  });

  test('perfiles con el mismo nombre se juntan; los nuevos se crean', () {
    final tv = _dev('tv1'), cel = _dev('cel1');
    cel.saveProfiles([Profile('cel1', 'Yo', 1), Profile('ana', 'Ana', 2)]);
    cel.setFavorites('ana', [_c]);
    _sync(cel, tv);
    expect(tv.profiles().map((p) => p.name), containsAll(['Yo', 'Ana']));
    expect(_ids(tv.favorites('ana')), ['c']);
  });

  test('historial reciente: junta lo de los dos por última escucha', () {
    final tv = _dev('tv1'), cel = _dev('cel1');
    tv.addPlay('tv1', _a, at: DateTime(2026, 12, 1));
    tv.setHistory('tv1', [_a]);
    cel.addPlay('cel1', _b, at: DateTime(2026, 12, 5));
    cel.setHistory('cel1', [_b]);
    _sync(tv, cel);
    expect(_ids(tv.history('tv1')), ['b', 'a']);
    expect(_ids(cel.history('cel1')), ['b', 'a']);
  });

  group('autoactualización por tipo de equipo', () {
    final assets = [
      for (final n in [
        'sonora-arm64-v8a.apk',
        'sonora-armeabi-v7a.apk',
        'sonora-phone-arm64-v8a.apk',
        'sonora-phone-armeabi-v7a.apk',
        'sonora-tablet-arm64-v8a.apk',
        'sonora-tablet-armeabi-v7a.apk',
        'sonora-tv-arm64-v8a.apk',
        'sonora-tv-armeabi-v7a.apk',
        'sonora-windows-setup.exe',
      ])
        {'name': n},
    ];
    String? pick(
      DeviceForm f,
      List<String> abis, [
      List<Map<String, dynamic>>? a,
    ]) => pickApk(a ?? assets, f, abis)?['name'] as String?;

    test('TV de 32 bits baja la de TV de 32 bits', () {
      expect(
        pick(DeviceForm.tv, ['armeabi-v7a', 'armeabi']),
        'sonora-tv-armeabi-v7a.apk',
      );
    });
    test('celular y tablet bajan la suya de 64 bits', () {
      expect(
        pick(DeviceForm.phone, ['arm64-v8a', 'armeabi-v7a']),
        'sonora-phone-arm64-v8a.apk',
      );
      expect(
        pick(DeviceForm.tablet, ['arm64-v8a', 'armeabi-v7a']),
        'sonora-tablet-arm64-v8a.apk',
      );
    });
    test('Release vieja sin versiones por equipo: usa la general', () {
      final old = [
        {'name': 'sonora-arm64-v8a.apk'},
        {'name': 'sonora-armeabi-v7a.apk'},
      ];
      expect(
        pick(DeviceForm.tv, ['armeabi-v7a'], old),
        'sonora-armeabi-v7a.apk',
      );
      expect(pick(DeviceForm.phone, ['x86_64'], old), 'sonora-armeabi-v7a.apk');
    });
  });
}
