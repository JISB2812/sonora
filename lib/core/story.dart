import 'models.dart';

/// Textos generados a partir de lo escuchado (plan 2 · 11.30 y 11.39).
class Story {
  /// Subtítulo de un mix según sus artistas: «Soda Stereo, Cerati y 12 más».
  static String mixSubtitle(List<Track> tracks, {String empty = ''}) {
    final count = <String, int>{};
    for (final t in tracks) {
      final a = t.artist.trim();
      if (a.isNotEmpty) count[a] = (count[a] ?? 0) + 1;
    }
    if (count.isEmpty) return empty;
    final top = count.keys.toList()
      ..sort((a, b) => count[b]!.compareTo(count[a]!));
    final rest = top.length - 2;
    if (top.length == 1) return top.first;
    if (rest <= 0) return '${top[0]} y ${top[1]}';
    return '${top[0]}, ${top[1]} y $rest más';
  }

  /// Frases para la pantalla de estadísticas, en voseo y sin jerga.
  static List<String> statsLines({
    required int plays,
    required int listenSec,
    required List<(String, int)> topArtists,
    required int favorites,
    required int skips,
  }) {
    if (plays == 0) return const [];
    final out = <String>[];
    final h = listenSec / 3600;
    if (h >= 1) {
      // Una película ≈ 2 h; un viaje Buenos Aires–Córdoba ≈ 9 h en auto.
      final movies = (h / 2).floor();
      out.add(
        h >= 9
            ? 'Escuchaste ${h.round()} horas de música: más que un viaje en '
                  'auto de Buenos Aires a Córdoba.'
            : movies >= 1
            ? 'Escuchaste ${h.round()} horas de música, como $movies '
                  '${movies == 1 ? 'película' : 'películas'} seguidas.'
            : 'Llevás más de una hora de música escuchada.',
      );
    }
    if (topArtists.isNotEmpty) {
      final (a, n) = topArtists.first;
      final pct = (100 * n / plays).round();
      out.add(
        pct >= 20
            ? '$a es tu artista: $pct % de lo que escuchás.'
            : 'Tu artista más escuchado es $a, con $n reproducciones.',
      );
    }
    if (topArtists.length >= 5) {
      out.add(
        'Variás bastante: tenés ${topArtists.length} artistas en tu top.',
      );
    }
    final skipPct = (100 * skips / plays).round();
    if (plays >= 20) {
      out.add(
        skipPct <= 10
            ? 'Casi no saltás canciones: sabés lo que querés escuchar.'
            : skipPct >= 40
            ? 'Saltás $skipPct % de las canciones: probá los mixes «Para ahora».'
            : 'Saltás una de cada ${(plays / (skips == 0 ? 1 : skips)).round()} canciones.',
      );
    }
    if (favorites > 0) {
      out.add(
        favorites == 1
            ? 'Tenés 1 canción favorita.'
            : 'Guardaste $favorites canciones en favoritas.',
      );
    }
    return out;
  }
}
