import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart'
    show Media, NativePlayer, Player, PlayerConfiguration;

import 'chapters.dart';
import 'downloads.dart';
import 'library.dart';
import 'models.dart';
import 'net_retry.dart';
import 'music_source.dart';
import 'audio_cache.dart';
import 'audio_math.dart';
import 'audio_proxy.dart';
import 'audio_tail.dart';
import 'auto_eq.dart';
import 'diag.dart';
import 'engine.dart';
import 'metrics.dart';
import 'net_status.dart';
import 'player_phase.dart';
import 'power.dart';
import 'haptics.dart';
import 'image_cache.dart';
import 'listenbrainz.dart';
import 'platform.dart';
import 'settings.dart';

enum LoopMode { off, all, one }

/// Conexión con otro dispositivo que reproduce en nuestro lugar.
abstract class RemoteLink {
  String get name;
  void send(Map<String, dynamic> msg);
  Future<void> close();
}

class PlayerController extends ChangeNotifier {
  /// Mide desde tocar una canción hasta que suena (plan 2 · 05.25).
  final _startWatch = Stopwatch();

  PlayerController(
    this.source,
    this.library,
    this.settings,
    this.downloads, {
    this.engine,
    this.cache,
  }) {
    AudioProxy.instance.onComplete = _onAudioComplete;
    Diag.log('motor de audio: ${_player.name}');
    settings
      ..addListener(_applyFilters)
      ..addListener(_engineChosen);
    library.addListener(_maybeRestore);
    _maybeRestore();
    _subs.addAll([
      _player.stream.playing.listen((v) {
        // Mientras se busca la URL de la nueva, el motor aún tiene la
        // canción anterior: sus eventos no cuentan.
        if (isRemote || !_opened) return;
        if (v && _startWatch.isRunning) {
          _startWatch.stop();
          // Más de 1 min = hubo pausa o espera del usuario: no cuenta.
          if (_startWatch.elapsed < const Duration(minutes: 1)) {
            QualityMetrics.recordStart(_startWatch.elapsed);
          }
        }
        playing = v || _tailPlaying;
        if (phase == PlayerPhase.playing || phase == PlayerPhase.paused) {
          _go(playing ? PlayerPhase.playing : PlayerPhase.paused);
        }
        notifyListeners();
      }),
      _player.stream.position.listen((v) {
        if (isRemote || !_opened) return;
        // Sonó de verdad: la racha de fallos se corta.
        if (v > _resumeAt + const Duration(seconds: 3)) {
          _failStreak = 0;
          _offlineTries = 0;
          _engineRescued();
        }
        // Tiempo escuchado (solo avances normales mientras suena).
        final d = v.inSeconds - position.inSeconds;
        if (playing && d == 1 && current != null) {
          library.addListen(1);
        }
        position = v;
        _updateFade(v);
        _checkHandoff(v);
        _checkSilence(v);
        _checkIdle();
        // Guardar por dónde va el episodio de podcast (cada ~10 s).
        final c = current;
        if (c != null &&
            !c.isRadio &&
            (v.inSeconds - _lastSessionSave).abs() >= 10) {
          _lastSessionSave = v.inSeconds;
          library.saveSession(queue, index, v.inSeconds);
        }
        if (c != null &&
            c.isPodcast &&
            (v.inSeconds - _lastPodSave).abs() >= 10) {
          _lastPodSave = v.inSeconds;
          library.savePodcastPosition(c.id, v.inSeconds, duration.inSeconds);
        }
        _tick();
      }),
      _player.stream.duration.listen((v) {
        if (isRemote || !_opened) return;
        if (v > Duration.zero) {
          duration = v;
          _realDur = v;
        }
        notifyListeners();
      }),
      _player.stream.buffering.listen((v) {
        if (isRemote) return;
        buffering = v;
        notifyListeners();
      }),
      _player.stream.buffer.listen((v) {
        if (!isRemote && _opened) _engineBuffer = v;
      }),
      _player.stream.completed.listen((done) {
        // Durante una recuperación el reproductor "termina" el audio viejo:
        // no es el final de la canción.
        if (!done || isRemote || !_opened || _recovering || loading) return;
        // Ya se dio por terminada en el silencio del final.
        if (_endedToken == _loadToken) return;
        if (_premature()) {
          _resumeAfterDrop('fin prematuro');
          return;
        }
        if (_drops >= AudioMath.maxDrops) {
          _notice(
            '«${short(current?.title)}» se cortó varias veces. Pasamos a la siguiente.',
          );
        }
        _onCompleted();
      }),
      _player.stream.error.listen((e) {
        if (isRemote) return;
        // Si un filtro de audio no es compatible, se desactivan los efectos
        // y se reintenta la canción en vez de quedarse sin sonido.
        if (e.toLowerCase().contains('filter') && !_fxFailed) {
          _fxFailed = true;
          _recoverFromFilterError();
          return;
        }
        // Fallo al abrir el stream (URL rechazada, caducada, etc.).
        Diag.log('${_player.name}: $e');
        if (index < 0 || !_opened) return;
        // Ya estaba sonando: es un corte, se retoma donde iba (no se salta).
        if (!loading && _premature()) {
          _resumeAfterDrop('error: $e');
        } else if (!_recovering) {
          _onLoadFailure(e, _loadToken);
        }
      }),
    ]);
  }

  final MusicSource source;
  final Library library;
  final Settings settings;
  final Downloads downloads;

  /// Canciones ya escuchadas, guardadas en el equipo (05.41).
  final AudioCache? cache;

  /// Archivo de [id]: descargado, o de la caché si está con la calidad que
  /// toca ([any]: con la que sea).
  String? _savedPath(String id, {bool any = false}) =>
      downloads.localPath(id) ??
      cache?.pathOf(id, settings.playQuality, any: any);

  /// Lo abierto es un archivo descargado.
  bool _localFile = false;
  String? _appliedFilters;
  Timer? _sleepTimer;
  DateTime? sleepAt;
  bool sleepAfterTrack = false;

  /// Motor de audio: mpv (siempre) o ExoPlayer (Android, opcional).
  /// Motor inyectado (pruebas: plan 2 · 08.23).
  final AudioEngine? engine;

  late final AudioEngine _player =
      engine ?? AudioEngine.create(first: settings.startEngine);

  /// Los dos motores de Android; null donde hay uno solo.
  EngineSwitch? get _engines => switch (_player) {
    final EngineSwitch s => s,
    _ => null,
  };

  /// Motor en uso, para Ajustes y el registro técnico.
  String get engineName => _player.name;
  final List<StreamSubscription> _subs = [];

  final List<Track> queue = [];
  int index = -1;
  bool playing = false;
  bool buffering = false;

  /// En qué anda el reproductor (plan 2 · 05.39).
  final machine = PlayerMachine();
  PlayerPhase get phase => machine.phase;
  void _go(PlayerPhase p) => machine.go(p);

  bool _remoteLoading = false;
  bool get loading => isRemote ? _remoteLoading : phase.isLoading;

  @visibleForTesting
  set loading(bool v) => _go(v ? PlayerPhase.loading : PlayerPhase.playing);

  bool shuffle = false;
  bool autoRadio = true;
  LoopMode repeat = LoopMode.off;
  Duration position = Duration.zero;

  /// Sube con cada cambio que no es el simple avance de la canción. Las
  /// pantallas miran esto (`watchPlayer`) para no redibujarse varias veces por
  /// segundo mientras suena (plan 2 · 04.25).
  int changes = 0;

  @override
  void notifyListeners() {
    // Un reloj o un pedido que termina después de cerrar no rompe nada.
    if (_disposed) return;
    changes++;
    super.notifyListeners();
  }

  bool _disposed = false;

  /// Solo avanzó la posición: avisa a la barra de progreso y a la letra.
  void _tick() {
    if (!_disposed) super.notifyListeners();
  }

  Duration duration = Duration.zero;
  double volume = 100;
  String? error;
  int _loadToken = 0;

  /// El motor ya tiene la canción actual (falso mientras se resuelve la URL).
  bool _opened = false;

  /// Lo último que pidió la persona: que suene (true) o pausa (false). Una
  /// pausa mientras carga se respeta al terminar de cargar.
  bool _intent = false;
  bool get wantsPlay => _intent;

  /// Entre canción y canción (radio, espera tras un fallo).
  bool _between = false;

  /// Suena o está por sonar (cargando, retomando, pasando de canción).
  /// Android lo usa para no soltar la reproducción en segundo plano.
  bool get active =>
      playing ||
      (!isRemote &&
          _intent &&
          current != null &&
          (phase.isBusy || buffering || _recovering || _between));

  /// Canciones seguidas que no se pudieron cargar.
  int _failStreak = 0;
  static const maxFailStreak = 3;
  RemoteLink? remote;

  /// Volumen de este equipo antes de pasar la música a otro.
  double? _hereVolume;

  bool get isRemote => remote != null;
  String? get remoteName => remote?.name;

  Track? get current =>
      index >= 0 && index < queue.length ? queue[index] : null;
  bool get hasNext => index < queue.length - 1;
  bool get hasPrevious => index > 0;

  /// Reemplaza la cola y reproduce desde [start].
  /// De dónde salió la cola (plan 2 · 01.58): «Favoritas», «Para ahora»…
  String? queueSource;

  Future<void> playList(
    List<Track> tracks, {
    int start = 0,
    Duration startAt = Duration.zero,
    bool autoplay = true,
    String? from,
  }) async {
    touch();
    queueSource = from;
    queue
      ..clear()
      ..addAll(tracks);
    if (shuffle) _shuffleKeeping(start);
    final i = shuffle ? 0 : start;
    if (isRemote) {
      index = i;
      _sendLoad(Duration.zero, true);
      notifyListeners();
      return;
    }
    await _playAt(i, startAt: startAt, autoplay: autoplay);
  }

  /// Sustituye la cola sin interrumpir la pista actual.
  void replaceQueue(List<Track> tracks, int newIndex) {
    final cur = current;
    queue
      ..clear()
      ..addAll(tracks);
    index = newIndex;
    if (cur != null && current != cur) _playAt(index);
    notifyListeners();
  }

  void _sendLoad(Duration pos, bool play) => remote?.send({
    't': 'load',
    'queue': queue.map((t) => t.toJson()).toList(),
    'index': index,
    'pos': pos.inMilliseconds,
    'play': play,
    // Quién escucha: el otro equipo cambia a su perfil (su historial).
    if (library.current != null) 'profile': library.current!.name,
  });

  void _sendQueue() => remote?.send({
    't': 'queue',
    'queue': queue.map((t) => t.toJson()).toList(),
    'index': index,
  });

  bool _cmd(String c, [Object? v]) {
    if (!isRemote) return false;
    remote!.send({'t': 'cmd', 'c': c, 'v': v});
    return true;
  }

  /// Pasa la reproducción a otro dispositivo (como Spotify Connect).
  Future<void> attachRemote(RemoteLink link) async {
    await remote?.close();
    final pos = position;
    final wasPlaying = playing || current == null;
    if (!isRemote) {
      _hereVolume = volume;
      // Descarta lo que estuviera cargando aquí: suena en el otro equipo.
      _loadToken++;
      _watchdog?.cancel();
      _stopTail();
      _between = false;
      _go(PlayerPhase.idle);
      await _player.pause();
    }
    remote = link;
    if (queue.isNotEmpty) _sendLoad(pos, wasPlaying);
    notifyListeners();
  }

  /// Cambia la conexión remota tras una reconexión, sin recargar la cola.
  void swapRemoteLink(RemoteLink link) {
    remote = link;
    notifyListeners();
  }

  /// Vuelve a reproducir en este dispositivo.
  Future<void> detachRemote({bool resumeHere = true}) async {
    final link = remote;
    if (link == null) return;
    remote = null;
    final pos = position;
    final wasPlaying = playing;
    // El volumen de la TV es de la TV: aquí vuelve el que había.
    volume = _hereVolume ?? volume;
    link.send({'t': 'cmd', 'c': 'pause'});
    await link.close();
    if (!resumeHere) {
      // El motor de aquí tiene (si acaso) otra canción: al tocar
      // «Reproducir» se carga la que se ve, no la de antes.
      _intent = _opened = playing = false;
      _needsLoad = current != null;
    }
    notifyListeners();
    if (resumeHere && current != null) {
      await _playAt(index, startAt: pos, autoplay: wasPlaying);
    }
  }

  /// Estado recibido del dispositivo remoto.
  void applyRemoteState(Map<String, dynamic> m) {
    // Sin 'queue', la cola no cambió.
    if (m['queue'] case final List q) {
      queue
        ..clear()
        ..addAll(q.map((e) => Track.fromJson(e as Map<String, dynamic>)));
    }
    index = (m['index'] as num).toInt();
    playing = m['playing'] as bool;
    _remoteLoading = m['loading'] as bool? ?? false;
    _remoteBuffer = Duration(milliseconds: (m['buf'] as num?)?.toInt() ?? 0);
    buffering = false;
    position = Duration(milliseconds: (m['pos'] as num).toInt());
    duration = Duration(milliseconds: (m['dur'] as num).toInt());
    volume = (m['vol'] as num).toDouble();
    shuffle = m['shuffle'] as bool;
    repeat = LoopMode.values[(m['repeat'] as num).toInt()];
    error = m['error'] as String?;
    notifyListeners();
  }

  Map<String, dynamic> snapshot() => {
    't': 'state',
    'queue': queue.map((t) => t.toJson()).toList(),
    'index': index,
    'playing': playing,
    'loading': loading || buffering,
    'pos': position.inMilliseconds,
    'dur': duration.inMilliseconds,
    'buf': buffered.inMilliseconds,
    'vol': volume,
    'shuffle': shuffle,
    'repeat': repeat.index,
    'error': error,
  };

  Future<void> playTrack(Track t, {String? from}) => playList([t], from: from);

  void addToQueue(Track t) {
    Haptics.tap();
    queue.add(t);
    if (isRemote) {
      if (index < 0) index = 0;
      _sendQueue();
      return;
    }
    if (index < 0) {
      _playAt(0);
    }
    notifyListeners();
  }

  void playNext(Track t) {
    Haptics.tap();
    queue.insert(index + 1, t);
    if (isRemote) {
      if (index < 0) index = 0;
      _sendQueue();
      return;
    }
    if (index < 0) _playAt(0);
    notifyListeners();
  }

  void removeFromQueue(int i) {
    if (i == index) return;
    queue.removeAt(i);
    if (i < index) index--;
    _sendQueue();
    notifyListeners();
  }

  /// Vuelve a poner una canción quitada (Deshacer).
  void insertAt(int i, Track t) {
    i = i.clamp(0, queue.length);
    queue.insert(i, t);
    if (i <= index) index++;
    _sendQueue();
    notifyListeners();
  }

  void reorder(int oldIndex, int newIndex) {
    final cur = current;
    final t = queue.removeAt(oldIndex);
    queue.insert(newIndex, t);
    index = cur == null ? -1 : queue.indexOf(cur);
    _sendQueue();
    notifyListeners();
  }

  Future<void> jumpTo(int i) async {
    touch();
    if (_cmd('jump', i)) return;
    await _playAt(i);
  }

  /// Prepara [t] porque es probable que la toquen (primer resultado, foco del
  /// control remoto…): al tocarla ya está lista la dirección.
  void warm(Track t) {
    if (!t.isSong || t.url != null || isRemote || current == t) return;
    if (_savedPath(t.id) != null) return;
    source.prefetch(t.id, settings.playQuality);
  }

  Future<void> _playAt(
    int i, {
    Duration startAt = Duration.zero,
    bool autoplay = true,
    bool altSource = false,
    bool retry = false,
    bool fromHandoff = false,
    String? engineTo,
  }) async {
    if (i < 0 || i >= queue.length) return;
    if (!fromHandoff) _stopTail();
    _needsLoad = false;
    _between = false;
    if (!fromHandoff && !retry) {
      _intent = autoplay;
      _offlineTries = 0;
    }
    if (!_intent) playing = _tailPlaying;
    // La anterior deja de sonar ya: si no, seguía de fondo mientras cargaba
    // la nueva y su posición se mezclaba con la de esta.
    final hadAudio = _opened;
    _opened = false;
    if (hadAudio) unawaited(_player.pause().catchError((_) {}));
    if (!retry) {
      _attempts.remove(i);
      _fileTried.remove(queue[i].id);
      _engineTried.remove(queue[i].id);
    }
    _proxyUrl = null;
    _watchdog?.cancel();
    final song = queue[i].isSong;
    // Normalización: el dato de volumen se pide en paralelo a la URL.
    _norm = 1;
    if (!retry) {
      final prev = current;
      _fadeIn = prev != null && i == index + 1
          ? _crossBetween(prev, queue[i])
          : settings.crossfadeSec;
      _silentAt = null;
    }
    _endedToken = -1;
    _engineBuffer = Duration.zero;
    _fade = _fadeIn > 0 && song && startAt == Duration.zero ? 0 : 1;
    index = i;
    Diag.track = queue[i].id;
    final loud = settings.normalize && song && !settings.pureMode
        ? _loudnessOf(queue[i])
        : null;
    error = null;
    _go(PlayerPhase.resolving);
    if (!retry) {
      _startWatch
        ..reset()
        ..start();
    }
    position = Duration.zero;
    duration = queue[i].duration;
    final token = ++_loadToken;
    if (!retry) {
      _drops = 0;
      _lastDropPos = Duration.zero;
    }
    _resumeAt = startAt;
    _realDur = Duration.zero;
    notifyListeners();
    try {
      // El respaldo fue para una canción: la siguiente vuelve al elegido.
      final eng = _engines;
      final want = engineTo ?? (retry ? null : settings.startEngine);
      if (want != null && eng != null && eng.id != want) {
        await eng.use(want);
        if (token != _loadToken) return;
      }
      final t = queue[i];
      unawaited(NetStatus.checkMetered());
      // Sin red o con YouTube frenando, lo guardado sirve en cualquier calidad.
      final local = _savedPath(t.id, any: source.blocked || _offlineTries > 0);
      _localFile = local != null;
      final Media media;
      if (local != null) {
        media = Media(Uri.file(local).toString());
        cache?.touch(t.id);
        if (settings.skipSilence && t.isSong) {
          unawaited(
            AudioTail.ofFile(local).then((d) {
              if (token == _loadToken) _setSilence(d);
            }, onError: (_) {}),
          );
        }
      } else if (t.url != null) {
        // Radio en vivo o podcast: URL directa.
        try {
          await _player.setProperty('user-agent', 'Sonora/1.0');
        } catch (_) {}
        media = Media(t.url!);
        if (t.isPodcast && startAt == Duration.zero) {
          startAt = Duration(seconds: library.podcastPosition(t.id));
        }
      } else {
        final src = await source.audioUrl(
          queue[i].id,
          quality: settings.playQuality,
          skipNative: altSource,
        );
        final ua = src.headers['User-Agent'];
        try {
          await _player.setProperty('user-agent', ua ?? 'Mozilla/5.0');
        } catch (_) {}
        _proxyUrl = AudioProxy.isLocal(src.url) ? src.url : null;
        media = Media(src.url.toString(), httpHeaders: src.headers);
      }
      if (token != _loadToken) return; // otra pista se pidió mientras tanto
      await _autoEq(queue[i]);
      await _applyFilters();
      if (token != _loadToken) return;
      _go(PlayerPhase.loading);
      _opened = true;
      _media = media;
      AudioProxy.instance.focus(_proxyUrl);
      await _player.open(media, play: autoplay && _intent);
      // Mientras abría se pidió otra canción, o pausa.
      if (token != _loadToken) return;
      if (!_intent) await _player.pause();
      if (fromHandoff && token == _loadToken) {
        _handoffOpened = true;
        // Sin silencio: si la cola ya terminó, arrancar ya.
        if (!autoplay && !_gaplessWait && _intent) await _player.play();
      }
      loud?.then((db) {
        if (token != _loadToken) return;
        _norm = AudioMath.normalizeFactor(db);
        if (db != null) Diag.log('normalización: ${db.toStringAsFixed(1)} dB');
        _applyVolume();
      });
      // Vigilante: si en 15 s no empezó a sonar, se considera fallo.
      if (autoplay && !t.isRadio) {
        // (mpv dice «reproduciendo» apenas abre: lo que vale es que avance.)
        _watchdog = Timer(
          t.isSong ? Timeouts.startPlayback : Timeouts.startPlayback * 2,
          () {
            if (token == _loadToken && position == Duration.zero && _intent) {
              _onLoadFailure('tiempo de espera agotado', token);
            }
          },
        );
      }
      if (startAt > Duration.zero) {
        await _player.stream.duration
            .firstWhere((d) => d > Duration.zero)
            .timeout(
              const Duration(seconds: 10),
              onTimeout: () => Duration.zero,
            );
        if (token != _loadToken) return;
        await _player.seek(startAt);
      }
      if (!t.isRadio) {
        _lastSessionSave = startAt.inSeconds;
        library.saveSession(queue, i, startAt.inSeconds);
      }
      if (t.isSong && !retry) {
        library.addToHistory(t);
        _scheduleScrobble(t, token);
      }
      // Precarga la URL de la siguiente para que el cambio sea inmediato.
      // Las 2 siguientes entran a la cola de resolución (05.24).
      // Con poca batería, solo la próxima.
      final ahead = Power.saving.value ? 1 : 2;
      for (var k = i + 1; k < queue.length && k <= i + ahead; k++) {
        final t2 = queue[k];
        if (t2.isSong && _savedPath(t2.id) == null) {
          source.prefetch(t2.id, settings.playQuality);
        }
      }
      if (i + 1 < queue.length) {
        final nx = queue[i + 1];
        if (nx.isSong && settings.normalize) source.loudness(nx.id);
        // Portada de la siguiente lista antes de que suene.
        if (!Power.saving.value) ImageDiskCache.prefetch(nx.thumbHigh);
        ImageDiskCache.prefetch(nx.thumb);
      }
    } catch (e) {
      if (token == _loadToken) {
        // Sin URL válida: probar siguiente estrategia sin esperar.
        Future.microtask(() => _onLoadFailure(e, token));
      }
    } finally {
      if (token == _loadToken && phase == PlayerPhase.loading) {
        _go(_intent ? PlayerPhase.playing : PlayerPhase.paused);
        notifyListeners();
      }
    }
  }

  double _appliedSpeed = 1, _appliedPitch = 0;

  /// Ecualizador, efectos, velocidad y tono vía mpv.
  Future<void> _applyFilters() async {
    if (kIsWeb) return;
    final speed = settings.pureMode ? 1.0 : settings.speed;
    final pitch = settings.pureMode || _fxFailed ? 0.0 : settings.pitch;
    if (speed != _appliedSpeed) {
      _appliedSpeed = speed;
      try {
        await _player.setRate(speed);
      } catch (_) {}
    }
    if (pitch != _appliedPitch) {
      _appliedPitch = pitch;
      try {
        // Factor de tono: 2^(semitonos/12). La velocidad conserva el tono.
        await _player.setProperty(
          'pitch',
          pow(2, pitch / 12).toStringAsFixed(4),
        );
      } catch (_) {}
    }
    await _applyVolume();
    final af = _fxFailed ? '' : settings.audioFilters;
    if (af == _appliedFilters) return;
    try {
      await _player.setProperty('af', af);
      _appliedFilters = af;
    } catch (_) {}
  }

  /// Temporizador para dormir: [minutes] o, con 0, al terminar la canción.
  void setSleepTimer(int? minutes) {
    _sleepTimer?.cancel();
    sleepAt = null;
    sleepAfterTrack = false;
    if (minutes == null) {
    } else if (minutes == 0) {
      sleepAfterTrack = true;
    } else {
      sleepAt = DateTime.now().add(Duration(minutes: minutes));
      _sleepTimer = Timer(Duration(minutes: minutes), () {
        pause();
        sleepAt = null;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  Future<void> _onCompleted() async {
    if (sleepAfterTrack) {
      sleepAfterTrack = false;
      _finish();
      return;
    }
    if (repeat == LoopMode.one) {
      _endedToken = -1;
      await _player.seek(Duration.zero);
      await _player.play();
    } else if (hasNext) {
      await _playAt(index + 1);
    } else if (repeat == LoopMode.all && queue.isNotEmpty) {
      await _playAt(0);
    } else if (autoRadio && current != null && current!.isSong) {
      final token = _loadToken;
      _between = true;
      _go(PlayerPhase.waiting);
      List<Track> more;
      try {
        more = await source.related(current!);
      } catch (_) {
        more = const [];
      }
      // Mientras tanto se eligió otra cosa: no pisarla.
      if (token != _loadToken || isRemote) return;
      _between = false;
      final fresh = more
          .where((t) => !queue.contains(t) && !library.isBlocked(t))
          .toList();
      if (fresh.isNotEmpty) {
        queue.addAll(fresh);
        if (_intent) return _playAt(index + 1);
      }
      _finish();
    } else {
      _finish();
    }
  }

  /// Terminó y no sigue nada.
  void _finish() {
    _intent = false;
    if (phase != PlayerPhase.idle && phase != PlayerPhase.failed) {
      _go(PlayerPhase.paused);
    }
    // Con el silencio del final salteado el motor sigue andando.
    if (_endedToken == _loadToken) unawaited(_player.pause());
    notifyListeners();
  }

  /// ListenBrainz: se envía si la canción sigue sonando tras 30 s
  /// (o la mitad, si es más corta).
  void _scheduleScrobble(Track t, int token) {
    final key = settings.listenBrainzToken;
    if (key.isEmpty) return;
    final started = DateTime.now();
    final wait = t.durationSec > 0 && t.durationSec < 60
        ? Duration(seconds: t.durationSec ~/ 2)
        : const Duration(seconds: 30);
    Timer(wait, () {
      if (token == _loadToken && current == t) {
        ListenBrainz.submit(key, t, started);
      }
    });
  }

  /// Reanudar donde quedó: al entrar a un perfil con la cola vacía se
  /// recupera su última cola y posición (en pausa, sin cargar nada aún).
  String? _restoredFor;
  bool _needsLoad = false;
  int _lastSessionSave = 0;

  void _maybeRestore() {
    final id = library.current?.id;
    if (id == null || id == _restoredFor || isRemote) return;
    _restoredFor = id;
    if (queue.isNotEmpty) return;
    final s = library.loadSession();
    if (s == null) return;
    final (q, i, pos) = s;
    queue
      ..clear()
      ..addAll(q);
    index = i;
    position = Duration(seconds: pos);
    duration = q[i].duration;
    _needsLoad = true;
    Diag.log('sesión recuperada: "${q[i].title}" en ${pos}s');
    Future.microtask(notifyListeners);
  }

  Future<bool> _loadIfNeeded() async {
    if (!_needsLoad) return false;
    _needsLoad = false;
    await _playAt(index, startAt: position);
    return true;
  }

  Future<void> togglePlay() async {
    touch();
    if (_tailPlaying && !isRemote) return pause();
    if (current == null) return;
    if (_cmd('toggle')) return;
    if (await _loadIfNeeded()) return;
    return active ? pause() : play();
  }

  Future<void> play() async {
    touch();
    if (_cmd('play')) return;
    if (await _loadIfNeeded()) return;
    _intent = true;
    // Todavía cargando: arrancará sola al abrir.
    if (!_opened) {
      notifyListeners();
      return;
    }
    await _player.play();
  }

  Future<void> pause() async {
    if (_cmd('pause')) return;
    _intent = false;
    _between = false;
    if (!_opened) playing = false;
    if (phase == PlayerPhase.waiting || phase == PlayerPhase.dropped) {
      _go(PlayerPhase.paused);
    }
    notifyListeners();
    if (_tailPlaying) {
      _stopTail();
      playing = false;
      notifyListeners();
    }
    await _player.pause();
  }

  Future<void> next() async {
    touch();
    if (_cmd('next')) return;
    // Saltada: se pasó antes de los 30 s de una canción de más de 1 min.
    final c = current;
    if (c != null &&
        c.isSong &&
        error == null &&
        position < const Duration(seconds: 30) &&
        duration > const Duration(minutes: 1)) {
      library.addSkip();
    }
    if (hasNext) {
      await _playAt(index + 1);
    } else {
      await _onCompleted();
    }
  }

  /// Salto atrás inteligente (plan 2 · 01.34): en videos con capítulos va al
  /// capítulo anterior; pasados 3 s vuelve al inicio, salvo que se pulse dos
  /// veces seguidas (en 2 s), que va a la canción anterior.
  Future<void> previous() async {
    touch();
    if (_cmd('prev')) return;
    final now = DateTime.now();
    final double =
        _lastPrev != null && now.difference(_lastPrev!) < _doublePrev;
    _lastPrev = now;
    final target = AudioMath.previousTarget(
      position: position,
      chapters: [for (final c in chapters) c.start],
      hasPrevious: hasPrevious,
      doublePress: double,
    );
    if (target == null) {
      await _playAt(index - 1);
    } else {
      await _player.seek(target);
    }
  }

  DateTime? _lastPrev;
  static const _doublePrev = Duration(seconds: 2);

  Future<void> seek(Duration d) async {
    touch();
    if (_cmd('seek', d.inMilliseconds)) return;
    _endedToken = -1;
    if (_needsLoad) {
      // Sesión recuperada y sin abrir: empezará desde aquí.
      position = d;
      library.saveSession(queue, index, d.inSeconds);
      notifyListeners();
      return;
    }
    await _player.seek(d);
  }

  final Map<String, List<Chapter>> _chapters = {};

  /// Capítulos de lo que suena (videos largos con marcas de tiempo en la
  /// descripción). Se piden la primera vez que se consultan.
  List<Chapter> get chapters {
    final t = current;
    if (t == null || t.isRadio) return const [];
    final c = _chapters[t.id];
    if (c != null) return c;
    _chapters[t.id] = const [];
    if (_chapters.length > 60) _chapters.remove(_chapters.keys.first);
    source.chapters(t).then((l) {
      if (l.isEmpty) return;
      _chapters[t.id] = l;
      notifyListeners();
    });
    return const [];
  }

  /// Salta al capítulo anterior (-1) o siguiente (+1).
  Future<void> seekChapter(int delta) async {
    final l = chapters;
    if (l.isEmpty) return;
    var i = chapterAt(l, position);
    // "Anterior" a mitad de capítulo vuelve a su comienzo.
    if (delta < 0 &&
        i >= 0 &&
        position - l[i].start > const Duration(seconds: 3)) {
      i++;
    }
    final j = (i + delta).clamp(0, l.length - 1);
    await seek(l[j].start);
  }

  Future<void> seekRelative(int seconds) {
    var p = position + Duration(seconds: seconds);
    if (p < Duration.zero) p = Duration.zero;
    if (duration > Duration.zero && p > duration) p = duration;
    return seek(p);
  }

  Future<void> setVolume(double v) async {
    touch();
    volume = v.clamp(0, 100);
    if (_cmd('volume', volume)) {
      notifyListeners();
      return;
    }
    await _applyVolume();
    notifyListeners();
  }

  /// Volumen real = volumen del usuario × preamplificador (hasta +6 dB).
  Future<void> _applyVolume() async {
    if (kIsWeb) return _player.setVolume(volume);
    if (!_volumeMaxSet) {
      _volumeMaxSet = true;
      try {
        await _player.setProperty('volume-max', '200');
        await _player.setProperty('network-timeout', '12');
      } catch (_) {}
    }
    final gain = _fxFailed ? 100.0 : settings.mpvVolume;
    await _player.setVolume(
      (volume * gain / 100 * _norm * _fade).clamp(0, 200).toDouble(),
    );
  }

  /// Factor de normalización (1 = sin cambio) y de fundido actual.
  double _norm = 1, _fade = 1;

  /// Fundido de entrada y salida entre canciones (Ajustes › Sonido).
  void _updateFade(Duration pos) {
    final c = current;
    final out = _cross;
    if ((_fadeIn <= 0 && out <= 0) || c == null || !c.isSong) {
      if (_fade != 1) {
        _fade = 1;
        _applyVolume();
      }
      return;
    }
    final f = AudioMath.fadeFactor(pos, _end, _fadeIn, out);
    if ((f - _fade).abs() >= 0.03 || (f == 1 && _fade != 1)) {
      _fade = f;
      _applyVolume();
    }
  }

  // --- Relevo entre canciones: sin silencio y fundido cruzado ---
  //
  // Un segundo reproductor ("cola") abre la canción actual unos segundos
  // antes del final, ya posicionado. Al llegar ahí toca ese final (bajando
  // el volumen si hay fundido) mientras el principal carga la siguiente:
  // la carga de la URL queda tapada y no hay silencio entre canciones.

  Player? _tail;
  Media? _media;
  int _tailToken = -1;
  bool _tailReady = false, _tailPlaying = false;
  bool _gaplessWait = false, _handoffOpened = false;
  final List<StreamSubscription> _tailSubs = [];
  Timer? _tailGuard;

  /// Duración real del audio abierto (0 hasta que el reproductor la sabe).
  Duration _realDur = Duration.zero;
  int _drops = 0;

  // --- Final de verdad, fundido según la canción y volumen por disco ---

  /// Segundos de fundido con que entró la actual.
  double _fadeIn = 0;

  /// Donde empieza el silencio largo del final (05.29), si lo hay.
  Duration? _silentAt;
  int _endedToken = -1;

  /// Final útil de la canción.
  Duration get _end =>
      _silentAt ?? (_realDur > Duration.zero ? _realDur : duration);

  void _onAudioComplete(String tag, String mime, List<Uint8List> blocks) {
    final cut = tag.lastIndexOf(':');
    final id = tag.substring(0, cut);
    final q = AudioQuality.values.asNameMap()[tag.substring(cut + 1)];
    if (q != null) unawaited(cache?.store(id, q, mime, blocks));
    if (settings.skipSilence && current?.id == id) {
      final b = BytesBuilder(copy: false);
      blocks.forEach(b.add);
      final token = _loadToken;
      compute(AudioTail.endOf, b.takeBytes()).then((d) {
        if (token == _loadToken) _setSilence(d);
      }, onError: (_) {});
    }
  }

  void _setSilence(Duration? d) {
    if (d == null || current?.isSong != true) return;
    _silentAt = d;
    // El relevo ya estaba listo para el final viejo: se prepara otra vez.
    if (!_tailPlaying && _tailToken == _loadToken) _stopTail();
    Diag.log('silencio al final desde ${fmtDuration(d)}: se saltea');
  }

  /// Llegó al silencio del final: sigue la próxima. Con relevo ya preparado
  /// no hace falta, lo resuelve la cola.
  void _checkSilence(Duration pos) {
    final at = _silentAt;
    if (at == null ||
        !settings.skipSilence ||
        pos < at ||
        !playing ||
        loading ||
        _tailPlaying ||
        _endedToken == _loadToken) {
      return;
    }
    _endedToken = _loadToken;
    unawaited(_onCompleted());
  }

  /// Segundos de fundido entre [a] y [b].
  double _crossBetween(Track a, Track b) {
    final base = settings.crossfadeSec;
    if (!settings.smartFade || base <= 0) return base;
    return AudioMath.smartFade(
      base,
      sameAlbum: !shuffle && a.album != null && a.album == b.album,
      a: AutoEq.styleOf(a),
      b: AutoEq.styleOf(b),
    );
  }

  /// Fundido con la que sigue.
  double get _cross {
    final c = current;
    if (c == null || !hasNext) return settings.crossfadeSec;
    return _crossBetween(c, queue[index + 1]);
  }

  /// Volumen de cada disco ya medido (05.28).
  final Map<String, double> _albumDb = {};
  final Set<String> _measuring = {};

  /// Volumen con que se empareja [t]: el del disco si la cola lo está
  /// recorriendo (3 temas o más), o el de la canción.
  Future<double?> _loudnessOf(Track t) async {
    final al = t.album;
    if (!settings.albumGain || al == null) return source.loudness(t.id);
    final known = _albumDb[al];
    if (known != null) return known;
    final mates = [
      for (final x in queue)
        if (x.album == al) x,
    ];
    if (mates.length < 3) return source.loudness(t.id);
    final own = await source.loudness(t.id);
    unawaited(_measureAlbum(al, mates));
    return own;
  }

  /// Mide el disco de a poco, sin apurar a YouTube. Se usa desde la próxima
  /// canción: a mitad de un tema el volumen no cambia.
  Future<void> _measureAlbum(String album, List<Track> mates) async {
    if (!_measuring.add(album)) return;
    try {
      final got = <double?>[];
      for (final t in mates.take(25)) {
        if (source.blocked || current?.album != album) return;
        got.add(await source.loudness(t.id));
        await Future<void>.delayed(albumPace);
      }
      final db = AudioMath.albumLoudness(got);
      if (db == null) return;
      _albumDb[album] = db;
      Diag.log('volumen del disco: ${db.toStringAsFixed(1)} dB');
    } finally {
      _measuring.remove(album);
    }
  }

  @visibleForTesting
  Duration albumPace = const Duration(seconds: 1);

  // --- Zona ya cargada, para la barra de progreso (03.54) ---

  Duration _engineBuffer = Duration.zero, _remoteBuffer = Duration.zero;

  /// Hasta dónde está cargada la canción.
  Duration get buffered {
    if (isRemote) return _remoteBuffer;
    if (!_opened || current == null || current!.isRadio) return Duration.zero;
    if (_localFile) return duration;
    final ms = duration.inMilliseconds;
    if (ms > 0) {
      final f = AudioProxy.instance.loadedTo(
        _proxyUrl,
        position.inMilliseconds / ms,
      );
      if (f != null) return Duration(milliseconds: (ms * f).round());
    }
    return _engineBuffer;
  }

  // --- Pausa si nadie toca nada (TV, 05.56) ---

  /// Tiempo sin tocar nada antes de pausar; null = nunca.
  Duration? idleLimit;
  DateTime _lastTouch = DateTime.now();

  /// Alguien usó la app (control remoto, celular, toque).
  void touch() => _lastTouch = DateTime.now();

  void _checkIdle() {
    final limit = idleLimit;
    if (limit == null || !settings.idleStop || !playing) return;
    if (DateTime.now().difference(_lastTouch) < limit) return;
    Diag.log('pausa: nadie tocó nada en ${limit.inHours} h');
    _notice('¿Seguís ahí? Pausamos la música. Tocá reproducir para seguir.');
    pause();
  }

  /// Hasta dónde llegó de verdad la canción: al retomar, [position] vuelve
  /// a 0 mientras carga, pero el punto bueno es [_resumeAt].
  Duration _resumeAt = Duration.zero, _lastDropPos = Duration.zero;
  bool _recovering = false;
  Duration get _goodPos => position > _resumeAt ? position : _resumeAt;

  /// ¿El audio "terminó" lejos del final? Pasa cuando se corta la red o
  /// el enlace de YouTube: antes saltaba a la siguiente a mitad de canción.
  bool _premature() {
    final c = current;
    if (c == null || c.isRadio) return false;
    return AudioMath.isMidSongDrop(
      position: _goodPos,
      total: _realDur > Duration.zero ? _realDur : duration,
      drops: _drops,
    );
  }

  /// Retoma la misma canción donde se cortó (otra URL u otra fuente si hace
  /// falta, con esperas cada vez más largas).
  Future<void> _resumeAfterDrop(String why) async {
    if (_recovering) return;
    _recovering = true;
    _go(PlayerPhase.dropped);
    final token = _loadToken;
    // Sin internet: no gastar reintentos, esperar a que vuelva.
    if (AudioProxy.instance.isOffline(_proxyUrl)) {
      _recovering = false;
      Diag.log('corte sin internet en ${fmtDuration(_goodPos)}: espero');
      _failing = token;
      return _waitForNetwork(token);
    }
    try {
      final at = _goodPos;
      // Si sonó bien un buen rato desde el último corte, se empieza de cero.
      if ((at - _lastDropPos).abs() > const Duration(seconds: 45)) _drops = 0;
      _lastDropPos = at;
      _drops++;
      _attempts.remove(index);
      _fileTried.remove(current?.id);
      final total = _realDur > Duration.zero ? _realDur : duration;
      Diag.log(
        'corte a mitad de canción ($why) en ${fmtDuration(at)} de '
        '${fmtDuration(total)}: retomo (intento $_drops)',
      );
      _notice('Se cortó en ${fmtDuration(at)}: retomando', toast: false);
      error = 'Se cortó la conexión. Retomando…';
      notifyListeners();
      // 1er corte: misma URL (el proxy ya tiene el audio en memoria);
      // después, URL nueva.
      final c = current;
      if (c != null &&
          (_drops > 1 || AudioProxy.instance.isRejected(_proxyUrl))) {
        source.forgetUrl(c.id);
      }
      if (_drops > 1) await Future.delayed(Duration(seconds: _drops - 1));
      if (token != _loadToken) return;
      // Tercer corte en la misma canción: puede ser el motor.
      if (_drops == 3 && c != null) await _tryOtherEngine(c);
      if (token != _loadToken) return;
      await _playAt(index, startAt: at, retry: true, altSource: _drops.isEven);
    } finally {
      _recovering = false;
    }
  }

  /// Título recortado para que el aviso entre en dos renglones en la TV.
  static String short(String? title) {
    final t = title ?? '';
    return t.length <= 30 ? t : '${t.substring(0, 28).trimRight()}…';
  }

  // --- Avisos: quedan a la vista y en una lista para leerlos después ---

  /// Últimos avisos de reproducción (lo más nuevo primero).
  final List<PlayerNotice> notices = [];

  /// Cambia con cada aviso importante (la app lo muestra unos segundos).
  final ValueNotifier<PlayerNotice?> lastNotice = ValueNotifier(null);

  /// Aviso de otro equipo al que se le envía la música.
  void notify(String message) => _notice(message);

  void _notice(String message, {bool toast = true}) {
    final n = PlayerNotice(message, current?.title ?? '', toast: toast);
    notices.insert(0, n);
    if (notices.length > 40) notices.removeLast();
    if (toast) lastNotice.value = n;
  }

  /// La cola está tocando el final de la canción anterior.
  bool get tailPlaying => _tailPlaying;

  bool get _canHandoff {
    final c = current;
    return !isRemote &&
        c != null &&
        c.isSong &&
        playing &&
        !loading &&
        error == null &&
        hasNext &&
        repeat != LoopMode.one &&
        !sleepAfterTrack &&
        !_tailPlaying;
  }

  double get _lead => AudioMath.tailLead(_cross, settings.gapless);

  void _checkHandoff(Duration pos) {
    // Solo con la duración real que informa el reproductor (la de la
    // búsqueda puede no coincidir con el audio y cortaría la canción).
    if (_realDur <= Duration.zero || pos < const Duration(seconds: 20)) return;
    // Si la duración del audio no cuadra con la de la canción (stream mal
    // medido), no se hace relevo: se espera al final real.
    final meta = current?.durationSec ?? 0;
    if (meta > 0 && (_realDur.inSeconds - meta).abs() > 10) return;
    final phase = AudioMath.handoffPhase(pos, _end, _lead);
    if (phase == 0 || !_canHandoff) return;
    if (_tailToken != _loadToken) {
      _prepareTail();
    } else if (phase == 2 && _tailReady) {
      _startHandoff();
    }
  }

  Future<void> _prepareTail() async {
    final media = _media;
    if (media == null) return;
    final token = _loadToken;
    _tailToken = token;
    _tailReady = false;
    final start = _end - Duration(milliseconds: (_lead * 1000).round());
    try {
      final t = _tail ??= Player(
        configuration: const PlayerConfiguration(title: 'Sonora'),
      );
      await t.setVolume(0);
      final p = t.platform;
      if (p is NativePlayer && _player.isNativeMpv) {
        for (final prop in ['user-agent', 'af', 'volume-max', 'pitch']) {
          try {
            final v = await _player.getProperty(prop);
            if (v != null) await (p as dynamic).setProperty(prop, v);
          } catch (_) {}
        }
      }
      await t.setRate(_appliedSpeed);
      await t.open(media, play: false);
      await t.stream.duration
          .firstWhere((d) => d > Duration.zero)
          .timeout(const Duration(seconds: 8));
      // La cola debe ver el mismo audio (misma duración) para empalmar.
      final td = t.state.duration;
      if ((td - _realDur).inMilliseconds.abs() > 1500) {
        Diag.log('relevo: duración distinta (${fmtDuration(td)}), se omite');
        return;
      }
      await t.seek(start);
      if (token != _loadToken) return;
      _tailReady = true;
      Diag.log('relevo: cola lista en ${fmtDuration(start)}');
    } catch (e) {
      Diag.log('relevo: no se pudo preparar ($e)');
    }
  }

  /// Volumen sin fundido (usuario × preamp × normalización).
  double get _baseVolume {
    final gain = kIsWeb || _fxFailed ? 100.0 : settings.mpvVolume;
    return (volume * gain / 100 * _norm).clamp(0, 200).toDouble();
  }

  Future<void> _startHandoff() async {
    final t = _tail;
    if (t == null) return;
    final lead = _lead;
    final cross = _cross > 0;
    final vol = kIsWeb ? volume : _baseVolume;
    _tailPlaying = true;
    _handoffOpened = false;
    _gaplessWait = !cross;
    _tailReady = false;
    try {
      await t.setVolume(vol);
      await t.play();
    } catch (e) {
      Diag.log('relevo: la cola no arrancó ($e)');
      _stopTail();
      return;
    }
    final end = _end;
    final trimmed = _silentAt != null;
    _tailSubs.addAll([
      // Lo que queda es silencio: la próxima no lo espera.
      if (trimmed)
        t.stream.position.listen((p) {
          if (p >= end) _endTail();
        }),
      t.stream.completed.listen((done) {
        if (done) _endTail();
      }),
      if (cross)
        t.stream.position.listen((p) {
          final left = (end - p).inMilliseconds / 1000;
          final f = (left / lead).clamp(0.0, 1.0);
          t.setVolume(vol * sin(f * pi / 2));
        }),
    ]);
    // Por si el final nunca avisa (stream cortado).
    _tailGuard = Timer(
      Duration(milliseconds: ((lead + 3) * 1000).round()),
      _endTail,
    );
    Diag.log(
      'relevo: ${cross ? 'fundido' : 'sin silencio'} de ${lead.toStringAsFixed(0)} s',
    );
    await _playAt(index + 1, autoplay: cross, fromHandoff: true);
  }

  /// Terminó el final de la canción anterior.
  void _endTail() {
    if (!_tailPlaying) return;
    final wait = _gaplessWait;
    _stopTail();
    if (wait && _handoffOpened && _intent && !isRemote) _player.play();
    notifyListeners();
  }

  void _stopTail() {
    _tailGuard?.cancel();
    _tailGuard = null;
    for (final s in _tailSubs) {
      s.cancel();
    }
    _tailSubs.clear();
    if (_tailPlaying || _tailReady) {
      _tail?.stop().catchError((_) {});
    }
    _tailPlaying = false;
    _tailReady = false;
    _gaplessWait = false;
    _tailToken = -1;
  }

  /// Ecualizador automático: reglas al instante y, si hay clave, la IA afina.
  Future<void> _autoEq(Track t) async {
    if (settings.eqPreset != 'Automático' || settings.pureMode) return;
    var out = settings.output;
    if (out == 'auto') out = await audioOutputType();
    final (label, gains) = t.isPodcast
        ? AutoEq.preset('Podcast', out)
        : AutoEq.byRules(t, settings, out);
    settings.setAutoGains('$label · ${AutoEq.outputLabel(out)}', gains);
    if (t.isSong && settings.autoEqAi && settings.geminiKey.isNotEmpty) {
      AutoEq.byAi(t, settings.geminiKey, out).then((r) {
        if (r != null && current == t && settings.eqPreset == 'Automático') {
          settings.setAutoGains('${r.$1} · ${AutoEq.outputLabel(out)}', r.$2);
        }
      });
    }
  }

  /// Recalcula el EQ automático para la canción actual.
  Future<void> refreshAutoEq() async {
    final t = current;
    if (t != null) await _autoEq(t);
  }

  int _lastPodSave = 0;
  bool _volumeMaxSet = false;
  final Map<int, int> _attempts = {};
  Timer? _watchdog;

  /// Escalera de recuperación: 1) otro extractor, 2) otra versión de la
  /// misma canción, 3) aviso corto y pasar a la siguiente.
  Uri? _proxyUrl;
  final Set<String> _fileTried = {};

  /// Carga cuyo fallo ya se está atendiendo: mpv avisa varias veces del
  /// mismo error y cada aviso lanzaba otro intento encima.
  int _failing = -1;

  /// Sin internet: reintentos propios (10, 20, 40, 60 s…) sin gastar la cola.
  int _offlineTries = 0;
  static const _maxOfflineTries = 8;

  Future<void> _onLoadFailure(Object e, int token) async {
    if (token != _loadToken || isRemote || _failing == token) return;
    if (index < 0 || index >= queue.length) return;
    _failing = token;
    _watchdog?.cancel();
    // Plan B del proxy: bajar el audio completo y abrirlo como archivo.
    final pu = _proxyUrl;
    final t = queue[index];
    if (_localFile) {
      // El archivo guardado no abre: seguir por internet, no insistir con él.
      Diag.log('descarga dañada "${t.title}": $e');
      _localFile = false;
      await cache?.remove(t.id);
      await downloads.reportBroken(t);
      if (token != _loadToken) return;
    }
    final offline = isOffline(e) || AudioProxy.instance.isOffline(pu);
    if (pu != null &&
        !offline &&
        !AudioProxy.instance.isRejected(pu) &&
        _fileTried.add(t.id)) {
      Diag.log('fallo con proxy "${t.title}": $e → descargo a archivo');
      error = 'Preparando la canción…';
      _go(PlayerPhase.loading);
      notifyListeners();
      try {
        final path = await AudioProxy.instance.toFile(pu);
        if (token != _loadToken) return;
        final at = _goodPos;
        final media = Media(Uri.file(path).toString());
        // Desde aquí un nuevo aviso de error es de este archivo.
        _failing = -1;
        await _player.open(media, play: _intent);
        if (token != _loadToken) return;
        _media = media;
        error = null;
        // Ya abrió: sin esto quedaba «cargando» y al terminar no seguía.
        _go(_intent ? PlayerPhase.playing : PlayerPhase.paused);
        notifyListeners();
        if (at > Duration.zero) {
          await _player.stream.duration
              .firstWhere((d) => d > Duration.zero)
              .timeout(const Duration(seconds: 10), onTimeout: () => at);
          if (token != _loadToken) return;
          await _player.seek(at);
        }
        return;
      } catch (e2) {
        Diag.log('archivo temporal falló: $e2');
        if (token != _loadToken) return;
        _failing = token;
      }
    }
    final i = index;
    final n = (_attempts[i] ?? 0) + 1;
    _attempts[i] = n;
    source.forgetUrl(t.id);
    Diag.log('fallo carga "${t.title}" (${t.id}) intento $n: $e');
    if (offline || AudioProxy.instance.isOffline(pu)) {
      return _waitForNetwork(token);
    }
    // El audio estaba y el motor no pudo: se prueba con el otro. mpv primero
    // intenta con otra dirección, que es lo que más veces lo arregla.
    if (_opened &&
        !AudioProxy.instance.isRejected(pu) &&
        n >= (t.url != null || _engines?.id == 'exo' ? 1 : 2) &&
        await _tryOtherEngine(t)) {
      if (token != _loadToken) return;
      _attempts[i] = n - 1;
      await _playAt(i, startAt: _goodPos, retry: true);
      return;
    }
    if (token != _loadToken) return;
    // YouTube frena al equipo, no a la canción: saltar o pedir más seguido lo
    // empeora. Se espera un poco, se usa lo guardado y no se pierde la cola.
    final blocked =
        t.isSong && t.url == null && MusicSource.isBlock(e) && _intent;
    if (blocked) {
      if (n == 1 && _offlineTries == 0) {
        error = 'YouTube frenó los pedidos. Reintentando…';
        return _retryIn(const Duration(seconds: 6), token);
      }
      final j = queue.indexWhere(
        (x) => _savedPath(x.id, any: true) != null,
        index + 1,
      );
      if (j > 0) {
        // Pasa adelante: la que falló queda para después.
        final saved = queue.removeAt(j);
        queue.insert(index, saved);
        _attempts.clear();
        _notice(
          'YouTube frenó los pedidos. Mientras, suena una guardada: '
          '«${short(saved.title)}»',
        );
        await _playAt(index);
        return;
      }
      if (_offlineTries > 0) return _waitForNetwork(token, blocked: true);
    }
    if (n == 1 && t.url == null) {
      await _playAt(i, startAt: _goodPos, altSource: true, retry: true);
      return;
    }
    if (n == 2 && t.isSong) {
      error = 'Buscando otra versión…';
      _go(PlayerPhase.resolving);
      notifyListeners();
      try {
        final alts = await source
            .shelf('${t.title} ${t.artist}')
            .timeout(const Duration(seconds: 10));
        if (token != _loadToken) return;
        final alt = alts
            .where((x) => x.id != t.id && !queue.contains(x))
            .firstOrNull;
        if (alt != null) {
          // Misma duración = misma grabación: sigue donde iba.
          final same = (alt.durationSec - t.durationSec).abs() <= 4;
          final at = same ? _goodPos : Duration.zero;
          queue[index] = alt;
          _notice(
            '«${short(t.title)}» falló: suena otra versión',
            toast: false,
          );
          await _playAt(index, startAt: at, retry: true);
          return;
        }
      } catch (_) {
        if (token != _loadToken) return;
      }
    }
    if (blocked) return _waitForNetwork(token, blocked: true);
    _failStreak++;
    library.addLoadError();
    // Varias seguidas: el problema no es la canción. Mejor parar y
    // conservar la cola que recorrerla entera fallando.
    final giveUp = _failStreak >= maxFailStreak;
    final skip = !giveUp && _intent && index < queue.length - 1;
    error = _shortError(e, skipping: skip);
    if (giveUp) {
      error =
          'Fallaron $_failStreak canciones seguidas. '
          'Probá de nuevo en un rato.';
      _failStreak = 0;
    }
    _notice('«${short(t.title)}»: $error');
    _between = skip;
    _parkFailed();
    if (skip) {
      Future.delayed(const Duration(seconds: 4), () {
        if (token == _loadToken && _between && _intent && !playing) next();
      });
    } else {
      _intent = false;
    }
  }

  /// Deja la canción fallida lista para reintentar con «Reproducir».
  void _parkFailed() {
    final at = _goodPos;
    _go(_between ? PlayerPhase.waiting : PlayerPhase.failed);
    playing = false;
    _opened = false;
    _needsLoad = true;
    position = at;
    unawaited(_player.pause().catchError((_) {}));
    notifyListeners();
  }

  /// Sin internet no se salta: se espera en la misma canción y se prueba
  /// cada vez más espaciado (o apenas la app nota que volvió la red).
  ///
  /// [blocked]: hay internet, pero YouTube frena los pedidos por un rato.
  void _waitForNetwork(int token, {bool blocked = false}) {
    _attempts.remove(index);
    final wait = Duration(seconds: min(60, 10 << min(_offlineTries, 3)));
    _offlineTries++;
    final again = _intent && _offlineTries <= _maxOfflineTries;
    error = blocked
        ? again
              ? 'YouTube frenó los pedidos. Sigo probando…'
              : 'YouTube sigue frenando los pedidos. Probá en unos minutos.'
        : again
        ? 'Sin internet. Sigo probando…'
        : 'Sin internet. Tocá reproducir cuando vuelva.';
    if (_offlineTries == 1) _notice(error!);
    if (!again) {
      _between = false;
      _parkFailed();
      _intent = false;
      return;
    }
    _retryIn(wait, token);
  }

  /// Deja la canción en su lugar y la vuelve a cargar en [wait].
  void _retryIn(Duration wait, int token) {
    _between = true;
    _parkFailed();
    Future.delayed(wait, () {
      if (token == _loadToken && _between && _intent) {
        _playAt(index, startAt: position, retry: true);
      }
    });
  }

  /// ¿El error es del equipo sin red (y no de YouTube o de la canción)?
  static bool isOffline(Object e) {
    final l = '$e'.toLowerCase();
    return l.contains('failed host lookup') ||
        l.contains('unable to resolve host') ||
        l.contains('unknownhost') ||
        l.contains('network is unreachable') ||
        l.contains('no address associated');
  }

  /// Mensaje breve y entendible (sin volcar URLs).
  /// El detalle técnico queda en Ajustes › Registro técnico.
  static String _shortError(Object e, {required bool skipping}) {
    final then = skipping ? ' Pasando a la siguiente…' : '';
    final m = '$e';
    final l = m.toLowerCase();
    Diag.log('error al cargar: $m');
    QualityMetrics.recordFail();
    if (l.contains('nosuchmethod') ||
        l.contains('no static method') ||
        l.contains('no virtual method')) {
      return 'No es compatible con este equipo. '
          'Actualizá Sonora en Ajustes.';
    }
    if (l.contains('socket') ||
        l.contains('timeout') ||
        l.contains('failed host lookup') ||
        l.contains('network')) {
      return 'La conexión está muy lenta.$then';
    }
    if (l.contains('not a bot') ||
        l.contains('sign in') ||
        l.contains('recaptcha') ||
        l.contains('403')) {
      return 'YouTube frenó esta canción por un momento.$then';
    }
    if (l.contains('unavailable') || l.contains('no disponible')) {
      return 'Esta canción no está disponible en tu país.$then';
    }
    return 'No se pudo cargar esta canción.$then';
  }

  // --- Motor de respaldo (Android: mpv y ExoPlayer, 05.21–05.22) ---

  /// Canciones que ya se probaron con los dos motores.
  final Set<String> _engineTried = {};

  /// Canciones que solo sonaron con el motor de respaldo, en esta sesión.
  final Set<String> _engineSaved = {};
  static const _learnAfter = 2;

  /// Cambia al otro motor para [t]. Falso si no hay otro o ya se probó.
  Future<bool> _tryOtherEngine(Track t) async {
    final eng = _engines;
    if (eng == null || !_engineTried.add(t.id)) return false;
    final before = eng.name;
    await eng.use(eng.other);
    Diag.log('motor: $before no pudo con "${t.title}", pruebo ${eng.name}');
    return true;
  }

  /// La canción avanza con el motor de respaldo: si ya son varias, en este
  /// equipo conviene empezar por él.
  void _engineRescued() {
    final eng = _engines;
    final t = current;
    if (eng == null || t == null || eng.id == settings.startEngine) return;
    if (!_engineSaved.add(t.id) || _engineSaved.length < _learnAfter) return;
    _engineSaved.clear();
    Diag.log('motor: ${eng.name} anda mejor en este equipo, queda en uso');
    settings.learnEngine(eng.id);
  }

  late String _engineWas = settings.audioEngine;

  /// La persona cambió de motor en Sonido: se aplica en el momento y la
  /// canción sigue donde iba.
  Future<void> _engineChosen() async {
    final want = settings.audioEngine;
    final eng = _engines;
    if (want == _engineWas) return;
    _engineWas = want;
    if (eng == null || eng.id == want) return;
    _engineSaved.clear();
    final at = _goodPos;
    if (isRemote || current == null || !(_opened || loading)) {
      return eng.use(want);
    }
    _stopTail();
    if (_intent) {
      await _playAt(index, startAt: at, retry: true, engineTo: want);
      return;
    }
    _loadToken++;
    _watchdog?.cancel();
    _opened = false;
    await eng.use(want);
    // En pausa: queda lista para seguir desde el mismo segundo.
    _go(PlayerPhase.idle);
    playing = false;
    _needsLoad = true;
    position = at;
    notifyListeners();
  }

  bool _fxFailed = false;

  Future<void> _recoverFromFilterError() async {
    try {
      await _player.setProperty('af', '');
      await _player.setProperty('pitch', '1');
    } catch (_) {}
    _appliedFilters = '';
    _appliedPitch = 0;
    final at = position;
    error = 'Efectos de audio desactivados (no compatibles con este equipo)';
    notifyListeners();
    if (index >= 0) await _playAt(index, startAt: at);
    error = 'Efectos de audio desactivados (no compatibles con este equipo)';
    notifyListeners();
  }

  /// Vuelve a intentar la canción actual (p. ej. al volver internet).
  Future<void> retryCurrent() async {
    if (isRemote || current == null || error == null) return;
    Diag.log('reintento al volver la conexión');
    if (!_intent && !_needsLoad) return;
    await _playAt(index, startAt: _goodPos);
  }

  void toggleShuffle() {
    if (_cmd('shuffle')) return;
    shuffle = !shuffle;
    if (shuffle && queue.length > 1) {
      _shuffleKeeping(index < 0 ? 0 : index);
      index = 0;
    }
    notifyListeners();
  }

  void cycleRepeat() {
    if (_cmd('repeat')) return;
    repeat = LoopMode.values[(repeat.index + 1) % LoopMode.values.length];
    notifyListeners();
  }

  void toggleAutoRadio() {
    autoRadio = !autoRadio;
    notifyListeners();
  }

  /// Pone la pista [keep] primero y baraja el resto.
  void _shuffleKeeping(int keep) {
    final first = queue.removeAt(keep);
    queue.shuffle(Random());
    queue.insert(0, first);
  }

  Future<void> stop() async {
    _stopTail();
    if (isRemote) await detachRemote(resumeHere: false);
    // Lo que estuviera cargando o esperando ya no debe arrancar.
    _loadToken++;
    _watchdog?.cancel();
    _intent = _between = _needsLoad = _opened = false;
    _go(PlayerPhase.idle);
    playing = false;
    error = null;
    position = duration = Duration.zero;
    await _player.stop();
    index = -1;
    Diag.track = null;
    queue.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    // Lo que estuviera cargando ya no cuenta, y los relojes se apagan.
    _loadToken++;
    _watchdog?.cancel();
    _tailGuard?.cancel();
    _sleepTimer?.cancel();
    settings
      ..removeListener(_applyFilters)
      ..removeListener(_engineChosen);
    for (final s in _subs) {
      s.cancel();
    }
    _stopTail();
    _tail?.dispose();
    _player.dispose();
    super.dispose();
  }
}

/// Aviso de reproducción (p. ej. "no se pudo cargar, pasando a la siguiente").
class PlayerNotice {
  PlayerNotice(this.message, this.track, {this.toast = true});
  final String message;
  final String track;
  final bool toast;
  final DateTime at = DateTime.now();
}
