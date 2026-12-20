import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/sync_merge.dart';

/// Pruebas por propiedades de la sincronización (plan 2 · 08.30): cambios
/// al azar en 3 equipos, sincronizaciones al azar entre pares y, al final,
/// una ronda completa. Propiedad: todos terminan con lo mismo, y las
/// reproducciones no se pierden ni se duplican.
final _tracks = [
  for (var i = 0; i < 12; i++) Track(id: 't$i', title: 'T$i', artist: 'A$i'),
];

void main() {
  for (var seed = 1; seed <= 40; seed++) {
    test('converge (semilla $seed)', () {
      final r = Random(seed);
      final devs = [
        for (var d = 0; d < 3; d++)
          LibraryDb.memory()..saveProfiles([Profile('p$d', 'Yo', 1)]),
      ];
      var plays = 0;
      for (var step = 0; step < 40; step++) {
        final d = r.nextInt(3);
        final db = devs[d];
        final pid = 'p$d';
        switch (r.nextInt(4)) {
          case 0: // agregar favorito
            final t = _tracks[r.nextInt(_tracks.length)];
            final f = db.favorites(pid);
            if (!f.any((x) => x.id == t.id)) db.setFavorites(pid, [t, ...f]);
          case 1: // quitar favorito
            final f = db.favorites(pid);
            if (f.isNotEmpty) {
              db.setFavorites(pid, [...f]..removeAt(r.nextInt(f.length)));
            }
          case 2: // reproducir
            db.addPlay(
              pid,
              _tracks[r.nextInt(_tracks.length)],
              at: DateTime(2026, 12, 1).add(Duration(minutes: plays)),
            );
            plays++;
          case 3: // sincronizar un par
            final o = (d + 1 + r.nextInt(2)) % 3;
            devs[o].syncMerge(db.syncSnapshot());
            db.syncMerge(devs[o].syncSnapshot());
        }
      }
      // Ronda completa (dos vueltas: lo que llega tarde también se propaga).
      for (var k = 0; k < 2; k++) {
        for (var a = 0; a < 3; a++) {
          for (var b = 0; b < 3; b++) {
            if (a != b) devs[b].syncMerge(devs[a].syncSnapshot());
          }
        }
      }
      Set<String> favs(int d) => {
        for (final t in devs[d].favorites('p$d')) t.id,
      };
      expect(favs(1), favs(0));
      expect(favs(2), favs(0));
      for (var d = 0; d < 3; d++) {
        expect(devs[d].playCount('p$d'), plays, reason: 'equipo $d');
      }
    });
  }
}
