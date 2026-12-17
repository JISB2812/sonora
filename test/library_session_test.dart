import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Track t(int i) => Track(id: 'v$i', title: 'T$i', artist: 'A');

  test('sesión: guarda y recupera cola, canción y posición', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    expect(lib.loadSession(), isNull);
    lib.saveSession([for (var i = 0; i < 5; i++) t(i)], 3, 42);
    final (q, i, pos) = lib.loadSession()!;
    expect(q.length, 5);
    expect(q[i].id, 'v3');
    expect(pos, 42);
  });

  test(
    'sesión: con colas largas guarda una ventana alrededor de la actual',
    () async {
      SharedPreferences.setMockInitialValues({});
      final lib = Library();
      await lib.load();
      lib.saveSession([for (var i = 0; i < 300; i++) t(i)], 150, 0);
      final (q, i, _) = lib.loadSession()!;
      expect(q[i].id, 'v150');
      expect(q.length, 100);
    },
  );

  test('búsquedas recientes: sin duplicados y máximo 12', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    for (var i = 0; i < 15; i++) {
      lib.addSearch('q$i');
    }
    lib.addSearch('Q14');
    expect(lib.recentSearches.length, 12);
    expect(lib.recentSearches.first, 'Q14');
    expect(lib.recentSearches.where((e) => e.toLowerCase() == 'q14').length, 1);
  });
}
