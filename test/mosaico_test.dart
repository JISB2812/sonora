import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/ui/widgets.dart';

Track t(String id, {String? art}) =>
    Track(id: id, title: 'T$id', artist: 'A', art: art);

void main() {
  test('mosaico con cuatro portadas distintas (02.45)', () {
    final picks = mosaicPicks([
      t('1', art: 'a'),
      t('2', art: 'a'),
      t('3', art: 'b'),
      t('4', art: 'c'),
      t('5', art: 'd'),
      t('6', art: 'e'),
    ]);
    expect(picks.map((e) => e.id), ['1', '3', '4', '5']);
  });

  test('con menos de cuatro portadas distintas no hay mosaico', () {
    expect(mosaicPicks([t('1', art: 'a'), t('2', art: 'a'), t('3')]), isEmpty);
    expect(mosaicPicks(const []), isEmpty);
  });
}
