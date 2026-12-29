import 'diag.dart';

/// Qué está haciendo el reproductor (plan 2 · 05.39).
enum PlayerPhase {
  /// Nada cargado (o una sesión recuperada que todavía no se abrió).
  idle('en reposo'),

  /// Consiguiendo la dirección del audio.
  resolving('buscando la canción'),

  /// El motor está abriendo el audio.
  loading('cargando'),
  playing('sonando'),
  paused('en pausa'),

  /// Se cortó a mitad de canción y se está retomando.
  dropped('retomando tras un corte'),

  /// Espera algo para seguir: la red, a YouTube o la canción que viene.
  waiting('en espera'),

  /// No se pudo cargar: queda lista para reintentar.
  failed('con error');

  const PlayerPhase(this.label);
  final String label;

  bool get isLoading => this == resolving || this == loading;

  /// Va a sonar sola, sin que nadie toque nada.
  bool get isBusy => isLoading || this == dropped || this == waiting;
}

/// Máquina de estados del reproductor: un solo lugar que dice en qué anda y
/// qué pasos tienen sentido. Un paso que no está en la tabla no traba la
/// música (se aplica igual), pero queda en el registro para encontrarlo.
class PlayerMachine {
  PlayerPhase _phase = PlayerPhase.idle;
  PlayerPhase get phase => _phase;

  /// Pasos fuera de la tabla (las pruebas exigen que quede vacía).
  final List<(PlayerPhase, PlayerPhase)> illegal = [];

  /// Últimos pasos, para el registro técnico.
  final List<PlayerPhase> trail = [PlayerPhase.idle];

  static const Map<PlayerPhase, Set<PlayerPhase>> table = {
    PlayerPhase.idle: {PlayerPhase.resolving},
    PlayerPhase.resolving: {
      PlayerPhase.loading,
      PlayerPhase.paused,
      PlayerPhase.waiting,
      PlayerPhase.failed,
      PlayerPhase.idle,
    },
    PlayerPhase.loading: {
      PlayerPhase.playing,
      PlayerPhase.paused,
      PlayerPhase.resolving,
      PlayerPhase.dropped,
      PlayerPhase.waiting,
      PlayerPhase.failed,
      PlayerPhase.idle,
    },
    PlayerPhase.playing: {
      PlayerPhase.paused,
      PlayerPhase.resolving,
      PlayerPhase.loading,
      PlayerPhase.dropped,
      PlayerPhase.waiting,
      PlayerPhase.failed,
      PlayerPhase.idle,
    },
    PlayerPhase.paused: {
      PlayerPhase.playing,
      PlayerPhase.resolving,
      PlayerPhase.loading,
      PlayerPhase.dropped,
      PlayerPhase.waiting,
      PlayerPhase.failed,
      PlayerPhase.idle,
    },
    PlayerPhase.dropped: {
      PlayerPhase.resolving,
      PlayerPhase.paused,
      PlayerPhase.waiting,
      PlayerPhase.failed,
      PlayerPhase.idle,
    },
    PlayerPhase.waiting: {
      PlayerPhase.resolving,
      PlayerPhase.paused,
      PlayerPhase.failed,
      PlayerPhase.idle,
    },
    PlayerPhase.failed: {
      PlayerPhase.resolving,
      PlayerPhase.paused,
      PlayerPhase.waiting,
      PlayerPhase.idle,
    },
  };

  static bool allowed(PlayerPhase from, PlayerPhase to) =>
      from == to || table[from]!.contains(to);

  /// Pasa a [to]. Devuelve si hubo cambio.
  bool go(PlayerPhase to) {
    final from = _phase;
    if (from == to) return false;
    if (!allowed(from, to)) {
      illegal.add((from, to));
      if (illegal.length > 20) illegal.removeAt(0);
      Diag.log('reproductor: paso raro, de ${from.label} a ${to.label}');
    }
    _phase = to;
    trail.add(to);
    if (trail.length > 30) trail.removeAt(0);
    return true;
  }
}
