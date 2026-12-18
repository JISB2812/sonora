import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/ui/home_page.dart' show skyColor;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('búsqueda local sin importar tildes ni mayúsculas', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    lib.toggleFavorite(
      const Track(id: 'a', title: 'Canción Bonita', artist: 'Árbol'),
    );
    lib.addToHistory(const Track(id: 'b', title: 'Otra', artist: 'Arbol'));
    lib.addToHistory(const Track(id: 'c', title: 'Nada que ver', artist: 'X'));
    expect(Library.fold('ÁrBoL Ñandú'), 'arbol nandu');
    expect(lib.searchLocal('arbol').map((t) => t.id), ['a', 'b']);
    expect(lib.searchLocal('cancion arbol').map((t) => t.id), ['a']);
    expect(lib.searchLocal('  '), isEmpty);
  });

  test('cielo del Inicio: noche azul, día con acento, atardecer rosado', () {
    const day = Color(0xFF00FF00);
    expect(skyColor(DateTime(2026, 1, 1, 12), day), day);
    final night = skyColor(DateTime(2026, 1, 1, 2), day);
    expect(night.b, greaterThan(night.g));
    final sunset = skyColor(DateTime(2026, 1, 1, 19), day);
    expect(sunset.r, greaterThan(sunset.g));
  });

  test('escuchas por mes del año actual', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    lib.addToHistory(const Track(id: 'z', title: 'T', artist: 'A'));
    lib.addToHistory(const Track(id: 'y', title: 'U', artist: 'A'));
    final now = DateTime.now();
    expect(lib.playsByMonth(now.year)[now.month - 1], 2);
    expect(lib.playsByMonth(now.year - 1).every((v) => v == 0), isTrue);
  });
}
