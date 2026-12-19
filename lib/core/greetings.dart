/// Saludos por momento (plan 2 · 11.29): 30 frases en voseo que rotan por
/// día, para que el Inicio no diga siempre lo mismo.
class Greetings {
  Greetings._();

  static const _byMoment = <String, List<String>>{
    'madrugada': [
      'Algo tranquilo para la madrugada',
      'La ciudad duerme, vos no',
      'Música bajita para estas horas',
      'Para los que siguen despiertos',
      'Silencio afuera, música adentro',
    ],
    'manana': [
      'Arrancá el día con tu música',
      'Un café y tus canciones',
      'Buena energía para empezar',
      'La mañana suena mejor así',
      'Para ponerte en marcha',
      'Lo tuyo, desde temprano',
    ],
    'mediodia': [
      'Una pausa con buena música',
      'Para el mediodía',
      'Recargá pilas con algo que te guste',
      'Tu música para la hora del almuerzo',
    ],
    'tarde': [
      'Tu banda sonora de la tarde',
      'Para seguir con la tarde',
      'Algo para acompañarte',
      'La tarde pide su música',
      'Ritmo para lo que estés haciendo',
      'Que la tarde no se haga larga',
    ],
    'noche': [
      'Música para cerrar el día',
      'Bajá un cambio',
      'Para la noche',
      'Lo que suena cuando se apaga el día',
      'Relajate, ya terminó la jornada',
    ],
    'finde': [
      'Finde a tu ritmo',
      'Sin apuro: es fin de semana',
      'Música de sábado y domingo',
      'Para disfrutar el finde',
    ],
  };

  static String momentOf(DateTime d) {
    final h = d.hour;
    final weekend = d.weekday >= DateTime.saturday;
    if (h < 6) return 'madrugada';
    if (weekend && h >= 10 && h < 20) return 'finde';
    if (h < 12) return 'manana';
    if (h < 15) return 'mediodia';
    if (h < 20) return 'tarde';
    return 'noche';
  }

  /// Subtítulo del Inicio: cambia con el momento y rota cada día.
  static String subtitle(DateTime d) {
    final l = _byMoment[momentOf(d)]!;
    final day = d.difference(DateTime(d.year)).inDays;
    return l[day % l.length];
  }

  static int get count =>
      _byMoment.values.fold(0, (a, l) => a + l.length);
}
