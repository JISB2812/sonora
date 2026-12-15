import 'dart:math' as math;

/// Cálculos puros de audio (probados en test/audio_math_test.dart).
class AudioMath {
  /// Ganancia (factor lineal) para igualar el volumen entre canciones.
  /// [loudnessDb] es lo que YouTube informa: positivo = más fuerte que la
  /// referencia (-14 LUFS). Se baja todo lo necesario y se sube como
  /// máximo +4 dB para no saturar.
  static double normalizeFactor(double? loudnessDb) {
    if (loudnessDb == null || loudnessDb.isNaN) return 1;
    final db = (-loudnessDb).clamp(-15.0, 4.0);
    return math.pow(10, db / 20).toDouble();
  }

  /// Momento en que caduca una URL de googlevideo (parámetro `expire`,
  /// segundos Unix). Null si no lo trae.
  static DateTime? urlExpiry(Uri url) {
    final e = int.tryParse(url.queryParameters['expire'] ?? '');
    if (e == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(e * 1000);
  }

  /// ¿Sigue sirviendo una URL guardada? Margen de 10 min por si la
  /// canción es larga; sin `expire` se confía 30 min.
  static bool urlStillValid(Uri url, DateTime savedAt, [DateTime? now]) {
    now ??= DateTime.now();
    final exp = urlExpiry(url);
    if (exp != null) {
      return exp.difference(now) > const Duration(minutes: 10);
    }
    return now.difference(savedAt) < const Duration(minutes: 30);
  }

  /// Factor de volumen del fundido: 0→1 en los primeros [fadeSec] segundos
  /// y 1→0 en los últimos. Curva de potencia igual (suena natural).
  static double fadeFactor(Duration pos, Duration total, double fadeSec) {
    if (fadeSec <= 0 || total <= Duration.zero) return 1;
    final ms = fadeSec * 1000;
    final p = pos.inMilliseconds.toDouble();
    final left = (total.inMilliseconds - p).toDouble();
    var f = 1.0;
    if (p < ms) f = math.min(f, p / ms);
    if (left < ms) f = math.min(f, left / ms);
    f = f.clamp(0.0, 1.0);
    return math.sin(f * math.pi / 2);
  }
}
