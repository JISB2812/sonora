import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/para_ahora.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('momento según día y hora', () {
    // 19-12-2026 es sábado; 18-12 viernes; 14-12 lunes.
    expect(ParaAhora.moment(DateTime(2026, 12, 18, 20)).$1, 'Previa del finde');
    expect(ParaAhora.moment(DateTime(2026, 12, 19, 10)).$1, 'Mañana de finde');
    expect(
      ParaAhora.moment(DateTime(2026, 12, 14, 8)).$1,
      'Arranque de semana',
    );
    expect(ParaAhora.moment(DateTime(2026, 12, 15, 15)).$1, 'Tu tarde');
    expect(
      ParaAhora.moment(DateTime(2026, 12, 15, 3)).$1,
      'Madrugada tranquila',
    );
  });

  test('sin historial no hay recomendación; con historial sí', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    final now = DateTime.now();
    expect(ParaAhora.of(now, lib), isNull);
    const t = Track(id: 'v1', title: 'Marea alta', artist: 'Los Faros');
    lib.addToHistory(t);
    final r = ParaAhora.of(now, lib);
    expect(r, isNotNull);
    expect(r!.seed.id, 'v1');
    expect(r.label, contains(' H'));
    // La consulta por franja horaria encuentra lo recién escuchado.
    expect(lib.topTracksNow(now).map((e) => e.$1.id), contains('v1'));
  });
}
