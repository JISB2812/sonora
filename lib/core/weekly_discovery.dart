import 'dart:convert';

import 'library.dart';
import 'scheduler.dart';
import 'models.dart';
import 'music_source.dart';

/// Descubrimiento semanal (plan 2 · 01.42): cada semana, hasta 30 canciones
/// que el perfil nunca escuchó, sacadas de las radios de sus artistas más
/// escuchados de los últimos 3 meses. Se arma una vez por semana (cambia el
/// lunes) y queda guardada.
class WeeklyDiscovery {
  WeeklyDiscovery._();

  static const size = 30;
  static const perArtist = 2;
  static const seeds = 5;
  static const _key = 'discover';

  /// Semana ISO («2026-W53»): empieza el lunes.
  static String weekKey(DateTime d) {
    final day = DateTime.utc(d.year, d.month, d.day);
    // El jueves de esta semana decide el año.
    final thursday = day.add(Duration(days: 4 - day.weekday));
    final first = DateTime.utc(thursday.year);
    final week = thursday.difference(first).inDays ~/ 7 + 1;
    return '${thursday.year}-W${week.toString().padLeft(2, '0')}';
  }

  /// Elige de las [radios] (una por artista semilla), turnándose entre ellas,
  /// sin repetir lo [known] y con pocas de cada artista.
  static List<Track> pick(
    List<List<Track>> radios, {
    required Set<String> known,
    Set<String> seedArtists = const {},
    int max = size,
  }) {
    final out = <Track>[];
    final ids = <String>{};
    final titles = <String>{};
    final byArtist = <String, int>{};
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\W+'), '');
    final lists = [for (final r in radios) List.of(r)];
    var progress = true;
    while (out.length < max && progress) {
      progress = false;
      for (final r in lists) {
        while (r.isNotEmpty) {
          final t = r.removeAt(0);
          final a = norm(t.artist);
          final title = '$a|${norm(t.title)}';
          if (!t.isSong ||
              known.contains(t.id) ||
              !ids.add(t.id) ||
              !titles.add(title) ||
              (byArtist[a] ?? 0) >= perArtist ||
              // Lo nuevo es de otros artistas, no de los que ya escucha.
              seedArtists.contains(a)) {
            continue;
          }
          byArtist[a] = (byArtist[a] ?? 0) + 1;
          out.add(t);
          progress = true;
          break;
        }
        if (out.length >= max) break;
      }
    }
    return out;
  }

  /// ¿Ya está armada la de esta semana para la persona actual?
  static bool ready(Library lib, {DateTime? now}) {
    final p = lib.current;
    if (p == null) return false;
    try {
      final raw = lib.db.get(p.id, _key);
      if (raw == null) return false;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return j['w'] == weekKey(now ?? DateTime.now());
    } catch (_) {
      return false;
    }
  }

  /// Tarea de fondo (plan 2 · 05.44): arma la de la semana antes de que
  /// alguien la abra, con internet y sin ahorro de batería, para que al
  /// tocarla ya esté. Devuelve true si la armó.
  static Future<bool> prepare(Library lib, MusicSource source) async {
    if (lib.totalPlays == 0 || ready(lib)) return false;
    final l = await of(lib, source);
    return l.isNotEmpty;
  }

  static void schedule(Library lib, MusicSource source) =>
      Scheduler.instance.add(
        'descubrimiento',
        const Duration(hours: 6),
        () => prepare(lib, source),
        first: const Duration(minutes: 3),
        priority: TaskPriority.low,
        needsNet: true,
        pauseWhenSaving: true,
      );

  /// La de esta semana: la guardada, o una nueva si cambió la semana.
  static Future<List<Track>> of(
    Library lib,
    MusicSource source, {
    DateTime? now,
  }) async {
    final p = lib.current;
    if (p == null) return const [];
    final at = now ?? DateTime.now();
    final week = weekKey(at);
    try {
      final raw = lib.db.get(p.id, _key);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        if (j['w'] == week) {
          return [
            for (final t in j['tracks'] as List)
              Track.fromJson((t as Map).cast<String, dynamic>()),
          ];
        }
      }
    } catch (_) {}
    final top = lib.topTracks(
      since: at.subtract(const Duration(days: 90)),
      limit: 20,
    );
    final chosen = <Track>[];
    final artists = <String>{};
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\W+'), '');
    for (final (t, _) in top) {
      if (chosen.length >= seeds) break;
      if (t.isSong && artists.add(norm(t.artist))) chosen.add(t);
    }
    if (chosen.isEmpty) return const [];
    final radios = await Future.wait([
      for (final t in chosen)
        source.relatedCached(t).catchError((Object _) => <Track>[]),
    ]);
    final known = {
      ...lib.playsByTrack().keys,
      for (final t in lib.favorites) t.id,
    };
    var list = pick(radios, known: known, seedArtists: artists);
    // Con pocas de artistas nuevos, se suman también de los que ya escucha.
    if (list.length < 10) list = pick(radios, known: known);
    // Sin red no se guarda una vacía: se vuelve a probar la próxima vez.
    if (list.isNotEmpty) {
      lib.db.set(
        p.id,
        _key,
        jsonEncode({
          'w': week,
          'tracks': [for (final t in list) t.toJson()],
        }),
      );
    }
    return list;
  }
}
