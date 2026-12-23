import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/ui/artist_page.dart';

void main() {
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
