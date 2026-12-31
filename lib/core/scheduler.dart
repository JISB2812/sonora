import 'dart:async';

import 'package:flutter/foundation.dart';

import 'diag.dart';
import 'net_status.dart';
import 'power.dart';

/// Importancia de una tarea: lo que alguien espera va antes que la limpieza.
enum TaskPriority { high, normal, low }

class ScheduledTask {
  ScheduledTask(
    this.name,
    this.every,
    this.run, {
    this.priority = TaskPriority.normal,
    this.needsNet = false,
    this.light = false,
    this.savingFactor = 1,
    this.pauseWhenSaving = false,
    required this.next,
  });

  final String name;
  final Duration every;
  final FutureOr<void> Function() run;
  final TaskPriority priority;
  final bool needsNet;

  /// No hace fila (avisos de red que duran milisegundos).
  final bool light;

  /// Con poca batería se espacia tantas veces, o se saltea.
  final int savingFactor;
  final bool pauseWhenSaving;

  DateTime next;
  bool running = false;
  int runs = 0, fails = 0;
}

/// Un solo planificador para todo lo periódico (plan 2 · 05.31). Antes cada
/// parte tenía su reloj y podían coincidir una descarga, un respaldo y una
/// actualización. Acá las tareas pesadas van de a una, por importancia, y se
/// tienen en cuenta la batería y la red.
class Scheduler {
  Scheduler({DateTime Function()? now}) : _now = now ?? DateTime.now;
  static final Scheduler instance = Scheduler();

  final DateTime Function() _now;
  final Map<String, ScheduledTask> tasks = {};
  Timer? _timer;
  bool _busy = false, _stopped = false;

  static bool Function() online = () => NetStatus.last;

  /// Agrega (o reemplaza) una tarea. [first]: espera hasta la primera vez.
  void add(
    String name,
    Duration every,
    FutureOr<void> Function() run, {
    Duration? first,
    TaskPriority priority = TaskPriority.normal,
    bool needsNet = false,
    bool light = false,
    int savingFactor = 1,
    bool pauseWhenSaving = false,
  }) {
    tasks[name] = ScheduledTask(
      name,
      every,
      run,
      priority: priority,
      needsNet: needsNet,
      light: light,
      savingFactor: savingFactor,
      pauseWhenSaving: pauseWhenSaving,
      next: _now().add(first ?? every),
    );
    _arm();
  }

  void remove(String name) {
    tasks.remove(name);
    _arm();
  }

  /// Adelanta una tarea para dentro de [d] (si ya iba antes, no cambia).
  void soon(String name, [Duration d = Duration.zero]) {
    final t = tasks[name];
    if (t == null) return;
    final at = _now().add(d);
    if (at.isBefore(t.next)) t.next = at;
    _arm();
  }

  void stop() {
    _stopped = true;
    _timer?.cancel();
    _timer = null;
    tasks.clear();
  }

  /// Vuelve a aceptar tareas después de [stop] (un arranque que falló y se
  /// reintenta sin cerrar la app).
  void restart() {
    _stopped = false;
    _arm();
  }

  bool _can(ScheduledTask t) =>
      !(t.needsNet && !online()) && !(t.pauseWhenSaving && Power.saving.value);

  /// Tareas que ya les toca, la más importante primero.
  @visibleForTesting
  List<ScheduledTask> due() {
    final now = _now();
    return [
      for (final t in tasks.values)
        if (!t.running && !t.next.isAfter(now) && _can(t)) t,
    ]..sort((a, b) {
      final p = a.priority.index.compareTo(b.priority.index);
      return p != 0 ? p : a.next.compareTo(b.next);
    });
  }

  void _arm() {
    if (_stopped) return;
    _timer?.cancel();
    _timer = null;
    DateTime? at;
    for (final t in tasks.values) {
      if (t.running || (_busy && !t.light)) continue;
      if (at == null || t.next.isBefore(at)) at = t.next;
    }
    if (at == null) return;
    var wait = at.difference(_now());
    // Le toca pero espera la red o la batería: se mira cada 10 s.
    if (wait <= Duration.zero) {
      wait = due().any((t) => t.light || !_busy)
          ? Duration.zero
          : const Duration(seconds: 10);
    }
    _timer = Timer(wait, tick);
  }

  /// Corre lo que toca. Las pesadas, de a una.
  @visibleForTesting
  Future<void> tick() async {
    _timer?.cancel();
    final jobs = <Future<void>>[];
    for (final t in due()) {
      if (t.light) {
        jobs.add(_run(t));
      } else if (!_busy) {
        _busy = true;
        jobs.add(
          _run(t).whenComplete(() {
            _busy = false;
            _arm();
          }),
        );
      }
    }
    _arm();
    await Future.wait(jobs);
  }

  Future<void> _run(ScheduledTask t) async {
    t.running = true;
    // Se cuenta desde que empieza: una tarea larga no se atrasa cada vez más.
    final gap = Power.saving.value ? t.every * t.savingFactor : t.every;
    t.next = _now().add(gap);
    try {
      await t.run();
      t.runs++;
    } catch (e) {
      t.fails++;
      Diag.log('tareas: ${t.name} falló ($e)');
    } finally {
      t.running = false;
      if (t.light) _arm();
    }
  }
}
