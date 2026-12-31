import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/image_cache.dart';

void main() {
  test('las miniaturas se decodifican a su tamaño (04.56)', () {
    final p = CachedNetImage.of('https://ejemplo.cl/a.jpg', px: 96);
    expect(p, isA<ResizeImage>());
    expect((p as ResizeImage).width, 96);
  });

  test('una miniatura de video pide más ancho por el recorte', () {
    final p = CachedNetImage.of(
      'https://i.ytimg.com/vi/abc/hqdefault.jpg',
      px: 90,
    );
    expect((p as ResizeImage).width, 160);
  });

  test('sin tamaño queda la imagen completa', () {
    expect(
      CachedNetImage.of('https://ejemplo.cl/a.jpg'),
      isA<CachedNetImage>(),
    );
  });
}
