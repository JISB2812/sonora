import 'library.dart';
import 'models.dart';
import 'music_source.dart';

/// Sugerencias según lo que escuchas: mezcla la radio de tus últimas
/// canciones, una favorita y tu artista top, sin repetir lo ya escuchado.
Future<List<Track>> buildSuggestions(MusicSource src, Library lib) async {
  final seeds = <Track>[];
  final artists = <String>{};
  for (final t in lib.history) {
    if (artists.add(t.artist)) seeds.add(t);
    if (seeds.length >= 3) break;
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
  final heard = {for (final t in lib.history.take(150)) t.id};
  final seen = <String>{};
  final out = <Track>[];
  // Intercalar para que no salgan todas del mismo artista seguidas.
  for (var i = 0; out.length < 40; i++) {
    var any = false;
    for (final l in lists) {
      if (i < l.length) {
        any = true;
        final t = l[i];
        if (!heard.contains(t.id) && seen.add(t.id)) out.add(t);
      }
    }
    if (!any) break;
  }
  return out;
}
