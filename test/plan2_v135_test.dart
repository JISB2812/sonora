import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/ui/artist_page.dart';
import 'package:sonora/ui/search_page.dart';

double _lum(Color c) => c.computeLuminance();

void main() {
  test('géneros: texto blanco legible sobre cada color (02.29)', () {
    for (final (g, _, color) in searchGenres) {
      // Contraste blanco/fondo ≥ 3:1 (texto en negrita, WCAG AA grande).
      final ratio = 1.05 / (_lum(color) + 0.05);
      expect(ratio, greaterThanOrEqualTo(3), reason: g);
    }
  });

  testWidgets('anillo solo en artistas que seguís (02.34)', (t) async {
    Widget app(bool on) => MaterialApp(
      home: ArtistRing(on: on, child: const SizedBox(width: 40, height: 40)),
    );
    BoxDecoration deco(WidgetTester t) =>
        t.widget<Container>(find.byType(Container).first).decoration!
            as BoxDecoration;
    await t.pumpWidget(app(true));
    expect(deco(t).gradient, isNotNull);
    await t.pumpWidget(app(false));
    expect(deco(t).gradient, isNull);
  });
}
