import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/assistant.dart';
import 'package:sonora/core/audio_handler.dart';
import 'package:sonora/core/audio_math.dart';
import 'package:sonora/core/cleanup.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/models.dart';
import 'package:sonora/core/suggestions.dart';
import 'package:sonora/core/updater.dart';
import 'package:sonora/core/ytmusic.dart';

Track _t(String id, String artist) => Track(id: id, title: id, artist: artist);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('relevo: cuánto dura la cola y cuándo preparar/pasar', () {
    expect(AudioMath.tailLead(6, true), 6);
    expect(AudioMath.tailLead(0, true), 4);
    expect(AudioMath.tailLead(0, false), 0);
    const total = Duration(seconds: 200);
    expect(AudioMath.handoffPhase(const Duration(seconds: 100), total, 4), 0);
    expect(AudioMath.handoffPhase(const Duration(seconds: 190), total, 4), 1);
    expect(AudioMath.handoffPhase(const Duration(seconds: 197), total, 4), 2);
    // Canciones cortas o sin relevo: nunca.
    expect(
      AudioMath.handoffPhase(
        const Duration(seconds: 25),
        const Duration(seconds: 29),
        4,
      ),
      0,
    );
    expect(AudioMath.handoffPhase(const Duration(seconds: 199), total, 0), 0);
  });

  test('sugerencias: consenso y gustos suben, saltos bajan, sin repetir artista seguido', () {
    final lists = [
      [_t('a1', 'A'), _t('b1', 'B'), _t('c1', 'C'), _t('a2', 'A')],
      [_t('b1', 'B'), _t('d1', 'D'), _t('a3', 'A'), _t('a4', 'A')],
    ];
    final r = rankSuggestions(
      lists,
      const TasteSignals(
        heard: {'c1'},
        followed: {'D'},
        skipsByArtist: {'B': 5},
      ),
    );
    final ids = r.map((t) => t.id).toList();
    expect(ids.contains('c1'), isFalse); // ya escuchada
    expect(ids.first, 'd1'); // artista seguido
    expect(ids.indexOf('b1') > ids.indexOf('a1'), isTrue); // B se salta
    expect(r.where((t) => t.artist == 'A').length <= 3, isTrue); // máximo 3
    for (var i = 1; i < r.length; i++) {
      expect(r[i].artist == r[i - 1].artist, isFalse);
    }
  });

  test('asistente: lee llamadas a herramientas y texto', () {
    final (calls, text) = parseAssistantResponse({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': 'Listo '},
              {
                'functionCall': {
                  'name': 'control_player',
                  'args': {'action': 'sleep_timer', 'minutes': 20},
                },
              },
            ],
          },
        },
      ],
    });
    expect(text, 'Listo');
    expect(calls.single.name, 'control_player');
    expect(calls.single.args['minutes'], 20);
  });

  test(
    'canales: estable ignora beta; volver atrás busca la estable previa',
    () {
      final rels = [
        {'tag_name': 'b40', 'prerelease': true},
        {'tag_name': 'b38', 'prerelease': false},
        {'tag_name': 'b35', 'prerelease': false},
        {'tag_name': 'b39', 'draft': true},
      ];
      expect(
        Updater.pickRelease(rels, beta: false, current: 36)?['tag_name'],
        'b38',
      );
      expect(
        Updater.pickRelease(rels, beta: true, current: 36)?['tag_name'],
        'b40',
      );
      expect(Updater.pickRelease(rels, beta: false, current: 38), isNull);
      expect(Updater.previousRelease(rels, current: 38)?['tag_name'], 'b35');
    },
  );

  test('limpieza: instaladores ya usados y temporales viejos', () {
    final now = DateTime(2026, 12, 17);
    final old = now.subtract(const Duration(days: 3));
    final del = Cleanup.pick(
      {
        '/tmp/sonora-setup-b30.exe': now,
        '/tmp/sonora-setup-b40.exe': now,
        '/d/abc.audio.part': old,
        '/d/new.audio.part': now,
        '/t/sonora_x.m4a': old,
        '/t/otro.txt': old,
      },
      build: 33,
      now: now,
    );
    expect(del.toSet(), {
      '/tmp/sonora-setup-b30.exe',
      '/d/abc.audio.part',
      '/t/sonora_x.m4a',
    });
  });

  test('Android Auto: carpetas y reproducir con contexto', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = Library();
    await lib.load(db: LibraryDb.memory());
    lib.toggleFavorite(_t('x', 'X'));
    lib.toggleFavorite(_t('y', 'Y'));
    lib.createPlaylist('Ruta', tracks: [_t('z', 'Z')]);
    final b = AutoBrowser(lib);
    expect(b.children(AudioService.browsableRootId).map((m) => m.id), [
      'fav',
      'most',
      'hist',
      'lists',
    ]);
    final favs = b.children('fav');
    expect(favs.map((m) => m.id), ['fav|y', 'fav|x']);
    final (list, i) = b.resolve('fav|x');
    expect(list[i].id, 'x');
    final pl = b.children('lists').single;
    expect(b.children(pl.id).single.id, '${pl.id}|z');
  });

  test('YouTube Music: álbumes de la búsqueda y de la página', () {
    Map<String, dynamic> runs(List<String> t) => {
      'runs': [
        for (final x in t) {'text': x},
      ],
    };
    Map<String, dynamic> col(List<String> t) => {
      'musicResponsiveListItemFlexColumnRenderer': {'text': runs(t)},
    };
    final search = {
      'contents': {
        'tabbedSearchResultsRenderer': {
          'tabs': [
            {
              'tabRenderer': {
                'content': {
                  'sectionListRenderer': {
                    'contents': [
                      {
                        'musicShelfRenderer': {
                          'contents': [
                            {
                              'musicResponsiveListItemRenderer': {
                                'navigationEndpoint': {
                                  'browseEndpoint': {'browseId': 'MPREb_1'},
                                },
                                'flexColumns': [
                                  col(['Canción Animal']),
                                  col([
                                    'Álbum',
                                    ' • ',
                                    'Soda Stereo',
                                    ' • ',
                                    '1990',
                                  ]),
                                ],
                              },
                            },
                          ],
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
    final a = YtMusic.parseAlbumResults(search).single;
    expect(
      (a.id, a.title, a.artist, a.year),
      ('MPREb_1', 'Canción Animal', 'Soda Stereo', '1990'),
    );
    final page = {
      'contents': {
        'twoColumnBrowseResultsRenderer': {
          'tabs': [
            {
              'tabRenderer': {
                'content': {
                  'sectionListRenderer': {
                    'contents': [
                      {
                        'musicResponsiveHeaderRenderer': {
                          'title': runs(['Canción Animal']),
                          'straplineTextOne': runs(['Soda Stereo']),
                          'subtitle': runs(['Álbum', ' • ', '1990']),
                        },
                      },
                    ],
                  },
                },
              },
            },
          ],
          'secondaryContents': {
            'sectionListRenderer': {
              'contents': [
                {
                  'musicShelfRenderer': {
                    'contents': [
                      {
                        'musicResponsiveListItemRenderer': {
                          'playlistItemData': {'videoId': 'v1'},
                          'flexColumns': [
                            col(['(En) El Séptimo Día']),
                            col([]),
                            col(['12 M de reproducciones']),
                          ],
                          'fixedColumns': [
                            {
                              'musicResponsiveListItemFixedColumnRenderer': {
                                'text': runs(['5:03']),
                              },
                            },
                          ],
                        },
                      },
                    ],
                  },
                },
              ],
            },
          },
        },
      },
    };
    final (al, tracks) = YtMusic.parseAlbum('MPREb_1', page);
    expect(al.year, '1990');
    expect(tracks.single.artist, 'Soda Stereo');
    expect(tracks.single.durationSec, 303);
  });
}
