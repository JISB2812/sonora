import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/ui/library_pages.dart' show dayLabel;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('etiquetas de día', () {
    final now = DateTime(2026, 12, 19, 20);
    expect(dayLabel(DateTime(2026, 12, 19, 8), now: now), 'Hoy');
    expect(dayLabel(DateTime(2026, 12, 18), now: now), 'Ayer');
    expect(dayLabel(DateTime(2026, 12, 15), now: now), 'Martes 15 de diciembre');
    expect(
      dayLabel(DateTime(2025, 3, 1), now: now),
      'Sábado 1 de marzo de 2025',
    );
  });

  test('historial agrupado por día', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load();
    final pid = lib.current!.id;
    const a = Track(id: 'a', title: 'A', artist: 'X');
    const b = Track(id: 'b', title: 'B', artist: 'Y');
    lib.db.addPlay(pid, a, at: DateTime(2026, 12, 18, 10));
    lib.db.addPlay(pid, b, at: DateTime(2026, 12, 19, 9));
    lib.db.addPlay(pid, a, at: DateTime(2026, 12, 19, 11));
    final d = lib.historyByDay();
    expect(d.length, 2);
    expect(d.first.$1, DateTime(2026, 12, 19));
    expect(d.first.$2.map((e) => e.$2.id), ['a', 'b']);
  });
}
