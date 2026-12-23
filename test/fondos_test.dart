// Fondos de los estilos: cada escena y variante se dibuja en sus tres
// tamaños (reproductor, app y miniatura) y sigue en marcha sin errores.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/ui/player_skins.dart';

void main() {
  for (final skin in PlayerSkin.all) {
    testWidgets('fondo de ${skin.id}', (t) async {
      for (
        var v = 0;
        v < (skin.variants.isEmpty ? 1 : skin.variants.length);
        v++
      ) {
        final o = SkinOpts(skin, {'variant': v, 'motion': 1});
        for (final (size, calm) in const [
          (Size(411, 890), false),
          (Size(411, 890), true),
          (Size(960, 540), false),
          (Size(960, 540), true),
          (Size(110, 117), false),
          (Size(1, 1), false),
        ]) {
          await t.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: SizedBox.fromSize(
                  size: size,
                  child: SkinBackground(o, calm: calm, key: UniqueKey()),
                ),
              ),
            ),
          );
          await t.pump(const Duration(seconds: 7));
          expect(t.takeException(), isNull, reason: '$v $size $calm');
        }
        // Al cumplirse la hora del reloj nada se rompe.
        await t.pump(const Duration(minutes: 61));
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('sin decirlo, detrás del Scaffold va la versión tranquila', (
    t,
  ) async {
    final o = SkinOpts(PlayerSkin.byId('zen'), null);
    // Zen no mueve nada en la app; en el reproductor, el bambú.
    await t.pumpWidget(MaterialApp(home: SkinBackground(o)));
    expect(find.byType(SkinClock), findsNothing);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SkinBackground(o))));
    expect(find.byType(SkinClock), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
