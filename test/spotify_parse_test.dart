import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/spotify_import.dart';

void main() {
  test('líneas "Artista - Canción"', () {
    final r = SpotifyImport.parseText(
      'Shakira - Hips Don\'t Lie\n\nSoda Stereo - De música ligera',
    );
    expect(r.length, 2);
    expect(r.first.artist, 'Shakira');
    expect(r.first.title, "Hips Don't Lie");
  });

  test('CSV de Exportify', () {
    final r = SpotifyImport.parseText(
      'Track Name,Artist Name(s),Album\n"Flowers","Miley Cyrus","Endless"\n"Tusa","Karol G;Nicki Minaj","Tusa"',
    );
    expect(r.length, 2);
    expect(r[1].artist, 'Karol G, Nicki Minaj');
  });

  test('entradas aleatorias no rompen el parser (fuzz)', () {
    final rnd = Random(42);
    const chars = 'ab -,;"\n\r\tñ😀,,"" Track Name';
    for (var i = 0; i < 500; i++) {
      final s = String.fromCharCodes(
        List.generate(
          rnd.nextInt(200),
          (_) => chars.codeUnitAt(rnd.nextInt(chars.length)),
        ),
      );
      expect(() => SpotifyImport.parseText(s), returnsNormally);
    }
  });

  test('página de la API de Spotify (playlist y álbum)', () {
    final (a, total, next) = SpotifyImport.parseApiPage({
      'total': 250,
      'next': 'x',
      'items': [
        {
          'track': {
            'name': 'Take On Me',
            'artists': [
              {'name': 'a-ha'},
            ],
          },
        },
        {'track': null},
      ],
    });
    expect(a.single.title, 'Take On Me');
    expect(a.single.artist, 'a-ha');
    expect(total, 250);
    expect(next, isTrue);
    final (b, _, more) = SpotifyImport.parseApiPage({
      'next': null,
      'items': [
        {
          'name': 'Uno',
          'artists': [
            {'name': 'X'},
            {'name': 'Y'},
          ],
        },
      ],
    });
    expect(b.single.artist, 'X, Y');
    expect(more, isFalse);
  });
}
