import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/db.dart';

void main() {
  test('el caché de páginas no crece sin límite (06.39)', () {
    final db = LibraryDb.memory();
    for (var i = 0; i < 30; i++) {
      db.cachePut('k$i', '{}', const Duration(days: 1));
    }
    db.cachePrune(maxRows: 10);
    expect(db.cacheCount(), 10);
  });

  test('lo vencido hace más de una semana se borra igual', () {
    final db = LibraryDb.memory();
    db.cachePut('viejo', '{}', const Duration(days: -8));
    db.cachePut('nuevo', '{}', const Duration(days: 1));
    db.cachePrune();
    expect(db.cacheGet('viejo'), isNull);
    expect(db.cacheGet('nuevo'), isNotNull);
  });

  test('exporta una copia legible de la base (06.57)', () async {
    final db = LibraryDb.memory();
    db.cachePut('x', '{}', const Duration(days: 1));
    final bytes = await db.exportCopy();
    expect(bytes, isNotNull);
    expect(String.fromCharCodes(bytes!.take(15)), 'SQLite format 3');
  });
}
