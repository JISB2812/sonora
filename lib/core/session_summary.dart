import 'models.dart';

/// Una sesión de escucha: canciones seguidas, sin pausas de más de media
/// hora entre una y otra (plan 2 · 01.56).
class ListenSession {
  const ListenSession(this.start, this.end, this.songs);
  final DateTime start, end;
  final int songs;
  Duration get length => end.difference(start);

  /// Pausa que corta una sesión.
  static const gap = Duration(minutes: 30);

  /// La última sesión de [plays] (de la más nueva a la más vieja, como las
  /// da la base), o null si no hay.
  static ListenSession? last(List<(DateTime, Track)> plays) {
    if (plays.isEmpty) return null;
    final (newest, t0) = plays.first;
    var start = newest;
    var n = 1;
    final end = newest.add(
      Duration(seconds: t0.durationSec > 0 ? t0.durationSec : 180),
    );
    for (final (at, t) in plays.skip(1)) {
      final songEnd = at.add(
        Duration(seconds: t.durationSec > 0 ? t.durationSec : 180),
      );
      if (start.difference(songEnd) > gap) break;
      start = at;
      n++;
    }
    return ListenSession(start, end, n);
  }

  /// «Hoy · 42 min · 12 canciones».
  String describe(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(start.year, start.month, start.day);
    final ago = today.difference(day).inDays;
    final when = ago == 0
        ? 'Hoy'
        : ago == 1
        ? 'Ayer'
        : 'Hace $ago días';
    final m = length.inMinutes;
    final time = m >= 60
        ? '${m ~/ 60} h ${m % 60} min'
        : '${m < 1 ? 1 : m} min';
    return '$when · $time · $songs ${songs == 1 ? 'canción' : 'canciones'}';
  }
}
