import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/profile_settings.dart';
import 'package:sonora/core/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cada perfil conserva su estilo y diseño del reproductor', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    final s = Settings();
    await s.load();
    final a = lib.addProfile('Ana');
    lib.selectProfile(a);
    bindProfileSettings(lib, s);
    s.setPlayerLayout('disco');
    s.setPlayerSkin('aurora');
    await Future<void>.delayed(const Duration(milliseconds: 1200));

    final b = lib.addProfile('Beto');
    lib.selectProfile(b);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    // Perfil nuevo: hereda los actuales; Beto elige otros.
    s.setPlayerLayout('clasico');
    s.setPlayerSkin('neon');
    await Future<void>.delayed(const Duration(milliseconds: 1200));

    lib.selectProfile(a);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(s.playerLayout, 'disco');
    expect(s.playerSkin, 'aurora');

    lib.selectProfile(b);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(s.playerLayout, 'clasico');
  });

  test('caché de páginas con vencimiento', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    lib.db.cachePut('home', '{"a":1}', const Duration(hours: 1));
    expect(lib.db.cacheGet('home'), ('{"a":1}', false));
    lib.db.cachePut('old', '{}', Duration.zero);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(lib.db.cacheGet('old')!.$2, isTrue);
    expect(lib.db.cacheGet('nada'), isNull);
  });
}
