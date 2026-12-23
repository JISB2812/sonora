import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/db.dart';
import 'package:sonora/core/deep_link.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/ytmusic.dart';

void main() {
  group('DeepLink (07.39 / 01.50)', () {
    DeepLink? p(String s) => DeepLink.parse(Uri.parse(s));

    test('sonora://play/<id>', () {
      final l = p('sonora://play/dQw4w9WgXcQ')!;
      expect(l.kind, LinkKind.play);
      expect(l.arg, 'dQw4w9WgXcQ');
      expect(p('sonora://play/corto'), isNull);
    });

    test('búsqueda, pestaña, atajos', () {
      expect(p('sonora://search?q=soda%20stereo')!.arg, 'soda stereo');
      expect(p('sonora://search')!.arg, isNull);
      expect(p('sonora://tab/biblioteca')!.arg, '2');
      expect(p('sonora://tab/nada'), isNull);
      expect(p('sonora://parahora')!.kind, LinkKind.paraAhora);
      expect(p('sonora://favoritos')!.kind, LinkKind.favorites);
      expect(p('sonora://otra'), isNull);
    });

    test('enlaces de YouTube: canción y lista', () {
      expect(
        p('https://music.youtube.com/watch?v=dQw4w9WgXcQ&list=PLx')!.kind,
        LinkKind.play,
      );
      final l = p(
        'https://music.youtube.com/playlist?list=PLabcdefghijklmnop',
      )!;
      expect(l.kind, LinkKind.importList);
      expect(l.arg, 'PLabcdefghijklmnop');
      // Mix automático: no se importa.
      expect(p('https://www.youtube.com/playlist?list=RDabcdefghijkl'), isNull);
      expect(p('https://example.com/?list=PLabcdefghijklmnop'), isNull);
    });
  });

  group('Portadas por tamaño (04.31)', () {
    test('YouTube: chica = mqdefault', () {
      const t = Track(id: 'dQw4w9WgXcQ', title: 'a', artist: 'b');
      expect(t.thumbFor(144), contains('mqdefault'));
      expect(t.thumbFor(280), contains('hqdefault'));
      expect(t.thumbFor(600), contains('hq720'));
    });

    test('Google: reescribe el tamaño', () {
      const u = 'https://lh3.googleusercontent.com/abc=w544-h544-l90-rj';
      expect(Track.sizedArt(u, 120), endsWith('=w120-h120-l90-rj'));
      expect(Track.sizedArt(u, 10), endsWith('=w60-h60-l90-rj'));
      expect(Track.sizedArt('https://x.com/a.jpg', 120), 'https://x.com/a.jpg');
    });
  });

  test('Título de lista YTM (07.29)', () {
    final data = {
      'header': {
        'musicResponsiveHeaderRenderer': {
          'title': {
            'runs': [
              {'text': 'Rock '},
              {'text': 'nacional'},
            ],
          },
        },
      },
    };
    expect(YtMusic.playlistTitle(data), 'Rock nacional');
    expect(YtMusic.playlistTitle(const {}), isNull);
  });

  test('WAL no rompe la base en memoria (06.38)', () {
    final db = LibraryDb.memory();
    expect(db.db.select('PRAGMA foreign_keys').first.values.first, 1);
  });
}
