import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/spotify_import.dart';

void main() {
  test('líneas "Artista - Canción"', () {
    final r = SpotifyImport.parseText('Shakira - Hips Don\'t Lie\n\nSoda Stereo - De música ligera');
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
        List.generate(rnd.nextInt(200), (_) => chars.codeUnitAt(rnd.nextInt(chars.length))),
      );
      expect(() => SpotifyImport.parseText(s), returnsNormally);
    }
  });

  test('página de pathfinder (playlist > 100)', () {
    final p = SpotifyImport.parsePage('playlist', {
      'data': {
        'playlistV2': {
          'content': {
            'totalCount': 250,
            'items': [
              {
                'itemV2': {
                  'data': {
                    '__typename': 'Track',
                    'name': 'Tusa',
                    'artists': {
                      'items': [
                        {
                          'profile': {'name': 'Karol G'},
                        },
                        {
                          'profile': {'name': 'Nicki Minaj'},
                        },
                      ],
                    },
                  },
                },
              },
              {
                'itemV2': {
                  'data': {'__typename': 'Episode', 'name': 'Podcast'},
                },
              },
            ],
          },
        },
      },
    });
    expect(p.total, 250);
    expect(p.raw, 2);
    expect(p.songs.length, 1);
    expect(p.songs.first.query, 'Tusa Karol G, Nicki Minaj');
  });

  test('página de pathfinder (álbum)', () {
    final p = SpotifyImport.parsePage('album', {
      'data': {
        'albumUnion': {
          'tracksV2': {
            'totalCount': 1,
            'items': [
              {
                'track': {
                  'name': 'Flowers',
                  'artists': {
                    'items': [
                      {
                        'profile': {'name': 'Miley Cyrus'},
                      },
                    ],
                  },
                },
              },
            ],
          },
        },
      },
    });
    expect(p.songs.single.artist, 'Miley Cyrus');
  });

  test('respuesta inesperada de pathfinder lanza FormatException', () {
    expect(
      () => SpotifyImport.parsePage('playlist', {'data': {}}),
      throwsFormatException,
    );
  });
}
