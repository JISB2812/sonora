import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/image_cache.dart';

void main() {
  test('la portada sale cuadrada y sin franjas', () {
    expect(YtCover.crop(1280, 720), const Rect.fromLTWH(280, 0, 720, 720));
    expect(YtCover.crop(320, 180), const Rect.fromLTWH(70, 0, 180, 180));
    // hqdefault: 480×360 con franjas negras de 45 px arriba y abajo.
    expect(YtCover.crop(480, 360), const Rect.fromLTWH(105, 45, 270, 270));
  });

  test('solo toca las miniaturas de video', () {
    expect(YtCover.applies('https://i.ytimg.com/vi/a/hq720.jpg'), isTrue);
    expect(YtCover.applies('https://lh3.googleusercontent.com/x=w60'), isFalse);
  });
}
