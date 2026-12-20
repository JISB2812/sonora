import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'diag.dart';

/// Animaciones reducidas en equipos lentos (plan 2 · 03.60): mide los
/// primeros segundos de cuadros y, si la mayoría tarda más de lo que da
/// una pantalla a 60 Hz, apaga las animaciones decorativas como si el
/// sistema pidiera «reducir movimiento».
class PerfProbe {
  static final lowEnd = ValueNotifier<bool>(false);

  /// ¿Equipo lento? [frameUs]: duración total (build + raster) por cuadro.
  /// Hacen falta 30 cuadros; lento = mediana > 20 ms o p90 > 40 ms.
  static bool judge(List<int> frameUs) {
    if (frameUs.length < 30) return false;
    final s = [...frameUs]..sort();
    final med = s[s.length ~/ 2];
    final p90 = s[(s.length * 0.9).floor().clamp(0, s.length - 1)];
    return med > 20000 || p90 > 40000;
  }

  static bool _started = false;

  /// Empieza a medir [window] después del primer cuadro (una vez).
  static void start({Duration window = const Duration(seconds: 5)}) {
    if (_started) return;
    _started = true;
    final us = <int>[];
    void cb(List<FrameTiming> t) {
      for (final f in t) {
        us.add(f.totalSpan.inMicroseconds);
      }
    }

    SchedulerBinding.instance.addTimingsCallback(cb);
    Future<void>.delayed(window, () {
      SchedulerBinding.instance.removeTimingsCallback(cb);
      lowEnd.value = judge(us);
      if (us.isNotEmpty) {
        Diag.log(
          'rendimiento: ${us.length} cuadros, '
          '${lowEnd.value ? 'equipo lento → animaciones reducidas' : 'fluido'}',
        );
      }
    });
  }
}
