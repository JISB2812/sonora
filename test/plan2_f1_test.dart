import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/metrics.dart';
import 'package:sonora/ui/kit/tokens.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('percentiles de métricas', () {
    expect(QualityMetrics.percentile([], 50), isNull);
    final l = [100, 200, 300, 400, 5000];
    expect(QualityMetrics.percentile(l, 50), 300);
    expect(QualityMetrics.percentile(l, 95), 5000);
  });

  test('las métricas se guardan y se recuperan', () async {
    SharedPreferences.setMockInitialValues({});
    await QualityMetrics.load();
    QualityMetrics.recordStart(const Duration(milliseconds: 1200));
    QualityMetrics.recordFail();
    QualityMetrics.startMs.clear();
    QualityMetrics.failsByDay.clear();
    await QualityMetrics.load();
    expect(QualityMetrics.startMs, contains(1200));
    expect(QualityMetrics.summary(), contains('Fallos en 7 días: 1'));
  });

  test('contraste WCAG', () {
    expect(contrastRatio(Colors.white, Colors.black), closeTo(21, 0.01));
    expect(contrastRatio(Colors.white, Colors.white), closeTo(1, 0.01));
  });

  test('los tokens se interpolan al cambiar de estilo', () {
    const a = SonoraTokens(radiusCard: 0);
    const b = SonoraTokens(radiusCard: 20);
    expect(a.lerp(b, 0.5).radiusCard, 10);
    expect(
      SonoraTokens.forSkin('pixel', accent: Colors.red).radiusCard,
      lessThan(SonoraTokens.forSkin('anime', accent: Colors.red).radiusCard),
    );
  });

  test('escala tipográfica fija y escala de TV', () {
    final base = Typography.material2021().white;
    final t = SonoraType.apply(base);
    expect(t.titleLarge!.fontSize, SonoraType.section);
    final tv = SonoraType.apply(base, scale: 1.15);
    expect(tv.bodyLarge!.fontSize, closeTo(SonoraType.body * 1.15, 0.01));
  });
}
