import 'package:flutter/scheduler.dart';

import 'diag.dart';

/// Cuenta los cuadros lentos de la sesión (plan 2 · 03.59) y deja un
/// resumen en el registro técnico al cerrar o cada [every] cuadros, para
/// saber si una TV o una PC se traba sin tener que medirla a mano.
class JankMeter {
  JankMeter._();
  static final instance = JankMeter._();

  /// Un cuadro es lento si tarda más que esto entre armar y dibujar.
  static const slow = Duration(microseconds: 16700);

  /// Uno muy lento se nota como un tirón.
  static const verySlow = Duration(milliseconds: 50);

  int frames = 0;
  int slowFrames = 0;
  int verySlowFrames = 0;
  Duration worst = Duration.zero;
  bool _on = false;

  void start() {
    if (_on) return;
    _on = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void stop() {
    if (!_on) return;
    _on = false;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    report();
  }

  void _onTimings(List<FrameTiming> list) =>
      record([for (final t in list) t.totalSpan]);

  /// Suma cuadros medidos (público para las pruebas).
  void record(Iterable<Duration> spans) {
    for (final d in spans) {
      frames++;
      if (d > slow) slowFrames++;
      if (d > verySlow) verySlowFrames++;
      if (d > worst) worst = d;
    }
  }

  /// Parte de los cuadros que fueron lentos, de 0 a 1.
  double get slowShare => frames == 0 ? 0 : slowFrames / frames;

  String summary() =>
      'cuadros: $frames, lentos ${(slowShare * 100).toStringAsFixed(1)} %, '
      'tirones $verySlowFrames, peor ${worst.inMilliseconds} ms';

  void report() {
    if (frames == 0) return;
    Diag.log(
      summary(),
      level: slowShare > 0.1 ? DiagLevel.aviso : DiagLevel.info,
      module: 'fluidez',
    );
  }

  void reset() {
    frames = slowFrames = verySlowFrames = 0;
    worst = Duration.zero;
  }
}
