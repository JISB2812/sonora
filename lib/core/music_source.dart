import 'dart:convert';
import 'dart:math' show min;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'package:flutter/services.dart';

import 'audio_math.dart';
import 'audio_proxy.dart';
import 'diag.dart';
import 'library.dart' show LibraryDb;
import 'chapters.dart';
import 'radio_podcasts.dart';
import 'models.dart';
import 'net_retry.dart';
import 'platform.dart';
import 'settings.dart';
import 'ytdlp.dart';
import 'ytmusic.dart';

enum _Backend { none, newpipe, ytmusic, ytdlp, explode }

class AudioSource {
  const AudioSource(this.url, [this.headers = const {}]);
  final Uri url;
  final Map<String, String> headers;
}

/// Fuente de catálogo y streams (YouTube, API no oficial).
/// En web todo pasa por el servidor intermedio (/api), porque el
/// navegador no puede hablar directamente con YouTube (CORS).
class MusicSource {
  /// Base del servidor en web. Por defecto, el mismo origen que la página.
  static final Uri _api = Uri.base.resolve(
    const String.fromEnvironment('API_BASE', defaultValue: '/api/'),
  );
  String? _webQuery;

  /// Las pruebas reemplazan los extractores por un YouTube simulado
  /// (plan 2 · 08.28).
  @visibleForTesting
  static Future<AudioSource> Function(String id, AudioQuality q)? testResolver;
  static bool get _native => isAndroid && testResolver == null;
  int _webPage = 0;

  Future<List<Track>> _getTracks(String path, [Map<String, String>? q]) async {
    final res = await http.get(_api.resolve(path).replace(queryParameters: q));
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    return (jsonDecode(res.body) as List)
        .map((e) => Track.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  final YoutubeExplode _yt = YoutubeExplode();
  VideoSearchList? _lastPage;

  static final _clients = {
    'vr': YoutubeApiClient.androidVr,
    'ios': YoutubeApiClient.ios,
    'sdkless': YoutubeApiClient.androidSdkless,
    'tv': YoutubeApiClient.tv,
  };

  /// Registro de éxito/fallo por fuente (tabla source_stats). Ordena la
  /// escalera de recuperación: se prueba primero lo que más funciona.
  LibraryDb? stats;

  void _record(String source, bool ok, int ms) {
    try {
      stats?.recordSource(source, ok, ms);
    } catch (_) {}
  }

  /// Puntaje 0–1 (éxitos+1)/(intentos+2): sin datos = 0.5.
  static double score((int, int, int)? s) =>
      s == null ? 0.5 : (s.$1 + 1) / (s.$1 + s.$2 + 2);

  /// Clientes de youtube_explode ordenados por fiabilidad medida.
  List<MapEntry<String, YoutubeApiClient>> _rankedClients() {
    final st = stats?.sourceStats() ?? const {};
    return _clients.entries.toList()..sort(
      (a, b) =>
          score(st['explode:${b.key}'])
              .compareTo(score(st['explode:${a.key}'])),
    );
  }

  Track _toTrack(Video v) => Track(
    id: v.id.value,
    title: v.title,
    artist: v.author.replaceAll(RegExp(r'\s*-\s*Topic$'), ''),
    durationSec: v.duration?.inSeconds ?? 0,
  );

  bool _isMusicLike(Video v) {
    final d = v.duration?.inSeconds ?? 0;
    return d > 30 && d < 15 * 60;
  }

  static const _t = Timeouts.search;
  final YtMusic _ytm = YtMusic();

  /// Diagnóstico de la última búsqueda (se muestra en Ajustes › Acerca de).
  String lastSearchInfo = 'Sin búsquedas todavía';
  String? _query;
  _Backend _backend = _Backend.none;
  int _ytdlpNext = 1;

  static List<Track> _fromMaps(List? list) => [
    for (final e in list ?? const [])
      if (e is Map)
        Track(
          id: e['id'] as String,
          title: (e['title'] ?? '') as String,
          artist: (e['artist'] ?? '') as String,
          durationSec: ((e['d'] as num?) ?? 0).toInt(),
        ),
  ];

  /// Quita duplicados y lo que claramente no es una canción.
  static List<Track> _clean(List<Track> list) {
    final seen = <String>{};
    return [
      for (final t in list)
        if (t.id.isNotEmpty &&
            t.title.isNotEmpty &&
            (t.durationSec == 0 ||
                (t.durationSec > 30 && t.durationSec < 15 * 60)) &&
            seen.add(t.id))
          t,
    ];
  }

  /// Búsqueda que no toca la que sigue con «más resultados» en Buscar (la
  /// usan los invitados del modo fiesta).
  Future<List<Track>> searchAside(String query) async {
    final q = _query, b = _backend, n = _ytdlpNext;
    final wq = _webQuery, wp = _webPage;
    try {
      return await search(query);
    } finally {
      _query = q;
      _backend = b;
      _ytdlpNext = n;
      _webQuery = wq;
      _webPage = wp;
    }
  }

  /// Búsqueda por capas: canciones de YouTube Music (nativo en Android,
  /// innertube en el resto), luego yt-dlp (Windows) y youtube_explode.
  Future<List<Track>> search(String query) async {
    if (kIsWeb) {
      _webQuery = query;
      _webPage = 0;
      return _getTracks('search', {'q': query, 'page': '0'});
    }
    _query = query;
    final errors = <String>[];
    if (_native) {
      try {
        final r = _clean(
          _fromMaps(
            await _ch.invokeListMethod('search', {'q': query}).timeout(_t),
          ),
        );
        if (r.isNotEmpty) {
          _backend = _Backend.newpipe;
          lastSearchInfo = 'NewPipe (YouTube Music) · ${r.length} resultados';
          return r;
        }
      } catch (e) {
        errors.add('NewPipe: $e');
        Diag.log('NewPipe falló: $e');
      }
    }
    try {
      final r = _clean(await _ytm.search(query).timeout(_t));
      if (r.isNotEmpty) {
        _backend = _Backend.ytmusic;
        lastSearchInfo =
            'YouTube Music · ${r.length} resultados'
            '${errors.isEmpty ? '' : '\nFallos previos: ${errors.join(' | ')}'}';
        return r;
      }
    } catch (e) {
      errors.add('YTM: $e');
    }
    if (isWindows) {
      try {
        final r = _clean(_fromMaps(await YtDlp.search(query).timeout(_t)));
        if (r.isNotEmpty) {
          _backend = _Backend.ytdlp;
          _ytdlpNext = 31;
          lastSearchInfo =
              'yt-dlp · ${r.length} resultados\nFallos previos: ${errors.join(' | ')}';
          return r;
        }
      } catch (e) {
        errors.add('$e');
      }
    }
    try {
      _lastPage = await _yt.search.search(query).timeout(_t);
      _backend = _Backend.explode;
      lastSearchInfo =
          'youtube_explode (respaldo)\nFallos previos: ${errors.join(' | ')}';
      return _clean(_lastPage!.where(_isMusicLike).map(_toTrack).toList());
    } catch (e) {
      errors.add('$e');
    }
    _backend = _Backend.none;
    lastSearchInfo = 'Todo falló: ${errors.join(' | ')}';
    Diag.log('búsqueda "$query": $lastSearchInfo');
    throw Exception('No se pudo buscar. ${errors.first}');
  }

  final Map<String, List<Track>> _shelfCache = {};

  /// Búsqueda independiente (no altera la paginación del buscador), con caché.
  Future<List<Track>> shelf(String query) async {
    final hit = _shelfCache[query];
    if (hit != null) return hit;
    List<Track> r = [];
    if (kIsWeb) {
      r = await _getTracks('search', {'q': query, 'page': '0'});
    } else {
      if (_native) {
        try {
          r = _clean(
            _fromMaps(
              await _ch.invokeListMethod('search', {'q': query}).timeout(_t),
            ),
          );
        } catch (_) {}
      }
      if (r.isEmpty) {
        try {
          r = _clean(await _ytm.search(query).timeout(_t));
        } catch (_) {}
      }
      if (r.isEmpty && isWindows) {
        try {
          r = _clean(
            _fromMaps(await YtDlp.search(query, count: 20).timeout(_t)),
          );
        } catch (_) {}
      }
      if (r.isEmpty) {
        try {
          r = _clean(
            (await _yt.search.search(query).timeout(_t))
                .where(_isMusicLike)
                .map(_toTrack)
                .toList(),
          );
        } catch (_) {}
      }
    }
    if (r.isNotEmpty) _shelfCache[query] = r;
    return r;
  }

  Future<List<Track>> nextPage() async {
    if (kIsWeb) {
      if (_webQuery == null) return [];
      return _getTracks('search', {'q': _webQuery!, 'page': '${++_webPage}'});
    }
    final q = _query;
    if (q == null) return [];
    try {
      switch (_backend) {
        case _Backend.newpipe:
          return _clean(
            _fromMaps(
              await _ch
                  .invokeListMethod('search', {'q': q, 'more': true})
                  .timeout(_t),
            ),
          );
        case _Backend.ytmusic:
          return _clean(await _ytm.search(q, more: true));
        case _Backend.ytdlp:
          final r = _fromMaps(await YtDlp.search(q, start: _ytdlpNext));
          _ytdlpNext += 30;
          return _clean(r);
        case _Backend.explode:
          final next = await _lastPage?.nextPage();
          if (next == null) return [];
          _lastPage = next;
          return _clean(next.where(_isMusicLike).map(_toTrack).toList());
        case _Backend.none:
          return [];
      }
    } catch (_) {
      return [];
    }
  }

  /// Canciones relacionadas, para la "radio" automática al final de la cola.
  final Map<String, List<Track>> _relatedCache = {};

  Future<List<Track>> relatedCached(Track t) async {
    final hit = _relatedCache[t.id];
    if (hit != null) return hit;
    final r = await related(t);
    // Un fallo pasajero (sin red) no se guarda como «no hay parecidas».
    if (r.isNotEmpty) _relatedCache[t.id] = r;
    return r;
  }

  Future<List<Track>> related(Track t) async {
    if (kIsWeb) {
      return _getTracks('related/${t.id}', {
        'artist': t.artist,
      }).catchError((_) => <Track>[]);
    }
    try {
      final r = _clean(await _ytm.radio(t.id).timeout(_t));
      if (r.isNotEmpty) return r.take(25).toList();
    } catch (_) {}
    if (_native) {
      try {
        final r = _clean(
          _fromMaps(
            await _ch
                .invokeListMethod('related', {'id': t.id})
                .timeout(Timeouts.resolve),
          ),
        );
        if (r.isNotEmpty) return r.take(20).toList();
      } catch (_) {}
    }
    try {
      final video = await _yt.videos.get(t.id).timeout(_t);
      final rel = await _yt.videos.getRelatedVideos(video).timeout(_t);
      if (rel != null && rel.isNotEmpty) {
        return _clean(rel.where(_isMusicLike).map(_toTrack).toList())
            .take(15)
            .toList();
      }
    } catch (_) {}
    // Último recurso: más canciones del mismo artista.
    try {
      final r = await shelf(t.artist);
      return r.where((x) => x.id != t.id).take(15).toList();
    } catch (_) {
      return [];
    }
  }

  static const _ch = MethodChannel('sonora/platform');

  /// URL del mejor audio. Orden: extractor nativo de la plataforma
  /// (NewPipe en Android, yt-dlp en Windows) y luego youtube_explode
  /// probando cada cliente por separado.
  Future<AudioSource> audioUrl(
    String id, {
    AudioQuality quality = AudioQuality.high,
    bool skipNative = false,
  }) => _audioUrl(id, quality, skipNative: skipNative);

  /// Igual que [audioUrl], para guardar a disco sin desplazar de memoria lo
  /// que está sonando.
  Future<AudioSource> downloadUrl(String id, AudioQuality quality) =>
      _audioUrl(id, quality, background: true);

  Future<AudioSource> _audioUrl(
    String id,
    AudioQuality quality, {
    bool skipNative = false,
    bool background = false,
  }) async {
    if (kIsWeb) return AudioSource(_api.resolve('stream/$id'));
    final key = '$id:${quality.name}';
    final hit = _urlCache[key];
    AudioSource r;
    if (!skipNative &&
        hit != null &&
        AudioMath.urlStillValid(hit.$1.url, hit.$2)) {
      r = hit.$1;
    } else {
      r = await _freshUrl(id, quality, skipNative: skipNative);
    }
    if (AudioProxy.shouldProxy(r.url)) {
      return AudioSource(
        await AudioProxy.instance.wrap(
          r.url,
          r.headers,
          background: background,
          tag: skipNative ? null : key,
          renew: () async {
            final n = await _freshUrl(id, quality);
            return (n.url, n.headers);
          },
        ),
      );
    }
    return r;
  }

  /// Dirección nueva, sin mirar la guardada.
  Future<AudioSource> _freshUrl(
    String id,
    AudioQuality quality, {
    bool skipNative = false,
  }) async {
    final key = '$id:${quality.name}';
    _urlCache.remove(key);
    final sw = Stopwatch()..start();
    final AudioSource r;
    try {
      // Si ya se estaba pidiendo por adelantado, se espera ese pedido: antes
      // tocar la canción lo empezaba de nuevo desde cero.
      r = skipNative
          ? await _resolveAudio(id, quality: quality, skipNative: true)
          : await (_inflight[key] ??= resolveUrl(id, quality).whenComplete(() {
              _inflight.remove(key);
            }));
    } catch (e) {
      Diag.log('audio $id: sin URL (${sw.elapsedMilliseconds} ms): $e');
      noteBlock(e);
      rethrow;
    }
    Diag.log('audio $id: URL en ${sw.elapsedMilliseconds} ms ${r.url}');
    if (!skipNative) {
      _urlCache[key] = (r, DateTime.now());
      _blockedUntil = null;
      _blockStreak = 0;
    }
    return r;
  }

  // --- YouTube frena los pedidos («confirmá que no sos un bot») ---

  DateTime? _blockedUntil;
  int _blockStreak = 0;

  static bool isBlock(Object e) {
    final l = '$e'.toLowerCase();
    return l.contains('not a bot') || l.contains('anti-bot');
  }

  /// YouTube está frenando este equipo: solo se pide lo que va a sonar ya. Lo
  /// adelantado y lo que se guarda solo esperan.
  bool get blocked =>
      _blockedUntil != null && DateTime.now().isBefore(_blockedUntil!);

  @visibleForTesting
  void noteBlock(Object e) {
    if (!isBlock(e) || blocked) return;
    final wait = 45 << min(_blockStreak++, 3); // 45 s, 90 s, 3 min, 6 min
    _blockedUntil = DateTime.now().add(Duration(seconds: wait));
    Diag.log('YouTube frena los pedidos: $wait s sin adelantar canciones');
  }

  final Map<String, (AudioSource, DateTime)> _urlCache = {};
  final Map<String, Future<AudioSource>> _inflight = {};

  /// Pide la dirección a los extractores (se reemplaza en las pruebas).
  @visibleForTesting
  Future<AudioSource> resolveUrl(String id, AudioQuality quality) =>
      _resolveAudio(id, quality: quality, skipNative: false);
  DateTime? _explodeBlockedUntil;

  /// Cola de resolución anticipada (plan 2 · 05.24): hasta 2 a la vez, sin
  /// repetir lo que ya está en caché o en curso.
  final Set<String> _prefetching = {};
  final List<(String, AudioQuality)> _prefetchQueue = [];
  static const prefetchConcurrency = 2;

  /// Resuelve por adelantado la URL de las próximas canciones.
  void prefetch(String id, AudioQuality quality) {
    final key = '$id:${quality.name}';
    if (kIsWeb ||
        blocked ||
        _urlCache.containsKey(key) ||
        _prefetching.contains(key)) {
      return;
    }
    if (_prefetchQueue.any((e) => e.$1 == id && e.$2 == quality)) return;
    _prefetchQueue.add((id, quality));
    _pumpPrefetch();
  }

  void _pumpPrefetch() {
    while (_prefetching.length < prefetchConcurrency &&
        _prefetchQueue.isNotEmpty) {
      final (id, q) = _prefetchQueue.removeAt(0);
      final key = '$id:${q.name}';
      _prefetching.add(key);
      audioUrl(id, quality: q).then((_) {}, onError: (_) {}).whenComplete(() {
        _prefetching.remove(key);
        _pumpPrefetch();
      });
    }
  }

  /// Respaldo: otro equipo de la casa resuelve el audio (lo pone Connect).
  Future<AudioSource?> Function(String id, AudioQuality q)? helper;

  /// En la TV se pide primero al celular (plan 2 · 05.23): YouTube frena más
  /// a las TV. También se adelanta si el extractor propio falló 2 veces
  /// seguidas.
  bool preferHelper = false;
  int _nativeFailStreak = 0;

  bool get _helperFirst => preferHelper || _nativeFailStreak >= 2;

  /// Dirección directa de YouTube (sin el proxy local), para otro equipo.
  Future<AudioSource> rawAudioUrl(String id, AudioQuality quality) =>
      _resolveAudio(id, quality: quality, skipNative: false, useHelper: false);

  Future<AudioSource> _resolveAudio(
    String id, {
    required AudioQuality quality,
    required bool skipNative,
    bool useHelper = true,
  }) async {
    if (testResolver case final fake?) return fake(id, quality);
    final errors = <String>[];
    final sw = Stopwatch()..start();
    if (useHelper && !skipNative && isAndroid && _helperFirst) {
      final h = helper;
      if (h != null) {
        try {
          final a = await h(id, quality).timeout(Timeouts.helper);
          if (a != null) {
            _record('celular', true, sw.elapsedMilliseconds);
            return a;
          }
        } catch (e) {
          errors.add('Celular: $e');
        }
      }
    }
    if (skipNative) {
    } else if (isAndroid) {
      try {
        final r = await _ch
            .invokeMapMethod<String, String>('audioUrl', {
              'id': id,
              'quality': quality.name,
              // Por adelantado no se insiste: ya habrá otra ocasión.
              'patient': !_prefetching.contains('$id:${quality.name}'),
            })
            .timeout(Timeouts.resolve);
        _record('newpipe', true, sw.elapsedMilliseconds);
        _nativeFailStreak = 0;
        return AudioSource(Uri.parse(r!['url']!), {'User-Agent': r['ua']!});
      } catch (e) {
        _record('newpipe', false, 0);
        _nativeFailStreak++;
        errors.add('NewPipe: $e');
        // Si ya se probó primero el celular, no repetir.
        final h = useHelper && !_helperFirst ? helper : null;
        if (h != null) {
          try {
            final a = await h(id, quality).timeout(Timeouts.resolve);
            if (a != null) {
              _record('celular', true, sw.elapsedMilliseconds);
              return a;
            }
          } catch (e) {
            errors.add('Celular: $e');
          }
        }
      }
    } else if (isWindows) {
      try {
        // La primera vez baja yt-dlp y deno (~60 MB): esa espera va aparte.
        await YtDlp.ready().timeout(const Duration(minutes: 5));
        final u = Uri.parse(await YtDlp.audioUrl(id, quality));
        _record('ytdlp', true, sw.elapsedMilliseconds);
        return AudioSource(u);
      } catch (e) {
        _record('ytdlp', false, 0);
        errors.add('$e');
      }
    }
    // Si YouTube ya pidió "confirmar que no eres un bot", no insistir con
    // youtube_explode por 20 min: ahorra ~6 s por canción al recuperar.
    final blocked = _explodeBlockedUntil;
    if (blocked != null && DateTime.now().isBefore(blocked)) {
      throw Exception(
        errors.isEmpty
            ? 'Respaldo bloqueado por YouTube (anti-bot)'
            : errors.first,
      );
    }
    for (final e in _rankedClients()) {
      final client = e.value;
      final t0 = sw.elapsedMilliseconds;
      try {
        final manifest = await _yt.videos.streamsClient
            .getManifest(id, ytClients: [client], requireWatchPage: false)
            .timeout(const Duration(seconds: 6));
        final audio = manifest.audioOnly;
        if (audio.isNotEmpty) {
          final sorted = audio.toList()
            ..sort(
              (a, b) =>
                  b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond),
            );
          final pick = switch (quality) {
            AudioQuality.high => sorted.first,
            AudioQuality.low => sorted.last,
            AudioQuality.normal => sorted.firstWhere(
              (s) => s.bitrate.bitsPerSecond <= 140000,
              orElse: () => sorted.last,
            ),
          };
          _record('explode:${e.key}', true, sw.elapsedMilliseconds - t0);
          return AudioSource(pick.url);
        }
        _record('explode:${e.key}', false, 0);
      } catch (err) {
        _record('explode:${e.key}', false, 0);
        final e2 = err;
        errors.add('$e2');
        if ('$e2'.contains('not a bot')) {
          _explodeBlockedUntil = DateTime.now().add(
            const Duration(minutes: 20),
          );
          Diag.log('youtube_explode bloqueado (anti-bot): se omite por 20 min');
          break;
        }
      }
    }
    throw Exception(errors.isEmpty ? 'Sin audio para $id' : errors.first);
  }

  /// Álbumes de YouTube Music (no disponible en la versión web).
  bool get albumsSupported => !kIsWeb;

  Future<List<Album>> albums(String query) async {
    if (!albumsSupported) return const [];
    return _ytm.searchAlbums(query).timeout(_t);
  }

  /// Artistas de YouTube Music (no en la versión web).
  bool get artistsSupported => !kIsWeb;
  final Map<String, ArtistData> _artistCache = {};
  final Map<String, List<ArtistInfo>> _artistSearchCache = {};

  Future<List<ArtistInfo>> searchArtists(String query) async {
    if (!artistsSupported) return const [];
    final k = query.trim().toLowerCase();
    final hit = _artistSearchCache[k];
    if (hit != null) return hit;
    final r = await _ytm.searchArtists(query).timeout(_t);
    _artistSearchCache[k] = r;
    return r;
  }

  Future<ArtistData> artist(String browseId) async {
    final hit = _artistCache[browseId];
    if (hit != null) return hit;
    final r = await _ytm.artist(browseId).timeout(Timeouts.resolve);
    _artistCache[browseId] = r;
    return r;
  }

  Future<List<Track>> playlistSongs(String browseId, String artist) =>
      _ytm.playlistSongs(browseId, artist).timeout(Timeouts.resolve);

  /// Autocompletado mientras se escribe; vacío si no hay o falla.
  Future<List<String>> suggestions(String input) async {
    if (kIsWeb || input.trim().isEmpty) return const [];
    try {
      return await _ytm.suggestions(input).timeout(const Duration(seconds: 4));
    } catch (_) {
      return const [];
    }
  }

  /// Momentos y géneros curados por YouTube Music.
  Future<List<MoodCategory>> moods() => _ytm.moods().timeout(Timeouts.resolve);

  Future<List<MoodPlaylist>> moodPlaylists(String params) =>
      _ytm.moodPlaylists(params).timeout(Timeouts.resolve);

  /// Letra de YouTube Music (null si la canción no tiene).
  Future<String?> lyrics(Track t) async => kIsWeb || !t.isSong
      ? null
      : await _ytm.lyrics(t.id).timeout(Timeouts.resolve);

  Future<(String, List<Track>)> ytPlaylist(String listId) =>
      _ytm.playlist(listId).timeout(Timeouts.resolve);

  Future<(Album, List<Track>)> album(String browseId) =>
      _ytm.album(browseId).timeout(Timeouts.resolve);

  /// Volumen relativo según YouTube (para normalizar). Null si no hay dato.
  Future<double?> loudness(String id) async {
    if (kIsWeb) return null;
    try {
      return await _ytm.loudness(id).timeout(const Duration(seconds: 5));
    } catch (_) {
      return null;
    }
  }

  /// Capítulos del video (marcas de tiempo de la descripción).
  Future<List<Chapter>> chapters(Track t) async {
    if (t.isPodcast) return PodcastService.chapters(t);
    if (kIsWeb || !t.isSong) return const [];
    try {
      final d = await _ytm.description(t.id).timeout(Timeouts.resolve);
      return parseChapters(d, duration: t.duration);
    } catch (_) {
      return const [];
    }
  }

  /// Id de YouTube de un enlace de YouTube / YouTube Music / youtu.be.
  static String? videoIdFromLink(Uri u) {
    final host = u.host.toLowerCase();
    String? id;
    if (host.endsWith('youtu.be')) {
      id = u.pathSegments.firstOrNull;
    } else if (host.endsWith('youtube.com')) {
      id =
          u.queryParameters['v'] ??
          (u.pathSegments.length >= 2 &&
                  (u.pathSegments[0] == 'shorts' ||
                      u.pathSegments[0] == 'embed')
              ? u.pathSegments[1]
              : null);
    }
    if (id == null || !RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id)) return null;
    return id;
  }

  /// Canción a partir de su id (título y artista desde YouTube Music).
  Future<Track> trackById(String id) async {
    try {
      final t = await _ytm.track(id).timeout(Timeouts.search);
      if (t != null) return t;
    } catch (_) {}
    try {
      final v = await _yt.videos.get(id).timeout(Timeouts.search);
      return _toTrack(v);
    } catch (_) {}
    return Track(id: id, title: 'Canción compartida', artist: '');
  }

  /// Olvida la URL guardada (p. ej. si el reproductor la rechazó).
  void forgetUrl(String id) =>
      _urlCache.removeWhere((k, _) => k.startsWith('$id:'));

  void dispose() {
    _yt.close();
    _ytm.dispose();
  }
}
