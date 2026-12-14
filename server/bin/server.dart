import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_static/shelf_static.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

/// Servidor intermedio de Sonora Web:
/// - /api/search?q=..&page=N  búsqueda
/// - /api/related/<id>        canciones relacionadas
/// - /api/stream/<id>         retransmite el audio (con soporte de Range)
/// - el resto sirve la app web compilada (WEB_DIR).
final yt = YoutubeExplode();
final client = http.Client();
final _searchCache = <String, List<VideoSearchList>>{};
final _urlCache = <String, (Uri, String, DateTime)>{};

final _clients = [
  YoutubeApiClient.androidVr,
  YoutubeApiClient.ios,
  YoutubeApiClient.androidSdkless,
];

Map<String, dynamic> _track(Video v) => {
      'id': v.id.value,
      'title': v.title,
      'artist': v.author.replaceAll(RegExp(r'\s*-\s*Topic$'), ''),
      'd': v.duration?.inSeconds ?? 0,
    };

bool _musicLike(Video v) {
  final d = v.duration?.inSeconds ?? 0;
  return d > 30 && d < 20 * 60;
}

Response _json(Object body) => Response.ok(jsonEncode(body),
    headers: {'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store'});

Future<Response> _search(Request req) async {
  final q = req.url.queryParameters['q']?.trim() ?? '';
  final page = int.tryParse(req.url.queryParameters['page'] ?? '0') ?? 0;
  if (q.isEmpty) return _json([]);
  var pages = _searchCache[q];
  if (pages == null || page == 0) {
    pages = [await yt.search.search(q)];
    _searchCache[q] = pages;
    if (_searchCache.length > 200) _searchCache.remove(_searchCache.keys.first);
  }
  while (pages.length <= page) {
    final next = await pages.last.nextPage();
    if (next == null) return _json([]);
    pages.add(next);
  }
  return _json(pages[page].where(_musicLike).map(_track).toList());
}

Future<Response> _related(Request req, String id) async {
  try {
    final video = await yt.videos.get(id);
    final rel = await yt.videos.getRelatedVideos(video);
    final list = rel?.where(_musicLike).take(15).map(_track).toList() ?? [];
    if (list.isNotEmpty) return _json(list);
  } catch (_) {}
  // Alternativa si YouTube limita la página de vídeo: buscar por artista.
  final artist = req.url.queryParameters['artist'];
  if (artist == null || artist.isEmpty) return _json([]);
  final res = await yt.search.search('$artist music');
  return _json(res.where(_musicLike).where((v) => v.id.value != id).take(15).map(_track).toList());
}

/// Elige audio en contenedor mp4 (m4a/AAC): lo reproducen todos los navegadores, Safari incluido.
Future<(Uri, String)> _audio(String id) async {
  final cached = _urlCache[id];
  if (cached != null && DateTime.now().difference(cached.$3).inMinutes < 60) {
    return (cached.$1, cached.$2);
  }
  final manifest = await yt.videos.streamsClient.getManifest(id, ytClients: _clients, requireWatchPage: false);
  final audio = manifest.audioOnly.toList();
  if (audio.isEmpty) throw Exception('sin audio');
  final mp4 = audio.where((s) => s.container == StreamContainer.mp4).toList();
  final pick = (mp4.isNotEmpty ? mp4 : audio)
      .reduce((a, b) => a.bitrate.bitsPerSecond >= b.bitrate.bitsPerSecond ? a : b);
  final type = pick.container == StreamContainer.mp4 ? 'audio/mp4' : 'audio/webm';
  _urlCache[id] = (pick.url, type, DateTime.now());
  return (pick.url, type);
}

Future<Response> _stream(Request req, String id) async {
  if (!RegExp(r'^[\w-]{11}$').hasMatch(id)) return Response.badRequest();
  try {
    final (url, type) = await _audio(id);
    final upstream = http.Request('GET', url)
      ..headers['range'] = req.headers['range'] ?? 'bytes=0-';
    final res = await client.send(upstream);
    if (res.statusCode >= 400) {
      _urlCache.remove(id);
      return Response(502, body: 'upstream ${res.statusCode}');
    }
    final headers = <String, String>{
      'content-type': type,
      'accept-ranges': 'bytes',
      'cache-control': 'no-store',
    };
    for (final h in ['content-length', 'content-range']) {
      final v = res.headers[h];
      if (v != null) headers[h] = v;
    }
    return Response(res.statusCode, body: res.stream, headers: headers);
  } catch (e) {
    return Response.internalServerError(body: '$e');
  }
}

Middleware _cors() => (inner) => (req) async {
      if (req.method == 'OPTIONS') {
        return Response.ok('', headers: _corsHeaders);
      }
      final res = await inner(req);
      return res.change(headers: _corsHeaders);
    };

const _corsHeaders = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': 'range, content-type',
  'access-control-expose-headers': 'content-length, content-range, accept-ranges',
};

Future<void> main() async {
  final webDir = Platform.environment['WEB_DIR'] ?? 'web';
  final port = int.parse(Platform.environment['PORT'] ?? '8080');

  final api = Router()
    ..get('/api/search', _search)
    ..get('/api/related/<id>', _related)
    ..get('/api/stream/<id>', _stream)
    ..get('/api/health', (Request _) => Response.ok('ok'));

  final static = Directory(webDir).existsSync()
      ? createStaticHandler(webDir, defaultDocument: 'index.html')
      : (Request _) => Response.notFound('web no compilada');

  final handler = const Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(_cors())
      .addHandler(Cascade().add(api.call).add(static).handler);

  final server = await io.serve(handler, InternetAddress.anyIPv4, port);
  print('Sonora server en :${server.port} (web: $webDir)');
}
