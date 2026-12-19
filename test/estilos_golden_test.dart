// Plan 2 · 08.21 y 02.27: cada estilo (skin) se dibuja igual que su imagen
// de referencia y mantiene contraste legible.
//
// Regenerar imágenes tras un cambio visual buscado:
//   flutter test --update-goldens test/estilos_golden_test.dart
@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/ui/kit/components.dart';
import 'package:sonora/ui/kit/tokens.dart';
import 'package:sonora/ui/player_skins.dart';
import 'package:sonora/ui/theme.dart';

Widget _preview(SkinOpts o) {
  final theme = buildTheme(Brightness.dark, skin: o, seed: o.color);
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme,
    home: MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Scaffold(
        body: Stack(
          children: [
            if (o.skin.id != 'original')
              Positioned.fill(child: SkinBackground(o)),
            ListView(
              padding: const EdgeInsets.all(SonoraTokens.s4),
              children: [
                const SectionHeader('Tus mixes', subtitle: 'Para ahora'),
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.music_note),
                    title: Text('Corazón de vidrio'),
                    subtitle: Text('Mar & Sol'),
                    trailing: StatusBadge('Descargada'),
                  ),
                ),
                const SizedBox(height: SonoraTokens.s2),
                FilledButton(onPressed: () {}, child: const Text('Reproducir')),
                const SizedBox(height: SonoraTokens.s4),
                const Center(child: SonoraLoader()),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

void main() {
  for (final skin in PlayerSkin.all) {
    testWidgets('estilo ${skin.id} se ve como su referencia', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 480);
      addTearDown(t.view.reset);
      final o = SkinOpts(skin, const {'motion': 0, 'viz': false});
      await t.pumpWidget(_preview(o));
      await t.pump(const Duration(milliseconds: 100));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/estilo_${skin.id}.png'),
      );
    });
  }

  group('contraste AA de cada estilo (02.27)', () {
    for (final skin in PlayerSkin.all) {
      for (final c in skin.colors) {
        test('${skin.id} · ${c.toARGB32().toRadixString(16)}', () {
          final o = SkinOpts(skin, {'color': c.toARGB32()});
          final th = buildTheme(Brightness.dark, skin: o, seed: o.color);
          final cs = th.colorScheme;
          // Texto principal sobre la superficie y sobre el fondo.
          expect(
            contrastRatio(cs.onSurface, cs.surface),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            contrastRatio(cs.onSurface, th.scaffoldBackgroundColor),
            greaterThanOrEqualTo(4.5),
          );
          // Botón principal: texto sobre el color del botón.
          expect(
            contrastRatio(cs.onPrimary, cs.primary),
            greaterThanOrEqualTo(3),
          );
        });
      }
    }
  });
}
