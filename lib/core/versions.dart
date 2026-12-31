import 'models.dart';

/// Otra versión de una canción (plan 2 · 01.44).
class SongVersion {
  const SongVersion(this.track, this.kind);
  final Track track;

  /// «En vivo», «Acústica», «Remix»… o «Otra versión».
  final String kind;
}

/// Encuentra otras versiones de una canción entre resultados de búsqueda:
/// mismo tema (título sin lo que va entre paréntesis ni «en vivo», «remix»,
/// «feat.»…) y mismo artista, con otro audio.
class Versions {
  Versions._();

  static const _kinds = <(String, String)>[
    (r'\b(en vivo|live|ao vivo|directo)\b', 'En vivo'),
    (r'\b(ac[uú]stic[ao]?|acoustic|unplugged|desenchufado)\b', 'Acústica'),
    (r'\b(remix|mix|rmx)\b', 'Remix'),
    (r'\b(slowed|reverb)\b', 'Lenta'),
    (r'\b(sped up|speed up|nightcore)\b', 'Acelerada'),
    (r'\b(instrumental|karaoke)\b', 'Instrumental'),
    (r'\b(cover|versi[oó]n de)\b', 'Cover'),
    (r'\b(remaster(ed|izad[ao])?)\b', 'Remasterizada'),
    (r'\b(orquesta|orchestra|sinf[oó]nic[ao]|symphonic)\b', 'Sinfónica'),
  ];

  /// Qué versión es, por su título.
  static String kindOf(String title) {
    final t = title.toLowerCase();
    for (final (re, name) in _kinds) {
      if (RegExp(re).hasMatch(t)) return name;
    }
    return 'Otra versión';
  }

  /// Título base para comparar: sin paréntesis, corchetes, «feat.», ni lo
  /// que va después de un guion con «en vivo», «remix», etc.
  static String base(String title) {
    var t = title.toLowerCase();
    t = t.replaceAll(RegExp(r'[\(\[\{][^\)\]\}]*[\)\]\}]'), ' ');
    t = t.replaceAll(RegExp(r'\b(feat|ft)\.?\s.*$'), ' ');
    t = t.replaceAll(RegExp(r'\s[-–—|]\s.*$'), ' ');
    t = t
        .replaceAll(RegExp(r'[áàä]'), 'a')
        .replaceAll(RegExp(r'[éèë]'), 'e')
        .replaceAll(RegExp(r'[íìï]'), 'i')
        .replaceAll(RegExp(r'[óòö]'), 'o')
        .replaceAll(RegExp(r'[úùü]'), 'u');
    return t.replaceAll(RegExp(r'[^a-z0-9ñ]+'), ' ').trim();
  }

  static String _artist(String a) =>
      a.toLowerCase().split(RegExp(r'[,&]| y | x | feat')).first.trim();

  /// Las otras versiones de [song] entre [results], sin repetir y con la
  /// original fuera.
  static List<SongVersion> among(Track song, List<Track> results) {
    final b = base(song.title);
    if (b.isEmpty) return const [];
    final artist = _artist(song.artist);
    final out = <SongVersion>[];
    final seen = <String>{song.id};
    for (final t in results) {
      if (!t.isSong || !seen.add(t.id)) continue;
      if (base(t.title) != b) continue;
      final a = _artist(t.artist);
      // Del mismo artista, o un cover que lo dice en el título.
      final sameArtist =
          a.isNotEmpty && (a.contains(artist) || artist.contains(a));
      final kind = kindOf(t.title);
      if (!sameArtist && kind != 'Cover') continue;
      out.add(SongVersion(t, kind));
    }
    return out;
  }
}
