// Superficies de cada estilo: se leen, y con una sola familia de esquinas.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/ui/kit/surface.dart';
import 'package:sonora/ui/kit/tokens.dart';
import 'package:sonora/ui/player_skins.dart';
import 'package:sonora/ui/theme.dart';

void main() {
  for (final skin in PlayerSkin.all) {
    test('${skin.id}: texto legible en todas las variantes y acentos', () {
      for (var v = 0; v < skin.variants.length || v == 0; v++) {
        for (final c in skin.colors) {
          final o = SkinOpts(skin, {'variant': v, 'color': c.toARGB32()});
          final th = buildTheme(Brightness.dark, skin: o, seed: o.color);
          final s = th.extension<SonoraSurface>()!;
          final why = '${skin.id}:$v ${c.toARGB32().toRadixString(16)}';
          for (final bg in [s.bg, s.low, s.cardColor, s.high, s.tonal]) {
            expect(contrastRatio(s.text, bg), greaterThan(6), reason: why);
          }
          for (final bg in [s.bg, s.low, s.cardColor, s.high]) {
            expect(contrastRatio(s.muted, bg), greaterThan(4.5), reason: why);
          }
          for (final bg in [s.bg, s.cardColor]) {
            expect(contrastRatio(s.accent, bg), greaterThan(4.49), reason: why);
            // Íconos de géneros y momentos (02.29): 3:1 alcanza para íconos.
            for (final tone in s.tones) {
              expect(contrastRatio(tone, bg), greaterThan(3), reason: why);
            }
          }
          expect(
            contrastRatio(s.onAccent, s.accent),
            greaterThan(4.49),
            reason: why,
          );
          expect(s.light, o.light, reason: why);
        }
      }
    });
  }

  testWidgets('el saludo largo entra en 411 px sin cortarse', (t) async {
    await t.runAsync(() async {
      for (final (name, file) in const [
        ('Limelight', 'Limelight-Regular'),
        ('Cinzel', 'Cinzel'),
        ('PressStart2P', 'PressStart2P-Regular'),
        ('Shrikhand', 'Shrikhand-Regular'),
      ]) {
        final l = FontLoader(name)
          ..addFont(rootBundle.load('assets/fonts/$file.ttf'));
        await l.load();
      }
    });
    for (final id in ['gatsby', 'sinfonia', 'pixel', 'vinilo']) {
      final o = SkinOpts(PlayerSkin.byId(id), null);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark, skin: o, seed: o.color),
          home: Builder(
            builder: (context) => Center(
              child: SizedBox(
                width: 235,
                child: FitTitle(
                  'Buenas noches, Jeremías',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final p = t.renderObject<RenderParagraph>(find.byType(RichText));
      expect(p.didExceedMaxLines, isFalse, reason: id);
    }
  });
}
