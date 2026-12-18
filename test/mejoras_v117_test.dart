import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/audio_math.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/playlist_tools.dart';
import 'package:sonora/core/ytmusic.dart';

Track _t(String id, String title, String artist) =>
    Track(id: id, title: title, artist: artist, durationSec: 200);

void main() {
  group('corte a mitad de canción', () {
    const total = Duration(minutes: 3);
    test('a mitad se retoma', () {
      expect(
        AudioMath.isMidSongDrop(
          position: const Duration(seconds: 90),
          total: total,
          drops: 0,
        ),
        isTrue,
      );
    });
    test('al final es fin de verdad', () {
      expect(
        AudioMath.isMidSongDrop(
          position: const Duration(seconds: 177),
          total: total,
          drops: 0,
        ),
        isFalse,
      );
    });
    test('al principio o canción corta no', () {
      expect(
        AudioMath.isMidSongDrop(
          position: const Duration(seconds: 1),
          total: total,
          drops: 0,
        ),
        isFalse,
      );
      expect(
        AudioMath.isMidSongDrop(
          position: const Duration(seconds: 10),
          total: const Duration(seconds: 25),
          drops: 0,
        ),
        isFalse,
      );
    });
    test('se rinde tras muchos cortes', () {
      expect(
        AudioMath.isMidSongDrop(
          position: const Duration(seconds: 90),
          total: total,
          drops: AudioMath.maxDrops,
        ),
        isFalse,
      );
    });
  });

  group('misma canción', () {
    test('mismo id', () {
      expect(sameSong(_t('a', 'X', 'Y'), _t('a', 'Z', 'W')), isTrue);
    });
    test('otra versión del mismo tema', () {
      expect(
        sameSong(
          _t('a', 'River Flows in You', 'Yiruma'),
          _t('b', 'River Flows In You (Official Audio)', 'Yiruma, Otro'),
        ),
        isTrue,
      );
      expect(
        sameSong(_t('a', 'Canción', 'Él'), _t('b', 'cancion', 'el')),
        isTrue,
      );
    });
    test('distinta canción', () {
      expect(
        sameSong(
          _t('a', 'Kiss the Rain', 'Yiruma'),
          _t('b', 'Maybe', 'Yiruma'),
        ),
        isFalse,
      );
      expect(sameSong(null, _t('a', 'X', 'Y')), isFalse);
    });
  });

  test('búsqueda apunta al artista', () {
    expect(artistMatches('yiruma', 'Yiruma'), isTrue);
    expect(artistMatches('Yiruma river flows', 'Yiruma'), isTrue);
    expect(artistMatches('soda', 'Soda Stereo'), isTrue);
    expect(artistMatches('bad bunny', 'Bad Bunny'), isTrue);
    expect(artistMatches('despacito', 'Luis Fonsi'), isFalse);
    expect(artistMatches('a', 'ABBA'), isFalse);
  });

  test('página de artista de YouTube Music', () {
    Map<String, dynamic> runs(String t) => {
      'runs': [
        {'text': t},
      ],
    };
    Map<String, dynamic> two(String id, String t, String sub, [String? pt]) => {
      'musicTwoRowItemRenderer': {
        'title': runs(t),
        'subtitle': {
          'runs': [
            {'text': sub},
            {'text': ' • '},
            {'text': '2011'},
          ],
        },
        'navigationEndpoint': {
          'browseEndpoint': {'browseId': id},
        },
      },
    };
    final data = <String, dynamic>{
      'header': {
        'musicImmersiveHeaderRenderer': {
          'title': runs('Yiruma'),
          'description': runs('Pianista coreano'),
        },
      },
      'contents': {
        'singleColumnBrowseResultsRenderer': {
          'tabs': [
            {
              'tabRenderer': {
                'content': {
                  'sectionListRenderer': {
                    'contents': [
                      {
                        'musicShelfRenderer': {
                          'title': {
                            'runs': [
                              {
                                'text': 'Canciones',
                                'navigationEndpoint': {
                                  'browseEndpoint': {'browseId': 'VLabc'},
                                },
                              },
                            ],
                          },
                          'contents': [
                            {
                              'musicResponsiveListItemRenderer': {
                                'playlistItemData': {'videoId': 'v1'},
                                'flexColumns': [
                                  {
                                    'musicResponsiveListItemFlexColumnRenderer':
                                        {'text': runs('River Flows in You')},
                                  },
                                  {
                                    'musicResponsiveListItemFlexColumnRenderer':
                                        {'text': runs('Yiruma')},
                                  },
                                ],
                              },
                            },
                          ],
                        },
                      },
                      {
                        'musicCarouselShelfRenderer': {
                          'header': {
                            'musicCarouselShelfBasicHeaderRenderer': {
                              'title': runs('Álbumes'),
                            },
                          },
                          'contents': [two('MPREa1', 'First Love', 'Álbum')],
                        },
                      },
                      {
                        'musicCarouselShelfRenderer': {
                          'header': {
                            'musicCarouselShelfBasicHeaderRenderer': {
                              'title': runs('Sencillos y EP'),
                            },
                          },
                          'contents': [two('MPREs1', 'Maybe', 'Sencillo')],
                        },
                      },
                      {
                        'musicCarouselShelfRenderer': {
                          'header': {
                            'musicCarouselShelfBasicHeaderRenderer': {
                              'title': runs('Fans también escuchan'),
                            },
                          },
                          'contents': [two('UCx', 'Kevin Kern', 'Artista')],
                        },
                      },
                    ],
                  },
                },
              },
            },
          ],
        },
      },
    };
    final d = YtMusic.parseArtist('UCy', data);
    expect(d.info.name, 'Yiruma');
    expect(d.description, 'Pianista coreano');
    expect(d.songs.single.title, 'River Flows in You');
    expect(d.songsBrowseId, 'VLabc');
    expect(d.albums.single.title, 'First Love');
    expect(d.albums.single.year, '2011');
    expect(d.singles.single.title, 'Maybe');
    expect(d.related.single.name, 'Kevin Kern');
  });
}
