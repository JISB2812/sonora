import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/metrics.dart';

void main() {
  test('uso de pantallas por mes y exportable (06.33 / 12.31)', () {
    QualityMetrics.screens.clear();
    final d = DateTime(2026, 12, 20);
    QualityMetrics.recordScreen('Buscar', d);
    QualityMetrics.recordScreen('Buscar', d);
    QualityMetrics.recordScreen('Inicio', d);
    QualityMetrics.recordScreen('Radio', DateTime(2026, 6, 1)); // viejo
    final top = QualityMetrics.topScreens(now: d);
    expect(top, [('Buscar', 2), ('Inicio', 1)]);
    final j = jsonDecode(QualityMetrics.exportJson()) as Map;
    expect((j['pantallasPorMes'] as Map)['2026-12'], {
      'Buscar': 2,
      'Inicio': 1,
    });
  });
}
