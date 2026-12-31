// Plan 2 · 11.33: las notas de versión se arman con tools/release_notes.py.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final bool _hasPython = () {
  try {
    return Process.runSync('python3', ['--version']).exitCode == 0;
  } catch (_) {
    return false;
  }
}();

void main() {
  test('notas de versión enteras y sin renglones internos', () async {
    final py = await Process.start('python3', [
      'tools/release_notes.py',
      '0.0.0',
    ]);
    py.stdin.write('''
v0.0.0: algo (#1)

* Listas: portada en mosaico
- detalle que no va
  porque hay títulos

Co-Authored-By: Alguien <a@b.c>

* v0.0.0 en el plan de versiones
* Plan: marcar puntos
* Letras: corregir la sincronía
''');
    await py.stdin.close();
    final out = await py.stdout
        .transform(const SystemEncoding().decoder)
        .join();
    expect(await py.exitCode, 0);
    expect(out.trim().split('\n'), [
      '- Listas: portada en mosaico',
      '- Letras: corregir la sincronía',
    ]);
  }, skip: !_hasPython);

  test('sin títulos, junta las líneas partidas', () async {
    final py = await Process.start('python3', [
      'tools/release_notes.py',
      '0.0.0',
    ]);
    py.stdin.write('- Un arranque que falla cierra todo\n  antes del error.\n');
    await py.stdin.close();
    final out = await py.stdout
        .transform(const SystemEncoding().decoder)
        .join();
    expect(out.trim(), '- Un arranque que falla cierra todo antes del error.');
  }, skip: !_hasPython);
}
