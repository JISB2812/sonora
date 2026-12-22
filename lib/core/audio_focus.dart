import 'dart:async';

import 'package:audio_session/audio_session.dart';

import 'diag.dart';
import 'platform.dart';
import 'player_controller.dart';

/// Pausa inteligente (plan 2 · 01.30): pausa con llamadas, alarmas u otra app
/// que pide el audio, y al desconectar auriculares; si fue algo pasajero
/// (llamada, aviso), retoma sola al terminar.
class AudioFocus {
  AudioFocus(this.player);

  final PlayerController player;
  final _subs = <StreamSubscription<Object?>>[];
  AudioSession? _session;
  bool _resumeAfter = false;

  /// Qué hacer ante una interrupción: (pausar, retomar al final).
  static (bool, bool) decide(AudioInterruptionType type, bool playing) =>
      switch (type) {
        AudioInterruptionType.duck => (false, false),
        AudioInterruptionType.pause => (playing, playing),
        AudioInterruptionType.unknown => (playing, false),
      };

  Future<void> start() async {
    if (!isAndroid) return;
    try {
      final s = await AudioSession.instance;
      _session = s;
      await s.configure(const AudioSessionConfiguration.music());
      _subs.add(
        s.interruptionEventStream.listen((e) {
          if (e.begin) {
            final (pause, resume) = decide(e.type, _here);
            if (pause) {
              _resumeAfter = resume;
              Diag.log('audio: interrupción (${e.type.name}), pausa');
              player.pause();
            }
          } else if (_resumeAfter) {
            _resumeAfter = false;
            player.play();
          }
        }),
      );
      _subs.add(
        s.becomingNoisyEventStream.listen((_) {
          _resumeAfter = false;
          if (_here) player.pause();
        }),
      );
      player.addListener(_sync);
    } catch (e) {
      Diag.log('audio: sin manejo de interrupciones ($e)');
    }
  }

  bool _active = false;

  /// Suena en este equipo. Si se controla la TV desde el celular, una llamada
  /// al celular no tiene que pausar la TV.
  bool get _here => !player.isRemote && player.active;

  /// Pide el audio al empezar a sonar (las otras apps de música se pausan).
  void _sync() {
    final want = _here;
    if (want == _active) return;
    _active = want;
    if (want) _session?.setActive(true);
  }

  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    player.removeListener(_sync);
  }
}
