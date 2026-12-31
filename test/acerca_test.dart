import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/ui/about_page.dart';

void main() {
  testWidgets('Acerca de muestra la marca y entra con letra al 200 % (02.60)', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(2)),
        child: MaterialApp(home: AboutPage()),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Sonora'), findsOneWidget);
    expect(find.bySemanticsLabel('Logo de Sonora'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Licencias de código abierto'), 200);
    expect(find.text('Licencias de código abierto'), findsOneWidget);
  });

  test('nombre de la plataforma', () {
    expect(platformName(), isNotEmpty);
  });
}
