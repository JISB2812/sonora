import 'dart:math';

import 'library.dart';
import 'models.dart';
import 'music_source.dart';

/// Señales del perfil para puntuar sugerencias.
class TasteSignals {
  const TasteSignals({
    this.heard = const {},
    this.artistPlays = const {},
    this.favoriteArtists = const {},
    this.followed = const {},
    this.skipsByArtist = const {},
    this.skipsByTrack = const {},
    this.blockedTracks = const {},
    this.blockedArtists = const {},
    this.ratedArtists = const {},
    this.dislikedTracks = const {},
    this.coPlays = const {},
  });

  factory TasteSignals.of(Library lib) {
    final byTrack = lib.skipsByTrack();
    final byArtist = <String, int>{};
    final known = {
      for (final t in [...lib.history, ...lib.favorites]) t.id: t.artist,
    };
    byTrack.forEach((id, n) {
      final a = known[id];
      if (a != null) byArtist[a] = (byArtist[a] ?? 0) + n;
    });
    // Calificaciones: cada «me gusta» suma al artista, cada «no» resta.
    final rated = <String, int>{};
    final disliked = <String>{};
    lib.ratings.forEach((id, r) {
      final a = known[id];
      if (a != null) rated[a] = (rated[a] ?? 0) + r;
      if (r < 0) disliked.add(id);
    });
    final bl = lib.blockedItems;
    return TasteSignals(
      blockedTracks: {
        for (final b in bl)
          if (b.$1 == 'track') b.$2,
      },
      blockedArtists: {
        for (final b in bl)
          if (b.$1 == 'artist') b.$2.toLowerCase(),
      },
      ratedArtists: rated,
      coPlays: lib.current == null
          ? const {}
          : lib.db.coNeighbors(lib.current!.id, [
              for (final t in lib.history.take(10)) t.id,
            ]),
      dislikedTracks: disliked,
      heard: {for (final t in lib.history.take(150)) t.id},
      artistPlays: lib.artistPlays,
      favoriteArtists: {for (final t in lib.favorites) t.artist},
      followed: lib.followed.toSet(),
      skipsByArtist: byArtist,
      skipsByTrack: byTrack,
    );
  }

  final Set<String> heard;
  final Map<String, int> artistPlays;
  final Set<String> favoriteArtists;
  final Set<String> followed;
  final Map<String, int> skipsByArtist;
  final Map<String, int> skipsByTrack;
  final Set<String> blockedTracks;
  final Set<String> blockedArtists;
  final Map<String, int> ratedArtists;
  final Set<String> dislikedTracks;

  /// Vecinas en el grafo de co-escucha de lo último que sonó.
  final Map<String, double> coPlays;
}

/// Ordena candidatos (varias listas de radio) por afinidad: aparece en
/// varias radios, artista que repites, favorito o seguido suman; artistas
/// y canciones que saltas restan. Máximo 3 por artista y nunca dos
/// seguidas del mismo.
List<Track> rankSuggestions(
  List<List<Track>> lists,
  TasteSignals s, {
  int limit = 40,
}) {
  final score = <String, double>{};
  final byId = <String, Track>{};
  for (final l in lists) {
    for (var i = 0; i < l.length; i++) {
      final t = l[i];
      if (s.heard.contains(t.id) ||
          (s.skipsByTrack[t.id] ?? 0) > 0 ||
          s.blockedTracks.contains(t.id) ||
          s.dislikedTracks.contains(t.id) ||
          s.blockedArtists.contains(t.artist.toLowerCase())) {
        continue;
      }
      byId[t.id] = t;
      // Consenso entre radios + algo por posición (las primeras pesan más).
      score[t.id] = (score[t.id] ?? 0) + 1 + 1 / (1 + i / 5);
    }
  }
  for (final e in byId.entries) {
    final a = e.value.artist;
    var x = score[e.key]!;
    x += log(1 + (s.artistPlays[a] ?? 0)) * 0.6;
    if (s.favoriteArtists.contains(a)) x += 1;
    if (s.followed.contains(a)) x += 1.5;
    x -= (s.skipsByArtist[a] ?? 0) * 0.8;
    x += (s.ratedArtists[a] ?? 0) * 0.7;
    x += log(1 + (s.coPlays[e.key] ?? 0)) * 1.2;
    score[e.key] = x;
  }
  final sorted = byId.values.toList()
    ..sort((a, b) => score[b.id]!.compareTo(score[a.id]!));
  final perArtist = <String, int>{};
  final out = <Track>[];
  final rest = <Track>[];
  for (final t in sorted) {
    if ((perArtist[t.artist] ?? 0) >= 3) continue;
    if (out.isNotEmpty && out.last.artist == t.artist) {
      rest.add(t);
      continue;
    }
    perArtist[t.artist] = (perArtist[t.artist] ?? 0) + 1;
    out.add(t);
    // Las que esperaban por artista repetido entran en cuanto se pueda.
    for (final r in rest.toList()) {
      if (out.last.artist != r.artist && (perArtist[r.artist] ?? 0) < 3) {
        perArtist[r.artist] = (perArtist[r.artist] ?? 0) + 1;
        out.add(r);
        rest.remove(r);
      }
    }
    if (out.length >= limit) break;
  }
  // Lo que quedó esperando entra al final si no repite artista seguido.
  for (final r in rest) {
    if (out.length >= limit) break;
    if (out.last.artist != r.artist && (perArtist[r.artist] ?? 0) < 3) {
      perArtist[r.artist] = (perArtist[r.artist] ?? 0) + 1;
      out.add(r);
    }
  }
  return out.take(limit).toList();
}

/// Sugerencias según lo que escuchas: radios de las canciones que más
/// repites y de las últimas, una favorita y tu artista top, puntuadas
/// con [rankSuggestions].
Future<List<Track>> buildSuggestions(MusicSource src, Library lib) async {
  final seeds = <Track>[];
  final artists = <String>{};
  final skipped = lib.skipsByTrack();
  final week = DateTime.now().subtract(const Duration(days: 7));
  for (final (t, _) in lib.topTracks(since: week, limit: 10)) {
    if ((skipped[t.id] ?? 0) == 0 && artists.add(t.artist)) seeds.add(t);
    if (seeds.length >= 2) break;
  }
  for (final t in lib.history) {
    if (seeds.length >= 4) break;
    if ((skipped[t.id] ?? 0) == 0 && artists.add(t.artist)) seeds.add(t);
  }
  if (lib.favorites.isNotEmpty) {
    final f = lib.favorites[DateTime.now().day % lib.favorites.length];
    if (!seeds.contains(f)) seeds.add(f);
  }
  final lists = await Future.wait([
    for (final s in seeds) src.relatedCached(s).catchError((_) => <Track>[]),
    if (lib.topArtists.isNotEmpty)
      src.shelf(lib.topArtists.first).catchError((_) => <Track>[]),
  ]);
  return rankSuggestions(lists, TasteSignals.of(lib));
}
