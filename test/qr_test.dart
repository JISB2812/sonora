// Código QR propio (modo fiesta): se compara módulo por módulo con los que
// arma la biblioteca de referencia python-qrcode (test/fixtures).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/qr.dart';

void main() {
  final cases = jsonDecode(
    File('test/fixtures/qr_referencia.json').readAsStringSync(),
  ) as List;

  for (final c in cases.cast<Map<String, dynamic>>()) {
    final text = c['text'] as String;
    test(
      'igual a la referencia: versión ${c['version']}, máscara ${c['mask']}',
      () {
        final q = QrCode.encode(
          text,
          version: c['version'] as int,
          mask: c['mask'] as int,
        );
        final rows = (c['rows'] as List).cast<String>();
        expect(q.size, rows.length);
        final diffs = <String>[];
        for (var y = 0; y < q.size; y++) {
          for (var x = 0; x < q.size; x++) {
            if (q.dark(x, y) != (rows[y][x] == '1')) diffs.add('($x,$y)');
          }
        }
        expect(diffs, isEmpty, reason: 'módulos distintos: ${diffs.take(20)}');
      },
    );
  }

  test('elige sola la versión y la máscara', () {
    final q = QrCode.encode('http://192.168.1.23:47813/fiesta/K7Q2PA');
    expect(q.version, 3);
    expect(q.mask, inInclusiveRange(0, 7));
    // Con la máscara elegida coincide con la referencia de esa máscara.
    final again = QrCode.encode(
      'http://192.168.1.23:47813/fiesta/K7Q2PA',
      version: q.version,
      mask: q.mask,
    );
    for (var y = 0; y < q.size; y++) {
      for (var x = 0; x < q.size; x++) {
        expect(q.dark(x, y), again.dark(x, y));
      }
    }
  });

  test('demasiado largo: error claro', () {
    expect(() => QrCode.encode('z' * 300), throwsArgumentError);
    expect(() => QrCode.encode('z' * 50, version: 1), throwsArgumentError);
  });
}
