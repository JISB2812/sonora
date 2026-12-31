import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/ui/kit/help.dart';

void main() {
  test('cada ayuda tiene a lo más tres renglones (01.51)', () {
    for (final h in [Helps.sound, Helps.party]) {
      expect(h.lines.length, inInclusiveRange(1, 3));
    }
  });

  testWidgets('el botón ? abre la ayuda y se cierra', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: Helps.party)),
      ),
    );
    expect(find.byTooltip('Ayuda: Modo fiesta'), findsOneWidget);
    await t.tap(find.byIcon(Icons.help_outline));
    await t.pumpAndSettle();
    expect(find.textContaining('misma Wi-Fi'), findsOneWidget);
    await t.tap(find.text('Entendido'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
}
