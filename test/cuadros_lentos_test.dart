import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/jank.dart';

void main() {
  test('cuenta cuadros lentos y tirones (03.59)', () {
    final m = JankMeter.instance..reset();
    m.record([
      const Duration(milliseconds: 8),
      const Duration(milliseconds: 10),
      const Duration(milliseconds: 20),
      const Duration(milliseconds: 80),
    ]);
    expect(m.frames, 4);
    expect(m.slowFrames, 2);
    expect(m.verySlowFrames, 1);
    expect(m.worst, const Duration(milliseconds: 80));
    expect(m.slowShare, 0.5);
    expect(m.summary(), contains('lentos 50.0 %'));
    m.reset();
    expect(m.frames, 0);
  });
}
