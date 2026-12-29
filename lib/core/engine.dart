import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart'
    show Media, NativePlayer, Player, PlayerConfiguration;

import 'diag.dart';

/// Motor de audio intercambiable (plan 2 · 05.21–05.22).
///
/// La app habla siempre con esta interfaz; debajo puede estar mpv
/// (media_kit, todas las plataformas) o ExoPlayer (Android, opcional).
abstract class AudioEngine {
  EngineStreams get stream;

  /// Duración conocida del audio abierto.
  Duration get duration;

  Future<void> open(Media media, {bool play = true});
  Future<void> play();
  Future<void> pause();
  Future<void> playOrPause();
  Future<void> stop();
  Future<void> seek(Duration d);

  /// Volumen en escala mpv: 100 = normal, hasta 200 (+6 dB).
  Future<void> setVolume(double v);
  Future<void> setRate(double r);

  /// Propiedad de mpv (`af`, `pitch`, `user-agent`…). Cada motor traduce
  /// las que entiende y descarta el resto.
  Future<void> setProperty(String name, String value);
  Future<String?> getProperty(String name);

  Future<void> dispose();

  /// Nombre para el registro técnico y Ajustes.
  String get name;

  /// mpv nativo (para copiar propiedades al relevo).
  bool get isNativeMpv;

  /// Motores de este equipo, con [first] ('mpv' o 'exo') al frente.
  /// ExoPlayer solo existe en Android: en el resto hay uno solo.
  static AudioEngine create({required String first}) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return MpvEngine();
    }
    return EngineSwitch(first, {'mpv': MpvEngine.new, 'exo': ExoEngine.new});
  }
}

/// Dos motores detrás de una sola interfaz: si uno no puede con una canción,
/// el otro la toma sin que el resto de la app se entere. El segundo se crea
/// recién cuando hace falta.
class EngineSwitch implements AudioEngine {
  EngineSwitch(String first, this._make)
    : _id = _make.containsKey(first) ? first : _make.keys.first {
    _attach(_live[_id] = _make[_id]!());
  }

  final Map<String, AudioEngine Function()> _make;
  final _live = <String, AudioEngine>{};
  String _id;

  /// Motor en uso: 'mpv' o 'exo'.
  String get id => _id;

  /// El que quedaría de respaldo ahora.
  String get other => _make.keys.firstWhere((k) => k != _id);

  AudioEngine get _on => _live[_id]!;

  final _subs = <StreamSubscription<void>>[];
  final _playing = StreamController<bool>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration>.broadcast();
  final _buffering = StreamController<bool>.broadcast();
  final _completed = StreamController<bool>.broadcast();
  final _error = StreamController<String>.broadcast();
  final _buffer = StreamController<Duration>.broadcast();

  // Lo ya configurado, para dejar al otro motor igual.
  final _props = <String, String>{};
  double? _volume, _rate;

  void _attach(AudioEngine e) {
    final s = e.stream;
    _subs.addAll([
      s.playing.listen(_playing.add),
      s.position.listen(_position.add),
      s.duration.listen(_duration.add),
      s.buffering.listen(_buffering.add),
      s.completed.listen(_completed.add),
      s.error.listen(_error.add),
      s.buffer.listen(_buffer.add),
    ]);
  }

  /// Pasa al motor [to]. Lo que sonaba se detiene: quien llama lo reabre.
  Future<void> use(String to) async {
    if (to == _id || !_make.containsKey(to)) return;
    final before = _on;
    final next = _live[to] ??= _make[to]!();
    // Desde ya no cuentan los avisos del anterior (al pararlo, por ejemplo,
    // diría que la canción terminó).
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    _id = to;
    _attach(next);
    try {
      await before.stop();
    } catch (_) {}
    for (final MapEntry(:key, :value) in _props.entries.toList()) {
      try {
        await next.setProperty(key, value);
      } catch (_) {}
    }
    try {
      if (_rate case final r?) await next.setRate(r);
      if (_volume case final v?) await next.setVolume(v);
    } catch (_) {}
  }

  @override
  late final EngineStreams stream = EngineStreams(
    playing: _playing.stream,
    position: _position.stream,
    duration: _duration.stream,
    buffering: _buffering.stream,
    completed: _completed.stream,
    error: _error.stream,
    buffer: _buffer.stream,
  );

  @override
  String get name => _on.name;
  @override
  bool get isNativeMpv => _on.isNativeMpv;
  @override
  Duration get duration => _on.duration;
  @override
  Future<void> open(Media media, {bool play = true}) =>
      _on.open(media, play: play);
  @override
  Future<void> play() => _on.play();
  @override
  Future<void> pause() => _on.pause();
  @override
  Future<void> playOrPause() => _on.playOrPause();
  @override
  Future<void> stop() => _on.stop();
  @override
  Future<void> seek(Duration d) => _on.seek(d);
  @override
  Future<void> setVolume(double v) => _on.setVolume(_volume = v);
  @override
  Future<void> setRate(double r) => _on.setRate(_rate = r);
  @override
  Future<void> setProperty(String name, String value) {
    _props[name] = value;
    return _on.setProperty(name, value);
  }

  @override
  Future<String?> getProperty(String name) => _on.getProperty(name);

  @override
  Future<void> dispose() async {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    for (final e in _live.values) {
      await e.dispose();
    }
    await _playing.close();
    await _position.close();
    await _duration.close();
    await _buffering.close();
    await _completed.close();
    await _error.close();
    await _buffer.close();
  }
}

class EngineStreams {
  EngineStreams({
    required this.playing,
    required this.position,
    required this.duration,
    required this.buffering,
    required this.completed,
    required this.error,
    this.buffer = const Stream.empty(),
  });
  final Stream<bool> playing;
  final Stream<Duration> position;
  final Stream<Duration> duration;
  final Stream<bool> buffering;
  final Stream<bool> completed;
  final Stream<String> error;

  /// Hasta dónde está cargado el audio (los motores que lo informan).
  final Stream<Duration> buffer;
}

/// mpv vía media_kit (motor de siempre).
class MpvEngine implements AudioEngine {
  MpvEngine([Player? p])
    : player =
          p ??
          Player(configuration: const PlayerConfiguration(title: 'Sonora'));
  final Player player;

  @override
  String get name => 'mpv';

  @override
  bool get isNativeMpv => player.platform is NativePlayer;

  @override
  late final EngineStreams stream = EngineStreams(
    playing: player.stream.playing,
    position: player.stream.position,
    duration: player.stream.duration,
    buffering: player.stream.buffering,
    completed: player.stream.completed,
    error: player.stream.error,
    buffer: player.stream.buffer,
  );

  @override
  Duration get duration => player.state.duration;

  @override
  Future<void> open(Media media, {bool play = true}) =>
      player.open(media, play: play);
  @override
  Future<void> play() => player.play();
  @override
  Future<void> pause() => player.pause();
  @override
  Future<void> playOrPause() => player.playOrPause();
  @override
  Future<void> stop() => player.stop();
  @override
  Future<void> seek(Duration d) => player.seek(d);
  @override
  Future<void> setVolume(double v) => player.setVolume(v);
  @override
  Future<void> setRate(double r) => player.setRate(r);

  @override
  Future<void> setProperty(String name, String value) async {
    final p = player.platform;
    // dynamic: en web NativePlayer es un stub sin setProperty.
    if (p is NativePlayer) await (p as dynamic).setProperty(name, value);
  }

  @override
  Future<String?> getProperty(String name) async {
    final p = player.platform;
    if (p is NativePlayer) {
      return await (p as dynamic).getProperty(name) as String;
    }
    return null;
  }

  @override
  Future<void> dispose() => player.dispose();
}

/// ExoPlayer (Media3) en Android, vía canal de plataforma.
///
/// Mismo comportamiento que [MpvEngine] para el controlador. El
/// ecualizador se traduce de la cadena `af` de mpv a las bandas del
/// ecualizador del sistema (android.media.audiofx).
class ExoEngine implements AudioEngine {
  ExoEngine() {
    _events = _ev.receiveBroadcastStream().listen(
      _onEvent,
      onError: (e) {
        _error.add('$e');
      },
    );
    _ch.invokeMethod('init').catchError((e) {
      Diag.log('exo: init falló ($e)');
    });
  }

  static const _ch = MethodChannel('sonora/exo');
  static const _ev = EventChannel('sonora/exo/events');
  StreamSubscription? _events;

  final _playing = StreamController<bool>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration>.broadcast();
  final _buffering = StreamController<bool>.broadcast();
  final _completed = StreamController<bool>.broadcast();
  final _error = StreamController<String>.broadcast();
  final _buffer = StreamController<Duration>.broadcast();

  bool _isPlaying = false;
  Duration _dur = Duration.zero;
  String? _ua;
  List<double>? _centers;

  @override
  String get name => 'ExoPlayer';

  @override
  bool get isNativeMpv => false;

  @override
  late final EngineStreams stream = EngineStreams(
    playing: _playing.stream,
    position: _position.stream,
    duration: _duration.stream,
    buffering: _buffering.stream,
    completed: _completed.stream,
    error: _error.stream,
    buffer: _buffer.stream,
  );

  @override
  Duration get duration => _dur;

  void _onEvent(dynamic e) {
    if (e is! Map) return;
    switch (e['t']) {
      case 'playing':
        _isPlaying = e['v'] == true;
        _playing.add(_isPlaying);
      case 'pos':
        _position.add(Duration(milliseconds: (e['v'] as num).toInt()));
      case 'buf':
        _buffer.add(Duration(milliseconds: (e['v'] as num).toInt()));
      case 'dur':
        final d = Duration(milliseconds: (e['v'] as num).toInt());
        if (d != _dur) {
          _dur = d;
          _duration.add(d);
        }
      case 'buffering':
        _buffering.add(e['v'] == true);
      case 'completed':
        _completed.add(e['v'] == true);
      case 'log':
        Diag.log('exo: ${e['v']}');
      case 'error':
        _error.add('${e['v']}');
    }
  }

  @override
  Future<void> open(Media media, {bool play = true}) async {
    _dur = Duration.zero;
    final headers = <String, String>{...?media.httpHeaders};
    if (_ua != null) headers.putIfAbsent('User-Agent', () => _ua!);
    await _ch.invokeMethod('open', {
      'url': media.uri,
      'headers': headers,
      'play': play,
    });
  }

  @override
  Future<void> play() => _ch.invokeMethod('play');
  @override
  Future<void> pause() => _ch.invokeMethod('pause');
  @override
  Future<void> playOrPause() => _isPlaying ? pause() : play();
  @override
  Future<void> stop() => _ch.invokeMethod('stop');
  @override
  Future<void> seek(Duration d) =>
      _ch.invokeMethod('seek', {'ms': d.inMilliseconds});
  @override
  Future<void> setVolume(double v) =>
      _ch.invokeMethod('volume', {'v': v.clamp(0, 200)});
  @override
  Future<void> setRate(double r) => _ch.invokeMethod('rate', {'v': r});

  @override
  Future<void> setProperty(String name, String value) async {
    switch (name) {
      case 'user-agent':
        _ua = value;
      case 'pitch':
        await _ch.invokeMethod('pitch', {'v': double.tryParse(value) ?? 1});
      case 'af':
        _centers ??= [
          for (final c
              in await _ch.invokeListMethod<num>('eqCenters') ?? const <num>[])
            c.toDouble(),
        ];
        await _ch.invokeMethod('eq', {
          'gains': foldToDeviceBands(parseMpvEqualizer(value), _centers!),
        });
      default:
        break; // volume-max, network-timeout…: no aplican a ExoPlayer.
    }
  }

  @override
  Future<String?> getProperty(String name) async => name == 'effects'
      ? '${await _ch.invokeMethod<bool>('hasEffects')}'
      : null;

  @override
  Future<void> dispose() async {
    await _events?.cancel();
    await _ch.invokeMethod('dispose');
    for (final c in [_playing, _position, _duration, _buffering, _completed]) {
      await c.close();
    }
    await _buffer.close();
    await _error.close();
  }
}

/// Convierte la cadena `af` de mpv
/// (`lavfi=[equalizer=f=31:width_type=o:w=1:g=3.0],…`) en pares
/// `[frecuencia Hz, ganancia dB]` para el ecualizador del sistema.
List<List<double>> parseMpvEqualizer(String af) {
  final out = <List<double>>[];
  final re = RegExp(r'equalizer=f=([\d.]+)[^\]]*?:g=(-?[\d.]+)');
  for (final m in re.allMatches(af)) {
    final f = double.tryParse(m.group(1)!);
    final g = double.tryParse(m.group(2)!);
    if (f != null && g != null && g != 0) out.add([f, g]);
  }
  return out;
}

/// Suma las ganancias [bands] (Hz, dB) en las bandas del equipo
/// [centers] (Hz), por cercanía logarítmica. Recorta a ±[maxDb].
List<double> foldToDeviceBands(
  List<List<double>> bands,
  List<double> centers, {
  double maxDb = 12,
}) {
  final out = List<double>.filled(centers.length, 0);
  if (centers.isEmpty) return out;
  for (final b in bands) {
    var best = 0;
    var bestD = double.infinity;
    for (var i = 0; i < centers.length; i++) {
      final d = (math.log(b[0]) - math.log(centers[i])).abs();
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    out[best] += b[1];
  }
  return [for (final g in out) g.clamp(-maxDb, maxDb).toDouble()];
}
