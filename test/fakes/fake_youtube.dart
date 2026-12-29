// YouTube simulado (plan 2 · 08.28): un servidor en la misma máquina que
// contesta con la forma de las respuestas reales (búsqueda, radio, ficha,
// letra, listas) y entrega audio como googlevideo. Sirve para las pruebas en
// la PC y para la prueba de humo en el emulador, donde YouTube no responde.
// También inyecta fallas de red (08.31): demora, cortes, 403 y 503.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:sonora/core/audio_proxy.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/net_pool.dart';

/// Un tono dentro de un MP4 (sonido sin comprimir): lo abren mpv y ExoPlayer
/// y pesa ~88 KB por segundo, así que cruza varios tramos de 1 MB.
Uint8List toneMp4(int sec, {int hz = 440}) {
  const rate = 44100, perChunk = 4410;
  final n = rate * sec, chunks = n ~/ perChunk;
  Uint8List u32(List<int> v) {
    final d = ByteData(v.length * 4);
    for (final (i, x) in v.indexed) {
      d.setUint32(i * 4, x);
    }
    return d.buffer.asUint8List();
  }

  List<int> u16(List<int> v) => [
    for (final x in v) ...[x >> 8 & 255, x & 255],
  ];
  List<int> box(String type, List<List<int>> parts) {
    final size = 8 + parts.fold<int>(0, (a, b) => a + b.length);
    return [
      ...u32([size]),
      ...type.codeUnits,
      for (final p in parts) ...p,
    ];
  }

  final matrix = u32([0x10000, 0, 0, 0, 0x10000, 0, 0, 0, 0x40000000]);
  final ms = sec * 1000;
  final ftyp = box('ftyp', [
    'M4A '.codeUnits,
    u32([512]),
    'isomiso2M4A '.codeUnits,
  ]);
  List<int> moov(int dataAt) => box('moov', [
    box('mvhd', [
      u32([0, 0, 0, 1000, ms, 0x10000]),
      u16([0x100, 0]),
      u32([0, 0]),
      matrix,
      u32([0, 0, 0, 0, 0, 0, 2]),
    ]),
    box('trak', [
      box('tkhd', [
        u32([3, 0, 0, 1, 0, ms, 0, 0]),
        u16([0, 0, 0x100, 0]),
        matrix,
        u32([0, 0]),
      ]),
      box('mdia', [
        box('mdhd', [
          u32([0, 0, 0, rate, n]),
          u16([0x55c4, 0]),
        ]),
        box('hdlr', [
          u32([0, 0]),
          'soun'.codeUnits,
          u32([0, 0, 0]),
          [0],
        ]),
        box('minf', [
          box('smhd', [
            u32([0, 0]),
          ]),
          box('dinf', [
            box('dref', [
              u32([0, 1]),
              box('url ', [
                u32([1]),
              ]),
            ]),
          ]),
          box('stbl', [
            box('stsd', [
              u32([0, 1]),
              box('sowt', [
                u16([0, 0, 0, 1, 0, 0, 0, 0, 1, 16, 0, 0]),
                u32([rate << 16]),
              ]),
            ]),
            box('stts', [
              u32([0, 1, n, 1]),
            ]),
            box('stsc', [
              u32([0, 1, 1, perChunk, 1]),
            ]),
            box('stsz', [
              u32([0, 2, n]),
            ]),
            box('stco', [
              u32([
                0,
                chunks,
                for (var i = 0; i < chunks; i++) dataAt + i * perChunk * 2,
              ]),
            ]),
          ]),
        ]),
      ]),
    ]),
  ]);
  final head = ftyp.length + moov(0).length + 8;
  final pcm = ByteData(n * 2);
  for (var i = 0; i < n; i++) {
    pcm.setInt16(
      i * 2,
      (math.sin(i * hz * 2 * math.pi / rate) * 6000).round(),
      Endian.little,
    );
  }
  return (BytesBuilder(copy: false)
        ..add(ftyp)
        ..add(moov(head))
        ..add(u32([n * 2 + 8]))
        ..add('mdat'.codeUnits)
        ..add(pcm.buffer.asUint8List()))
      .takeBytes();
}

class FakeSong {
  const FakeSong(this.id, this.title, this.artist, this.sec, [this.album]);
  final String id, title, artist;
  final int sec;
  final String? album;
  String get time => '${sec ~/ 60}:${'${sec % 60}'.padLeft(2, '0')}';
}

class FakeYouTube {
  FakeYouTube._(this._srv, this.audio) {
    _srv.listen((r) => _on(r).catchError((_) {}));
  }

  static Future<FakeYouTube> start({int seconds = 45}) async => FakeYouTube._(
    await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    toneMp4(seconds),
  );

  final HttpServer _srv;
  final Uint8List audio;

  static const songs = [
    FakeSong('hum0aaaaaa1', 'Río de prueba', 'Los Simulados', 45, 'MPREb_uno'),
    FakeSong('hum0aaaaaa2', 'Luz de emulador', 'Los Simulados', 45),
    FakeSong('hum0aaaaaa3', 'Marea falsa', 'Dúo Fixture', 45),
    FakeSong('hum0aaaaaa4', 'Tercera vuelta', 'Dúo Fixture', 45),
  ];

  // --- Fallas a pedido ---

  /// Espera antes de contestar cada pedido.
  Duration latency = Duration.zero;

  /// Uno de cada tantos tramos de audio se corta por la mitad (0 = nunca).
  int cutEvery = 0;

  /// Cada dirección de audio sirve solo hasta este byte y después da 403.
  int? denyAfter;

  /// Las próximas respuestas de catálogo son 503.
  int apiFails = 0;

  /// Todo cerrado: como si se cayera la red.
  bool down = false;

  final asked = <String>[];
  int blocks = 0, denied = 0, cuts = 0, links = 0;

  String get host => '127.0.0.1:${_srv.port}';

  /// Dirección de audio nueva, como la que daría el extractor.
  Uri audioUrl(String id) => Uri.parse(
    'http://$host/videoplayback?id=$id&itag=140&n=${++links}'
    '&clen=${audio.length}&mime=audio/mp4'
    '&expire=${DateTime.now().millisecondsSinceEpoch ~/ 1000 + 20000}',
  );

  /// Conecta la app entera con este servidor.
  void install() {
    AudioProxy.testHost = host;
    MusicSource.testResolver = (id, q) async {
      if (down) throw const SocketException('sin red (simulado)');
      await Future<void>.delayed(latency);
      return AudioSource(audioUrl(id));
    };
    PooledClient.base = () => FakeNet(this);
  }

  static void uninstall() {
    AudioProxy.testHost = null;
    MusicSource.testResolver = null;
    PooledClient.base = http.Client.new;
  }

  Future<void> close() => _srv.close(force: true);

  Future<void> _on(HttpRequest req) async {
    final res = req.response;
    final body = await utf8.decodeStream(req);
    asked.add(req.uri.path);
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (down) {
      (await res.detachSocket(writeHeaders: false)).destroy();
      return;
    }
    final path = req.uri.path;
    if (path == '/videoplayback') return _stream(req);
    if (path.startsWith('/youtubei/v1/')) {
      if (apiFails > 0) {
        apiFails--;
        res.statusCode = 503;
        return res.close();
      }
      final data = _api(
        path.substring('/youtubei/v1/'.length),
        jsonDecode(body) as Map,
      );
      res.statusCode = data == null ? 404 : 200;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(data ?? {}));
      return res.close();
    }
    res.statusCode = 404;
    return res.close();
  }

  Future<void> _stream(HttpRequest req) async {
    final res = req.response, q = req.uri.queryParameters;
    final m =
        RegExp(r'(\d+)-(\d+)').firstMatch(q['range'] ?? '') ??
        RegExp(r'(\d+)-(\d*)').firstMatch(req.headers.value('range') ?? '');
    final a = int.parse(m?[1] ?? '0');
    final b = math.min(
      int.tryParse(m?[2] ?? '') ?? audio.length,
      audio.length - 1,
    );
    blocks++;
    if (denyAfter != null && a >= denyAfter! * int.parse(q['n']!)) {
      denied++;
      res.statusCode = 403;
      return res.close();
    }
    res.headers.contentType = ContentType('audio', 'mp4');
    res.contentLength = b - a + 1;
    if (cutEvery > 0 && blocks % cutEvery == 0) {
      cuts++;
      final s = await res.detachSocket();
      s.add(Uint8List.sublistView(audio, a, a + (b - a) ~/ 2));
      await s.flush();
      s.destroy();
      return;
    }
    res.add(Uint8List.sublistView(audio, a, b + 1));
    return res.close();
  }

  // --- Respuestas de innertube ---

  Map<String, Object?> _runs(List<String> t) => {
    'runs': [
      for (final x in t) {'text': x},
    ],
  };

  Map<String, Object?> _col(List<String> t) => {
    'musicResponsiveListItemFlexColumnRenderer': {'text': _runs(t)},
  };

  Map<String, Object?> _row(FakeSong s) => {
    'musicResponsiveListItemRenderer': {
      'playlistItemData': {'videoId': s.id},
      'flexColumns': [
        _col([s.title]),
        _col([s.artist, ' • ', 'Pruebas', ' • ', s.time]),
      ],
      if (s.album != null)
        'menu': {
          'navigationEndpoint': {
            'browseEndpoint': {'browseId': s.album},
          },
        },
    },
  };

  Map<String, Object?>? _api(String endpoint, Map body) {
    switch (endpoint) {
      case 'search':
        final q = '${body['query'] ?? ''}'.toLowerCase();
        final hits = [
          for (final s in songs)
            if ('${s.title} ${s.artist}'.toLowerCase().contains(q)) s,
        ];
        // Álbumes y artistas no tienen resultados simulados.
        final isSongs = '${body['params']}'.startsWith('EgWKAQII');
        return {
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
                                if (isSongs)
                                  for (final s in hits.isEmpty ? songs : hits)
                                    _row(s),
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
      case 'next':
        final id = body['videoId'];
        return {
          'contents': {
            'singleColumnMusicWatchNextResultsRenderer': {
              'tabbedRenderer': {
                'watchNextTabbedResultsRenderer': {
                  'tabs': [
                    {
                      'tabRenderer': {
                        'content': {
                          'musicQueueRenderer': {
                            'content': {
                              'playlistPanelRenderer': {
                                'contents': [
                                  for (final s in songs)
                                    if (s.id != id)
                                      {
                                        'playlistPanelVideoRenderer': {
                                          'videoId': s.id,
                                          'title': _runs([s.title]),
                                          'longBylineText': _runs([
                                            s.artist,
                                            ' • ',
                                            'Pruebas',
                                          ]),
                                          'lengthText': _runs([s.time]),
                                        },
                                      },
                                ],
                              },
                            },
                          },
                        },
                      },
                    },
                  ],
                },
              },
            },
          },
        };
      case 'player':
        final s = songs.where((s) => s.id == body['videoId']).firstOrNull;
        if (s == null) return null;
        return {
          'playabilityStatus': {'status': 'OK'},
          'videoDetails': {
            'videoId': s.id,
            'title': s.title,
            'author': '${s.artist} - Topic',
            'lengthSeconds': '${s.sec}',
            'shortDescription': '0:00 Inicio\n0:15 Medio\n0:30 Final',
          },
          'playerConfig': {
            'audioConfig': {'loudnessDb': -3.5},
          },
        };
      case 'music/get_search_suggestions':
        return {
          'contents': [
            {
              'searchSuggestionsSectionRenderer': {
                'contents': [
                  for (final s in songs)
                    {
                      'searchSuggestionRenderer': {
                        'suggestion': _runs([s.title.toLowerCase()]),
                      },
                    },
                ],
              },
            },
          ],
        };
    }
    return null;
  }
}

/// Manda al servidor simulado lo que iría a YouTube. El resto de internet no
/// existe: así una prueba nunca depende de afuera.
class FakeNet extends http.BaseClient {
  FakeNet(this.yt);
  final FakeYouTube yt;
  final _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    final h = r.url.host;
    if (h == '127.0.0.1') return _inner.send(r);
    if (!h.endsWith('youtube.com')) {
      throw http.ClientException('sin internet en la prueba', r.url);
    }
    final to = http.Request(
      r.method,
      r.url.replace(scheme: 'http', host: '127.0.0.1', port: yt._srv.port),
    )..headers.addAll(r.headers);
    to.bodyBytes = await r.finalize().toBytes();
    return _inner.send(to);
  }

  @override
  void close() => _inner.close();
}
