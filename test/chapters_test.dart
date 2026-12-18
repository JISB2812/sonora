import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/chapters.dart';

void main() {
  test('capítulos de la descripción', () {
    const d = '''Concierto en vivo
00:00 Prueba sonido
09:00 - Bienvenida
1:02:30 | Final
Gracias a todos 12:00 no es capítulo? sí, va en orden
''';
    final l = parseChapters(d, duration: const Duration(hours: 2));
    expect(l.map((c) => c.title).toList(), [
      'Prueba sonido',
      'Bienvenida',
      'Final',
    ]);
    expect(l[2].start, const Duration(hours: 1, minutes: 2, seconds: 30));
    expect(chapterAt(l, const Duration(minutes: 10)), 1);
  });

  test('sin capítulos', () {
    expect(parseChapters('Video 3:45 de duración'), isEmpty);
    expect(parseChapters('02:00 a\n05:00 b'), isEmpty); // no empieza al inicio
  });
}
