import 'dart:async';
import 'dart:math';

import '../audio_math.dart';
import '../diag.dart';
import '../listenbrainz.dart';
import '../models.dart';
import '../player_controller.dart';
import 'cast_discovery.dart';
import 'cast_protocol.dart';
import 'cast_server.dart';

/// Un Chromecast manejado como cualquier otro equipo de Connect. La diferencia
/// es que allí no hay un Sonora: la cola, el pase de canción, el historial y
/// el audio los pone este equipo.
class CastLink implements RemoteLink {
  CastLink._(this.device, this.player, this._ch, this._server) {
    _watch(_ch);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  final CastDevice device;
  final PlayerController player;
  CastChannel _ch;
  final CastServer _server;
  late final Timer _tick;

  /// Conecta y abre el receptor de Google en la TV.
  static Future<CastLink> open(CastDevice d, PlayerController player) async {
    final ch = await CastChannel.open(d.host, d.port);
    CastServer? server;
    try {
      server = await CastServer.start();
      final link = CastLink._(d, player, ch, server);
      try {
        await link._launch();
      } catch (_) {
        await link.close();
        rethrow;
      }
      return link;
    } catch (_) {
      await ch.close();
      rethrow;
    }
  }

  @override
  String get name => device.name;

  // ---------- Estado ----------

  String? _session; // sesión del receptor en la TV
  String? _transport; // a quién se le habla de la música
  int? _media; // canción cargada allí
  String? _url;
  Completer<void>? _ready;

  List<Track> _queue = [];
  int _index = -1;
  bool _queueChanged = false;
  bool _want = false;
  bool _loading = false;
  bool _buffering = false;
  bool _gone = false;

  /// Ya no sirve (la TV se apagó o se soltó a propósito).
  bool get isClosed => _gone;
  Duration _pos = Duration.zero;
  final _since = Stopwatch();
  Duration _dur = Duration.zero;
  double _vol = 100;
  bool _muted = false;
  bool _shuffle = false;
  LoopMode _repeat = LoopMode.off;
  String? _error;
  int _token = 0;
  int _tries = 0;
  int _failStreak = 0;
  DateTime? _lastPrev;
  DateTime? _volumeAt;

  Track? get _current =>
      _index >= 0 && _index < _queue.length ? _queue[_index] : null;
  bool get _hasNext => _index < _queue.length - 1;
  bool get _sounding => _media != null && _want && !_loading && !_buffering;

  Duration get _now {
    final p = _pos + (_sounding ? _since.elapsed : Duration.zero);
    return _dur > Duration.zero && p > _dur ? _dur : p;
  }

  void _setPos(Duration p) {
    _pos = p;
    _since
      ..reset()
      ..start();
  }

  void _emit() {
    if (_gone || player.remote != this) return;
    final q = _queueChanged;
    _queueChanged = false;
    player.applyRemoteState({
      if (q) 'queue': [for (final t in _queue) t.toJson()],
      'index': _index,
      // Mientras carga la siguiente sigue «sonando»: si no, Android soltaba
      // la app en segundo plano y la música se cortaba entre canciones.
      'playing': _want,
      'loading': _loading || _buffering,
      'pos': _now.inMilliseconds,
      'dur': _dur.inMilliseconds,
      'vol': _muted ? 0.0 : _vol,
      'shuffle': _shuffle,
      'repeat': _repeat.index,
      'error': _error,
    });
  }

  /// El reproductor ya muestra este equipo: recibe el volumen real de la TV.
  void attached() {
    if (_queue.isEmpty) {
      _shuffle = player.shuffle;
      _repeat = player.repeat;
      _queue = [...player.queue];
      _index = player.index;
    }
    _emit();
  }

  // ---------- Conexión ----------

  void _watch(CastChannel ch) {
    ch.messages.listen(_onMessage);
    ch.closed.then((_) {
      if (!_gone && ch == _ch) _reconnect();
    });
  }

  Future<void> _launch() async {
    final ready = _ready = Completer<void>();
    // Sin receptor propio en 25 s (TV apagada que no enciende) se abandona.
    final failed = _ch
        .request(CastNs.receiver, kPlatformReceiver, {
          'type': 'LAUNCH',
          'appId': kDefaultReceiver,
        }, timeout: const Duration(seconds: 25))
        .then((m) {
          if (m['type'] == 'LAUNCH_ERROR' && !ready.isCompleted) {
            ready.completeError(
              Exception('${device.name} no pudo abrir el reproductor'),
            );
          }
        }, onError: (Object _) {});
    unawaited(failed);
    await Future.any([
      ready.future,
      _ch.closed.then((_) => throw Exception('${device.name} cortó')),
    ]).timeout(
      const Duration(seconds: 25),
      onTimeout: () => throw Exception('${device.name} no respondió'),
    );
  }

  /// Wi-Fi inestable: la TV sigue sonando sola, se vuelve a tomar el control.
  Future<void> _reconnect() async {
    Diag.log('Cast: se cortó la conexión con $name');
    for (var i = 0; i < 4; i++) {
      await Future<void>.delayed(Duration(seconds: 1 << i));
      if (_gone) return;
      final CastChannel ch;
      try {
        ch = await CastChannel.open(device.host, device.port);
      } catch (_) {
        continue;
      }
      if (_gone) return unawaited(ch.close());
      _ch = ch;
      _watch(ch);
      try {
        final st = await ch.request(CastNs.receiver, kPlatformReceiver, {
          'type': 'GET_STATUS',
        });
        if (_gone) return;
        if (!_isOurs(st)) return _release('se cerró el reproductor');
        ch.connect(_transport!);
        Diag.log('Cast: reconectado con $name');
        // Lo que se estaba cargando se perdió con la conexión.
        if (_loading) {
          unawaited(_start(_index, _pos, _want, retry: true));
        } else {
          _askMedia();
        }
        return;
      } catch (_) {
        // Se volvió a cortar: lo retoma el aviso de cierre de este canal.
        if (ch.isOpen) await ch.close();
        return;
      }
    }
    _release('se perdió la conexión');
  }

  bool _isOurs(Map<String, dynamic> st) => _apps(st)
      .any((a) => a['sessionId'] == _session && a['transportId'] == _transport);

  static Iterable<Map<String, dynamic>> _apps(Map<String, dynamic> m) {
    final s = m['status'];
    final l = s is Map ? s['applications'] : null;
    return l is List ? l.whereType<Map<String, dynamic>>() : const [];
  }

  /// La TV pasó a otra cosa (apagada, otra app, otra persona): la música
  /// queda aquí, en pausa y en el mismo segundo.
  void _release(String why) {
    if (_gone) return;
    Diag.log('Cast: $name, $why');
    _want = false;
    _setPos(_now);
    _emit();
    _session = null;
    if (player.remote == this) {
      player.notify('Se dejó de enviar a $name: $why');
      unawaited(player.detachRemote(resumeHere: false));
    } else {
      unawaited(close());
    }
  }

  @override
  Future<void> close() async {
    if (_gone) return;
    _gone = true;
    _token++;
    _tick.cancel();
    final s = _session;
    if (s != null && _ch.isOpen) {
      try {
        await _ch.request(CastNs.receiver, kPlatformReceiver, {
          'type': 'STOP',
          'sessionId': s,
        }, timeout: const Duration(seconds: 2));
      } catch (_) {}
    }
    await _ch.close();
    await _server.close();
  }

  // ---------- Lo que dice la TV ----------

  void _onMessage(CastMessage m) {
    if (_gone) return;
    final j = m.json;
    switch ((m.namespace, j['type'])) {
      case (CastNs.receiver, 'RECEIVER_STATUS'):
        _onReceiver(j);
      case (CastNs.media, 'MEDIA_STATUS'):
        final l = j['status'];
        if (m.source != _transport || l is! List) return;
        for (final s in l.whereType<Map<String, dynamic>>()) {
          _onMedia(s);
        }
      case (CastNs.connection, 'CLOSE'):
        if (_ready?.isCompleted == true && m.source == _transport) {
          _release('se cerró el reproductor');
        }
    }
  }

  void _onReceiver(Map<String, dynamic> j) {
    final st = j['status'];
    if (st is! Map) return;
    final v = st['volume'];
    if (v is Map) {
      // Mientras se mueve la barra, los avisos atrasados la harían saltar.
      final moving =
          _volumeAt != null &&
          DateTime.now().difference(_volumeAt!) < const Duration(seconds: 1);
      if (v['level'] case final num l when !moving) _vol = l * 100.0;
      if (v['muted'] case final bool b) _muted = b;
    }
    // (Antes de la primera canción puede reabrirse con otra sesión.)
    if (_session == null || (_token == 0 && !_isOurs(j))) {
      for (final a in _apps(j)) {
        if (a['appId'] != kDefaultReceiver || a['transportId'] is! String) {
          continue;
        }
        _session = '${a['sessionId']}';
        _transport = a['transportId'] as String;
        _ch.connect(_transport!);
        if (_ready?.isCompleted == false) _ready!.complete();
      }
    } else if (!_isOurs(j)) {
      return _release('se abrió otra cosa allí');
    }
    _emit();
  }

  void _onMedia(Map<String, dynamic> s) {
    final id = s['mediaSessionId'];
    final media = s['media'];
    // Los avisos de la canción anterior pueden llegar tarde: no cuentan.
    if (media is Map && media['contentId'] != null) {
      if (media['contentId'] != _url) return;
      if (_loading && _media == null && s['idleReason'] == null) {
        _media = id as int?;
      }
    }
    if (_media == null || id != _media) return;
    final had = _sounding;
    if (media is Map) {
      if (media['duration'] case final num d when d.isFinite && d > 0) {
        _dur = Duration(milliseconds: (d * 1000).round());
      }
    }
    final before = _now;
    final state = s['playerState'];
    if (state != 'IDLE') {
      if (s['currentTime'] case final num t) {
        _setPos(Duration(milliseconds: (t * 1000).round()));
      } else if (had) {
        _setPos(before);
      }
    }
    switch (state) {
      case 'PLAYING':
        if (_loading && !_want) {
          // Se pidió pausa mientras cargaba.
          _mediaCmd('PAUSE');
        } else {
          _want = true;
        }
        _loading = _buffering = false;
        _error = null;
        _failStreak = 0;
      case 'PAUSED':
        // Pausada desde el control de la TV (o desde aquí).
        if (_loading && _want) {
          _mediaCmd('PLAY');
        } else {
          _want = false;
        }
        _loading = _buffering = false;
      case 'BUFFERING' || 'LOADING':
        _buffering = true;
      // Recién aceptada: todavía no empezó a bajarla.
      case 'IDLE' when s['idleReason'] == null && _loading:
        break;
      case 'IDLE':
        _pos = before;
        _media = null;
        switch (s['idleReason']) {
          case 'FINISHED':
            // Un corte de la red también «termina» la canción.
            if (_dur > Duration.zero &&
                _dur - before > const Duration(seconds: 15) &&
                _current?.isRadio == false) {
              _fail('fin prematuro');
            } else {
              unawaited(_advance());
            }
            return;
          case 'ERROR':
            _fail('la TV no pudo reproducir');
            return;
          case 'INTERRUPTED':
            return _release('otra persona puso música allí');
          default:
            _want = _loading = _buffering = false;
        }
    }
    _emit();
  }

  // ---------- Reproducción ----------

  Future<void> _start(
    int i,
    Duration at,
    bool play, {
    bool retry = false,
  }) async {
    if (i < 0 || i >= _queue.length) return;
    final token = ++_token;
    final t = _queue[i];
    final lib = player.library;
    if (t.isPodcast && at == Duration.zero && !retry) {
      at = Duration(seconds: lib.podcastPosition(t.id));
    }
    _index = i;
    _want = play;
    _media = null;
    _url = null;
    _loading = true;
    _buffering = false;
    _error = null;
    _setPos(at);
    if (!retry) {
      _tries = 0;
      _dur = t.duration;
      if (t.isSong) {
        lib.addToHistory(t);
        _scrobble(t, token);
      }
    }
    _emit();
    if (!t.isRadio) lib.saveSession(_queue, i, at.inSeconds);
    bool stale() => _gone || token != _token;
    try {
      final (url, mime) = await _address(t);
      if (stale()) return;
      _url = url;
      final r = await _ch.request(CastNs.media, _transport!, {
        'type': 'LOAD',
        'sessionId': _session,
        'autoplay': _want,
        'currentTime': at.inMilliseconds / 1000,
        'media': {
          'contentId': url,
          'contentType': mime,
          'streamType': t.isRadio ? 'LIVE' : 'BUFFERED',
          if (t.durationSec > 0) 'duration': t.durationSec,
          'metadata': {
            'metadataType': 3,
            'title': t.title,
            'artist': t.artist,
            'images': [
              {'url': t.art == null ? t.thumb : t.thumbFor(720)},
            ],
          },
        },
      }, timeout: const Duration(seconds: 30));
      if (stale()) return;
      if (r['type'] != 'MEDIA_STATUS') {
        return _fail('la TV no aceptó la canción (${r['type']})');
      }
      if (_index + 1 < _queue.length) {
        final n = _queue[_index + 1];
        if (n.isSong && player.downloads.localPath(n.id) == null) {
          player.source.prefetch(n.id, player.settings.playQuality);
        }
      }
    } catch (e) {
      // Sin conexión con la TV: al reconectar se vuelve a cargar.
      if (stale() || !_ch.isOpen) return;
      _fail('$e');
    }
  }

  /// Dirección que va a abrir la TV y su formato.
  Future<(String, String)> _address(Track t) async {
    final direct = t.url;
    if (direct != null) {
      final path = Uri.tryParse(direct)?.path.toLowerCase() ?? '';
      return (
        direct,
        path.endsWith('.m3u8')
            ? 'application/x-mpegurl'
            : path.endsWith('.m4a')
            ? 'audio/mp4'
            : path.endsWith('.aac')
            ? 'audio/aac'
            : path.endsWith('.ogg') || path.endsWith('.opus')
            ? 'audio/ogg'
            : 'audio/mpeg',
      );
    }
    final host = _ch.localAddress;
    final local = _tries == 0 ? player.downloads.localPath(t.id) : null;
    if (local != null) return _server.file(host, local);
    final src = await player.source.audioUrl(
      t.id,
      quality: player.settings.playQuality,
      skipNative: _tries >= 2,
    );
    return _server.remote(host, src.url, src.headers);
  }

  void _fail(String why) {
    if (_gone) return;
    final t = _current;
    Diag.log('Cast: «${t?.title}» intento ${_tries + 1}: $why');
    // La TV nunca llegó a pedir el audio: otra canción tampoco va a andar.
    final unreachable = t?.url == null && _server.hits == 0 && _url != null;
    if (++_tries <= (unreachable ? 1 : 2)) {
      unawaited(_start(_index, _now, _want, retry: true));
      return;
    }
    _token++;
    _media = null;
    if (!unreachable && ++_failStreak < 3 && _hasNext && _want) {
      player.notify(
        '«${PlayerController.short(t?.title)}» no sonó en $name. Pasamos a la siguiente.',
      );
      unawaited(_start(_index + 1, Duration.zero, true));
      return;
    }
    _failStreak = 0;
    _want = _loading = _buffering = false;
    _error = unreachable
        ? '$name no llega a este equipo. Revisá que estén en la misma Wi-Fi '
              'y que el firewall deje pasar a Sonora'
        : 'No se pudo reproducir en $name';
    player.notify(_error!);
    _emit();
  }

  /// Terminó la canción, o se pidió la siguiente ([asked]).
  Future<void> _advance({bool asked = false}) async {
    if (!asked && player.sleepAfterTrack) {
      player.sleepAfterTrack = false;
      _want = false;
      return _emit();
    }
    if (!asked && _repeat == LoopMode.one) {
      return _start(_index, Duration.zero, true);
    }
    if (_hasNext) return _start(_index + 1, Duration.zero, true);
    if (_repeat == LoopMode.all && _queue.isNotEmpty) {
      return _start(0, Duration.zero, true);
    }
    final t = _current;
    if (player.autoRadio && t != null && t.isSong) {
      final token = ++_token;
      _loading = _want = true;
      _emit();
      List<Track> more;
      try {
        more = await player.source.related(t);
      } catch (_) {
        more = const [];
      }
      if (_gone || token != _token) return;
      final fresh = [
        for (final m in more)
          if (!_queue.contains(m) && !player.library.isBlocked(m)) m,
      ];
      if (fresh.isNotEmpty) {
        _queue.addAll(fresh);
        _queueChanged = true;
        return _start(_index + 1, Duration.zero, _want);
      }
    }
    _want = _loading = false;
    _emit();
  }

  void _scrobble(Track t, int token) {
    final key = player.settings.listenBrainzToken;
    if (key.isEmpty) return;
    final started = DateTime.now();
    final wait = t.durationSec > 0 && t.durationSec < 60
        ? t.durationSec ~/ 2
        : 30;
    Timer(Duration(seconds: wait), () {
      if (!_gone && token == _token) ListenBrainz.submit(key, t, started);
    });
  }

  int _ticks = 0;
  void _onTick() {
    final t = _current;
    if (_gone || t == null || !_sounding) return;
    final lib = player.library..addListen(1);
    if (++_ticks % 10 == 0) {
      final p = _now.inSeconds;
      if (!t.isRadio) lib.saveSession(_queue, _index, p);
      if (t.isPodcast) lib.savePodcastPosition(t.id, p, _dur.inSeconds);
      _askMedia();
    }
    _emit();
  }

  void _askMedia() {
    final t = _transport, id = _media;
    if (t == null || !_ch.isOpen) return;
    unawaited(
      _ch.request(CastNs.media, t, {'type': 'GET_STATUS'}).then((m) {
        // Nada cargado: la canción terminó mientras no había conexión.
        final l = m['status'];
        if (l is List && l.isEmpty && id != null && id == _media && !_gone) {
          _media = null;
          if (_want) unawaited(_advance());
        }
      }, onError: (Object _) {}),
    );
  }

  void _mediaCmd(String type, [Map<String, Object?> extra = const {}]) {
    final id = _media, t = _transport;
    if (id == null || t == null) return;
    unawaited(
      _ch
          .request(CastNs.media, t, {
            'type': type,
            'mediaSessionId': id,
            ...extra,
          })
          .then((_) {}, onError: (Object _) {}),
    );
  }

  // ---------- Lo que pide la persona ----------

  @override
  void send(Map<String, dynamic> msg) {
    if (_gone) return;
    switch (msg['t']) {
      case 'load':
        _queue = _tracks(msg['queue']);
        _shuffle = player.shuffle;
        _repeat = player.repeat;
        unawaited(
          _start(
            msg['index'] as int,
            Duration(milliseconds: msg['pos'] as int),
            msg['play'] as bool,
          ),
        );
      case 'queue':
        final cur = _current;
        _queue = _tracks(msg['queue']);
        _index = msg['index'] as int;
        if (_current != cur) {
          unawaited(_start(_index, Duration.zero, _want || cur == null));
        }
      case 'cmd':
        _command(msg['c'] as String, msg['v']);
    }
  }

  static List<Track> _tracks(Object? raw) => [
    for (final e in raw as List) Track.fromJson(e as Map<String, dynamic>),
  ];

  void _command(String c, Object? v) {
    switch (c) {
      case 'toggle':
        _command(_want ? 'pause' : 'play', null);
      case 'play':
        if (_want) return;
        if (_media == null && !_loading) {
          // Terminó la cola o había fallado: se carga de nuevo.
          final ended = _dur > Duration.zero && _now >= _dur;
          unawaited(_start(_index, ended ? Duration.zero : _pos, true));
          return;
        }
        _setPos(_pos);
        _want = true;
        _mediaCmd('PLAY');
      case 'pause':
        _setPos(_now);
        _want = false;
        _mediaCmd('PAUSE');
      case 'next':
        if (_now < const Duration(seconds: 30) &&
            _dur > const Duration(minutes: 1) &&
            _current?.isSong == true &&
            _error == null) {
          player.library.addSkip();
        }
        unawaited(_advance(asked: true));
        return;
      case 'prev':
        final now = DateTime.now();
        final twice =
            _lastPrev != null &&
            now.difference(_lastPrev!) < const Duration(seconds: 2);
        _lastPrev = now;
        final to = AudioMath.previousTarget(
          position: _now,
          chapters: [for (final c in player.chapters) c.start],
          hasPrevious: _index > 0,
          doublePress: twice,
        );
        if (to == null) {
          unawaited(_start(_index - 1, Duration.zero, true));
          return;
        }
        _command('seek', to.inMilliseconds);
      case 'seek':
        _setPos(Duration(milliseconds: (v as num).toInt()));
        if (_loading) {
          unawaited(_start(_index, _pos, _want, retry: true));
          return;
        }
        _mediaCmd('SEEK', {'currentTime': _pos.inMilliseconds / 1000});
      case 'jump':
        unawaited(_start((v as num).toInt(), Duration.zero, true));
        return;
      case 'volume':
        _vol = (v as num).toDouble();
        _muted = false;
        _volumeAt = DateTime.now();
        for (final vol in [
          {'level': _vol / 100},
          {'muted': false},
        ]) {
          unawaited(
            _ch
                .request(CastNs.receiver, kPlatformReceiver, {
                  'type': 'SET_VOLUME',
                  'volume': vol,
                })
                .then((_) {}, onError: (Object _) {}),
          );
        }
      case 'shuffle':
        _shuffle = !_shuffle;
        if (_shuffle && _queue.length > 1 && _index >= 0) {
          final first = _queue.removeAt(_index);
          _queue
            ..shuffle(Random())
            ..insert(0, first);
          _index = 0;
          _queueChanged = true;
        }
      case 'repeat':
        _repeat = LoopMode.values[(_repeat.index + 1) % LoopMode.values.length];
    }
    _emit();
  }
}
