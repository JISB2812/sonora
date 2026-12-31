import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/ui/player_skins.dart';

void main() {
  test('opciones de estilo raras de otro equipo no rompen nada (09.40)', () {
    final skin = PlayerSkin.all.first;
    final o = SkinOpts(skin, {
      'color': 'rojo',
      'motion': 99,
      'amount': 'mucho',
      'core': 7,
      'viz': 'sí',
      'variant': -4,
      'script': '<script>alert(1)</script>',
    });
    expect(o.color, skin.colors.first);
    expect(o.motion, inInclusiveRange(0, 3));
    expect(o.amount, 1);
    expect(o.ownCore, isNull);
    expect(o.viz, isTrue);
    expect(o.variant, 0);
  });

  test('valores buenos se respetan', () {
    final skin = PlayerSkin.all.first;
    final o = SkinOpts(skin, {'motion': 2, 'amount': 1.5, 'viz': false});
    expect(o.motion, 2);
    expect(o.amount, 1.5);
    expect(o.viz, isFalse);
  });
}
