import 'dart:math' as math;

/// Cálculos puros de audio (probados en test/audio_math_test.dart).
class AudioMath {
  /// Destino de «anterior»: null = canción anterior; si no, posición a la
  /// que ir dentro de la actual (inicio o capítulo).
  static Duration? previousTarget({
    required Duration position,
    required List<Duration> chapters,
    required bool hasPrevious,
    required bool doublePress,
  }) {
    const grace = Duration(seconds: 3);
    if (chapters.length > 1) {
      // Capítulo actual: el último que empezó antes de la posición.
      final cur = chapters.lastIndexWhere((c) => c <= position);
      if (cur > 0) {
        final inside = position - chapters[cur];
        return inside > grace ? chapters[cur] : chapters[cur - 1];
      }
    }
    if (!hasPrevious) return Duration.zero;
    if (doublePress) return null;
    return position > grace ? Duration.zero : null;
  }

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
  /// [outSec]: el del final, si es distinto.
  static double fadeFactor(
    Duration pos,
    Duration total,
    double fadeSec, [
    double? outSec,
  ]) {
    final ms = fadeSec * 1000, out = (outSec ?? fadeSec) * 1000;
    if ((ms <= 0 && out <= 0) || total <= Duration.zero) return 1;
    final p = pos.inMilliseconds.toDouble();
    final left = (total.inMilliseconds - p).toDouble();
    var f = 1.0;
    if (p < ms) f = math.min(f, p / ms);
    if (left < out) f = math.min(f, left / out);
    f = f.clamp(0.0, 1.0);
    return math.sin(f * math.pi / 2);
  }

  /// Cuántos segundos del final toca el reproductor de cola (0 = no se
  /// usa): con fundido, lo que dura el fundido; sin fundido pero sin
  /// silencio, 4 s para cubrir la carga de la siguiente.
  static double tailLead(double crossfadeSec, bool gapless) =>
      crossfadeSec > 0 ? crossfadeSec : (gapless ? 4 : 0);

  /// Fundido inteligente (plan 2 · 05.30) para pasar de una canción a otra.
  ///
  /// Dos temas seguidos del mismo disco van pegados, como los grabó el
  /// artista. Entre estilos muy distintos (o en música tranquila) el fundido
  /// largo suena a error: se acorta. [a] y [b] son los estilos que deduce el
  /// ecualizador automático; null = no se sabe.
  static double smartFade(
    double base, {
    required bool sameAlbum,
    String? a,
    String? b,
  }) {
    if (base <= 0 || sameAlbum) return 0;
    const calm = {'Clásica', 'Jazz', 'Acústico', 'Voz'};
    if (a == null || b == null) return base;
    if (calm.contains(a) || calm.contains(b)) return math.min(base, 3);
    return a == b ? base : math.min(base, math.max(2, base / 2));
  }

  /// Volumen de un disco: el promedio de sus canciones (en energía), así la
  /// balada sigue más suave que el tema fuerte de al lado.
  static double? albumLoudness(Iterable<double?> dbs) {
    final l = [for (final d in dbs) ?d];
    if (l.isEmpty) return null;
    final e = l.fold(0.0, (s, d) => s + math.pow(10, d / 10)) / l.length;
    return 10 * math.log(e) / math.ln10;
  }

  /// Fase del relevo según la posición: 0 nada, 1 preparar la cola
  /// (8 s antes), 2 pasar a la siguiente. Solo en canciones de 30 s o más.
  static int handoffPhase(Duration pos, Duration total, double lead) {
    if (lead <= 0 || total < const Duration(seconds: 30)) return 0;
    final left = (total - pos).inMilliseconds / 1000;
    if (left <= lead) return 2;
    if (left <= lead + 8) return 1;
    return 0;
  }

  /// Cortes seguidos que se intentan retomar antes de rendirse.
  static const maxDrops = 6;

  /// ¿El audio se cortó a mitad de canción (y no es el final de verdad)?
  /// [total] = duración real (o la de los datos si aún no se sabe).
  static bool isMidSongDrop({
    required Duration position,
    required Duration total,
    required int drops,
  }) =>
      drops < maxDrops &&
      total > const Duration(seconds: 30) &&
      position > const Duration(seconds: 2) &&
      position < total - const Duration(seconds: 5);
}
