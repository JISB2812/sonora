// Resumen de la sesión de escucha (plan 2 · 01.56).
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/session_summary.dart';

Track s(int sec) =>
    Track(id: 'x$sec', title: 'T', artist: 'A', durationSec: sec);

void main() {
  final t0 = DateTime(2026, 12, 31, 20);

  test('junta las seguidas y corta en una pausa larga', () {
    final plays = [
      (t0.add(const Duration(minutes: 40)), s(240)), // la última
      (t0.add(const Duration(minutes: 36)), s(240)),
      (t0.add(const Duration(minutes: 5)), s(180)), // 28 min de pausa: sigue
      (t0, s(300)),
      (t0.subtract(const Duration(hours: 3)), s(200)), // otra sesión
    ];
    final x = ListenSession.last(plays)!;
    expect(x.songs, 4);
    expect(x.start, t0);
    expect(x.length, const Duration(minutes: 44));
    expect(x.describe(t0), 'Hoy · 44 min · 4 canciones');
  });

  test('ayer, una sola, más de una hora', () {
    final one = ListenSession.last([(t0, s(200))])!;
    expect(
      one.describe(t0.add(const Duration(days: 1))),
      'Ayer · 3 min · 1 canción',
    );
    final long = ListenSession(t0, t0.add(const Duration(minutes: 95)), 25);
    expect(
      long.describe(t0.add(const Duration(days: 3))),
      'Hace 3 días · 1 h 35 min · 25 canciones',
    );
    expect(ListenSession.last(const []), isNull);
  });
}
