import 'library.dart';
import 'models.dart';

/// Recomendación principal del Inicio (plan 2 · 01.21 «Para ahora»).
///
/// Elige una canción semilla según la hora, el tipo de día y lo que esta
/// persona suele escuchar en ese momento; la radio automática sigue desde
/// ahí. Sin decidir nada: un toque y suena.
class ParaAhora {
  const ParaAhora(this.title, this.subtitle, this.seed, {this.label = ''});
  final String title;
  final String subtitle;
  final Track seed;

  /// Etiqueta corta en mayúsculas («VIERNES 19 H»).
  final String label;

  static const _days = [
    'LUNES',
    'MARTES',
    'MIÉRCOLES',
    'JUEVES',
    'VIERNES',
    'SÁBADO',
    'DOMINGO',
  ];

  /// Título del momento según día y hora.
  static (String, String) moment(DateTime now) {
    final h = now.hour;
    final d = now.weekday;
    final weekend = d >= DateTime.saturday;
    if (h < 6) return ('Madrugada tranquila', 'Para bajar un cambio');
    if (d == DateTime.friday && h >= 17) {
      return ('Previa del finde', 'Lo que suena en casa los viernes');
    }
    if (weekend && h < 12) {
      return ('Mañana de finde', 'Sin apuro, a tu ritmo');
    }
    if (weekend) return ('Finde a tu ritmo', 'Lo que más te gusta los findes');
    if (d == DateTime.monday && h < 12) {
      return ('Arranque de semana', 'Para empezar con energía');
    }
    if (h < 12) {
      return ('Arranque del día', 'Lo que solés escuchar a la mañana');
    }
    if (h < 19) return ('Tu tarde', 'Para acompañar lo que estés haciendo');
    return ('Para cerrar el día', 'Lo que escuchás a esta hora');
  }

  /// Recomendación para [now], o null si todavía no hay historial.
  static ParaAhora? of(DateTime now, Library lib) {
    final (title, sub) = moment(now);
    final label = '${_days[now.weekday - 1]} ${now.hour} H';
    final skips = lib.skipsByTrack();
    bool ok(Track t) => t.isSong && (skips[t.id] ?? 0) < 2;
    // 1) Lo que más escucha a esta hora en días parecidos.
    final atHour = lib.topTracksNow(now).map((e) => e.$1).where(ok).toList();
    // 2) Lo más escuchado del último mes. 3) Favoritas. 4) Historial.
    final pool = [
      ...atHour,
      ...lib
          .topTracks(since: now.subtract(const Duration(days: 30)), limit: 10)
          .map((e) => e.$1)
          .where(ok),
      ...lib.favorites.where(ok),
      ...lib.history.where(ok),
    ];
    if (pool.isEmpty) return null;
    // Rota la semilla cada hora para que no sea siempre la misma.
    final top = pool.take(5).toList();
    final seed = top[now.hour % top.length];
    return ParaAhora(
      title,
      atHour.isNotEmpty ? sub : 'Basado en lo que más escuchás',
      seed,
      label: label,
    );
  }
}
