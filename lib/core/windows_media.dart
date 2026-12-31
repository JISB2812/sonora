import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'diag.dart';
import 'platform.dart';
import 'player_controller.dart';

/// Órdenes de las teclas multimedia. Con la ventana activa la misma tecla
/// puede llegar dos veces (por el teclado y por los controles de Windows):
/// la segunda, si llega enseguida, se ignora para no pausar y reanudar de
/// golpe.
class MediaCommands {
  MediaCommands(this.player, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final PlayerController player;
  final DateTime Function() _now;

  /// Una misma orden repetida dentro de este tiempo es la misma tecla.
  static const twin = Duration(milliseconds: 350);

  String? _last;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Ejecuta [name] ("play", "pause", "toggle", "next", "previous",
  /// "stop"). Devuelve false si era repetida o desconocida.
  bool run(String name) {
    final now = _now();
    final kind = name == 'play' || name == 'pause' ? 'toggle' : name;
    if (kind == _last && now.difference(_lastAt) < twin) return false;
    final action = switch (name) {
      'play' => player.play,
      'pause' || 'stop' => player.pause,
      'toggle' => player.togglePlay,
      'next' => player.next,
      'previous' => player.previous,
      _ => null,
    };
    if (action == null) return false;
    _last = kind;
    _lastAt = now;
    unawaited(action());
    return true;
  }

  /// La que usa la ventana (las teclas del teclado pasan por acá).
  static MediaCommands? current;
}

/// Controles multimedia de Windows (plan 2 · 04.38 y 07.27): las teclas de
/// reproducir, pausar, siguiente y anterior funcionan aunque Sonora esté
/// minimizada, el panel de volumen de Windows muestra qué suena y la
/// miniatura de la barra de tareas trae anterior, reproducir y siguiente
/// (04.50).
class WindowsMedia {
  WindowsMedia(this.player, this.commands);

  final PlayerController player;
  final MediaCommands commands;

  static const channel = MethodChannel('sonora/windows');

  /// Para las pruebas: funciona fuera de Windows.
  @visibleForTesting
  static bool forceSupported = false;

  static bool get supported => isWindows || forceSupported;

  Map<String, Object?>? _sent;
  bool _available = true;

  void start() {
    if (!supported) return;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'mediaButton' && call.arguments is String) {
        commands.run(call.arguments as String);
      }
      return null;
    });
    player.addListener(_push);
    _push();
  }

  void stop() {
    if (!supported) return;
    player.removeListener(_push);
    channel.setMethodCallHandler(null);
  }

  /// Lo que se muestra en Windows; null si no cambió desde el último envío.
  @visibleForTesting
  Map<String, Object?> state() {
    final t = player.current;
    final remote = player.isRemote;
    return {
      'active': t != null && !remote,
      'playing': player.active,
      'title': t?.title ?? '',
      'artist': t?.artist ?? '',
    };
  }

  void _push() {
    if (!_available) return;
    final s = state();
    final old = _sent;
    if (old != null && mapEquals(old, s)) return;
    _sent = s;
    channel
        .invokeMethod<bool>('media', s)
        .then(
          (ok) {
            if (ok == false) {
              _available = false;
              Diag.log('Windows: sin controles multimedia del sistema');
            }
          },
          onError: (Object e) {
            // Versión vieja del ejecutable o canal ausente: no se insiste.
            _available = false;
          },
        );
  }
}
