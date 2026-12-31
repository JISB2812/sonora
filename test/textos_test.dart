// Plan 2 · 08.32: los textos de pantalla siguen docs/ESTILO_TEXTOS.md
// (voseo, «canción» y «lista», nada de «OK»). Se revisan los literales de
// lib/ui sin las partes que se arman con variables.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _literal = RegExp(r"'((?:[^'\\\n]|\\.)*)'");
final _inner = RegExp(r'\$\{[^{}]*\}');
final _interp = RegExp(r'\$\w+');

/// Saca las partes `${…}` de adentro hacia afuera.
String _flat(String line) {
  var s = line;
  while (_inner.hasMatch(s)) {
    s = s.replaceAll(_inner, '');
  }
  return s;
}

// Formas de «tú» que nunca son de otra persona.
final _tu = RegExp(
  r'\b(puedes|tienes|quieres|mueves|necesitas|sabes|haces|eliges)\b',
  caseSensitive: false,
);
final _terms = RegExp(r'\b(playlists?|tracks?|temas)\b', caseSensitive: false);
final _ok = RegExp(r'^(OK|Ok|Aceptar)$');

// Menciones al nombre que usan Spotify o YouTube en sus propias pantallas.
const _allowed = {
  'Opción 1: en Spotify, Deezer o YouTube Music abrí la playlist o álbum › '
      'Compartir › Copiar enlace, y pegalo acá. ',
};

Iterable<(String, int, String)> _texts() sync* {
  final files = Directory('lib/ui')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));
  for (final f in files) {
    final lines = f.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i].trim();
      if (l.startsWith('//') || l.startsWith('import ')) continue;
      for (final m in _literal.allMatches(_flat(lines[i]))) {
        yield (f.path, i + 1, m.group(1)!);
      }
    }
  }
}

void main() {
  test('voseo y términos únicos en los textos (08.32)', () {
    final bad = <String>[];
    for (final (file, line, raw) in _texts()) {
      if (_allowed.contains(raw)) continue;
      final t = raw.replaceAll(_interp, '');
      if (!t.contains(' ') && !_ok.hasMatch(t)) continue;
      if (_tu.hasMatch(t)) bad.add('$file:$line tú: $raw');
      if (_terms.hasMatch(t)) bad.add('$file:$line término: $raw');
      if (_ok.hasMatch(t)) bad.add('$file:$line botón: $raw');
    }
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
