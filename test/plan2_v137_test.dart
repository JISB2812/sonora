import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/perf_probe.dart';

void main() {
  test('equipo lento según cuadros (03.60)', () {
    expect(PerfProbe.judge(List.filled(10, 90000)), isFalse); // pocos datos
    expect(PerfProbe.judge(List.filled(60, 8000)), isFalse); // fluido
    expect(PerfProbe.judge(List.filled(60, 25000)), isTrue); // mediana alta
    // Mayoría fluida pero 15 % de tirones fuertes.
    final mixed = [...List.filled(51, 8000), ...List.filled(9, 60000)];
    expect(PerfProbe.judge(mixed), isTrue);
  });
}
