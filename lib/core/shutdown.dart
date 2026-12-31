import 'dart:async';
import 'dart:io' show exit;

import 'diag.dart';

/// Apagado ordenado (plan 2 · 05.60): cierra puertos, proxy y base de datos
/// antes de salir, para que al reabrir (o al terminar de actualizar) el
/// puerto 47813 esté libre y no quede nada a medio escribir.
class Shutdown {
  static final _steps = <(String, FutureOr<void> Function())>[];
  static Future<void>? _running;

  /// Cada paso tiene este tiempo; si se cuelga, se sigue con el próximo.
  static const perStep = Duration(milliseconds: 800);

  /// Se cierran en el orden en que se agregan.
  static void add(String name, FutureOr<void> Function() close) =>
      _steps.add((name, close));

  /// Agrega un paso justo antes de [anchor] (o al final si no está).
  static void addBefore(
    String anchor,
    String name,
    FutureOr<void> Function() close,
  ) {
    final i = _steps.indexWhere((s) => s.$1 == anchor);
    _steps.insert(i < 0 ? _steps.length : i, (name, close));
  }

  /// Nombres de los pasos, en el orden en que se cierran.
  static List<String> get names => [for (final s in _steps) s.$1];

  static Future<void> run() => _running ??= _run();

  static Future<void> _run() async {
    final sw = Stopwatch()..start();
    for (final (name, close) in _steps) {
      try {
        await Future<void>.sync(close).timeout(perStep);
      } catch (e) {
        Diag.log('cierre: $name no terminó bien ($e)');
      }
    }
    Diag.log('cierre ordenado en ${sw.elapsedMilliseconds} ms');
    await Diag.flush();
  }

  static Future<Never> exitApp() async {
    await run();
    exit(0);
  }

  static void reset() {
    _steps.clear();
    _running = null;
  }
}
