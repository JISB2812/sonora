import 'models.dart';

/// Estilos que se ofrecen siempre (además de los que el usuario crea).
const defaultStyles = [
  'Pop',
  'Rock',
  'Reggaetón',
  'Cumbia',
  'Trap',
  'Hip hop',
  'Electrónica',
  'Baladas',
  'Salsa',
  'Bachata',
  'Cuarteto',
  'Folklore',
  'Tango',
  'Jazz',
  'Clásica',
  'Lo-fi',
  'Metal',
  'Indie',
  'K-pop',
];

/// Adivina el estilo por palabras del título o del artista (sin internet).
/// Devuelve null si no hay pistas claras.
String? guessStyle(Track t) {
  final s = ' ${t.title} ${t.artist} '.toLowerCase();
  const rules = <(List<String>, String)>[
    (['reggaeton', 'reggaetón', 'perreo', 'dembow'], 'Reggaetón'),
    (['cumbia', 'cumbión'], 'Cumbia'),
    (['cuarteto'], 'Cuarteto'),
    (['bachata'], 'Bachata'),
    (['salsa'], 'Salsa'),
    (['tango', 'milonga'], 'Tango'),
    (['chacarera', 'zamba', 'folklore', 'folclore'], 'Folklore'),
    ([' trap', 'trap '], 'Trap'),
    (['rap ', ' rap', 'hip hop', 'hip-hop', 'freestyle', 'bzrp'], 'Hip hop'),
    (['lofi', 'lo-fi', 'lo fi'], 'Lo-fi'),
    ([' edm', 'techno', 'house', ' remix', 'electro'], 'Electrónica'),
    (['metal'], 'Metal'),
    (['rock'], 'Rock'),
    (['jazz'], 'Jazz'),
    (['piano', 'symphony', 'sinfon', 'concerto', 'sonata'], 'Clásica'),
    (['balada', 'bolero'], 'Baladas'),
    (['k-pop', 'kpop'], 'K-pop'),
  ];
  for (final (words, style) in rules) {
    if (words.any(s.contains)) return style;
  }
  return null;
}

/// Duración para filtrar.
enum DurationFilter { any, short, medium, long }

/// Orden de una lista.
enum TrackSort {
  custom,
  title,
  artist,
  durationAsc,
  durationDesc,
  recent,
  plays,
}

/// Filtros dentro de una lista: texto, artistas, estilos, duración,
/// agregadas hace poco, solo favoritas o sin escuchar.
class TrackFilter {
  const TrackFilter({
    this.query = '',
    this.artists = const {},
    this.styles = const {},
    this.duration = DurationFilter.any,
    this.addedDays,
    this.onlyFavorites = false,
    this.notPlayed = false,
    this.sort = TrackSort.custom,
  });

  final String query;
  final Set<String> artists;
  final Set<String> styles;
  final DurationFilter duration;
  final int? addedDays;
  final bool onlyFavorites;
  final bool notPlayed;
  final TrackSort sort;

  bool get active =>
      query.isNotEmpty ||
      artists.isNotEmpty ||
      styles.isNotEmpty ||
      duration != DurationFilter.any ||
      addedDays != null ||
      onlyFavorites ||
      notPlayed;

  /// Cuántos filtros hay puestos (para la insignia del botón).
  int get count => [
    artists.isNotEmpty,
    styles.isNotEmpty,
    duration != DurationFilter.any,
    addedDays != null,
    onlyFavorites,
    notPlayed,
  ].where((x) => x).length;

  TrackFilter copyWith({
    String? query,
    Set<String>? artists,
    Set<String>? styles,
    DurationFilter? duration,
    int? Function()? addedDays,
    bool? onlyFavorites,
    bool? notPlayed,
    TrackSort? sort,
  }) => TrackFilter(
    query: query ?? this.query,
    artists: artists ?? this.artists,
    styles: styles ?? this.styles,
    duration: duration ?? this.duration,
    addedDays: addedDays == null ? this.addedDays : addedDays(),
    onlyFavorites: onlyFavorites ?? this.onlyFavorites,
    notPlayed: notPlayed ?? this.notPlayed,
    sort: sort ?? this.sort,
  );

  /// Artistas de una canción ("A, B & C feat. D" → A, B, C, D).
  static List<String> artistsOf(Track t) => t.artist
      .split(
        RegExp(r'\s*(?:,|&| y | x | feat\.?| ft\.?)\s*', caseSensitive: false),
      )
      .map((a) => a.trim())
      .where((a) => a.isNotEmpty)
      .toList();

  static String _fold(String s) {
    const from = 'áàäâéèëêíìïîóòöôúùüûñ';
    const to = 'aaaaeeeeiiiioooouuuun';
    final b = StringBuffer();
    for (final c in s.toLowerCase().split('')) {
      final i = from.indexOf(c);
      b.write(i < 0 ? c : to[i]);
    }
    return b.toString();
  }

  /// Aplica filtros y orden. [styleOf] da el estilo de cada canción,
  /// [addedAt] cuándo se agregó (ms), [plays] veces escuchada.
  List<Track> apply(
    List<Track> tracks, {
    required String? Function(Track) styleOf,
    int? Function(Track)? addedAt,
    Set<String> favorites = const {},
    Map<String, int> plays = const {},
    DateTime? now,
  }) {
    final words = _fold(query)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final limit = addedDays == null
        ? null
        : (now ?? DateTime.now())
              .subtract(Duration(days: addedDays!))
              .millisecondsSinceEpoch;
    final out = <Track>[
      for (final t in tracks)
        if ((words.isEmpty ||
                words.every(_fold('${t.title} ${t.artist}').contains)) &&
            (artists.isEmpty || artistsOf(t).any(artists.contains)) &&
            (styles.isEmpty || styles.contains(styleOf(t) ?? 'Sin estilo')) &&
            _durationOk(t) &&
            (limit == null || (addedAt?.call(t) ?? 0) >= limit) &&
            (!onlyFavorites || favorites.contains(t.id)) &&
            (!notPlayed || (plays[t.id] ?? 0) == 0))
          t,
    ];
    int cmpText(String a, String b) => _fold(a).compareTo(_fold(b));
    switch (sort) {
      case TrackSort.custom:
        break;
      case TrackSort.title:
        out.sort((a, b) => cmpText(a.title, b.title));
      case TrackSort.artist:
        out.sort((a, b) {
          final c = cmpText(a.artist, b.artist);
          return c != 0 ? c : cmpText(a.title, b.title);
        });
      case TrackSort.durationAsc:
        out.sort((a, b) => a.durationSec.compareTo(b.durationSec));
      case TrackSort.durationDesc:
        out.sort((a, b) => b.durationSec.compareTo(a.durationSec));
      case TrackSort.recent:
        out.sort(
          (a, b) => (addedAt?.call(b) ?? 0).compareTo(addedAt?.call(a) ?? 0),
        );
      case TrackSort.plays:
        out.sort((a, b) => (plays[b.id] ?? 0).compareTo(plays[a.id] ?? 0));
    }
    return out;
  }

  bool _durationOk(Track t) => switch (duration) {
    DurationFilter.any => true,
    DurationFilter.short => t.durationSec > 0 && t.durationSec < 180,
    DurationFilter.medium => t.durationSec >= 180 && t.durationSec <= 300,
    DurationFilter.long => t.durationSec > 300,
  };
}

/// Clave para comparar canciones aunque sean otra versión del mismo tema:
/// sin tildes, sin lo que va entre paréntesis/corchetes y solo letras/números.
String songKey(String title, String artist) {
  // Un título todo entre paréntesis o en otro alfabeto también cuenta.
  String clean(String s) {
    final short = _clean(s.replaceAll(RegExp(r'[\(\[][^\)\]]*[\)\]]'), ' '));
    return short.isEmpty ? _clean(s) : short;
  }

  final a = clean(artist.split(RegExp(r',|&| feat| ft\.?| x ')).first);
  return '${clean(title)}|$a';
}

String _clean(String s) => TrackFilter._fold(s)
    .replaceAll(RegExp(r'\b(official|video|audio|lyrics?|letra|hd|4k)\b'), ' ')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');

final _versionWords = RegExp(
  r'\b(remix|rmx|live|en vivo|en directo|acustic[oa]|acoustic|unplugged|'
  r'instrumental|karaoke|cover|demo|slowed|reverb|sped up|nightcore|8d|'
  r'extended|edit|mix|session|sesion|version)\b',
);

/// Marcas que hacen de una canción otra grabación («remix», «en vivo»…).
String _versionOf(String title) {
  final s = TrackFilter._fold(title).replaceAll(
    RegExp(r'\b(album|original|single) version\b|\bversion original\b'),
    '',
  );
  final w = {for (final m in _versionWords.allMatches(s)) m[0]!}.toList()
    ..sort();
  return w.join(' ');
}

final Map<String, String> _recordingKeys = {};

/// Clave de la grabación: canción + versión. '' si no se puede saber.
String recordingKey(Track t) {
  if (!t.isSong || t.title.isEmpty || t.artist.isEmpty) return '';
  if (_recordingKeys.length > 5000) _recordingKeys.clear();
  return _recordingKeys['${t.id}\n${t.title}\n${t.artist}'] ??=
      '${songKey(t.title, t.artist)}|${_versionOf(t.title)}';
}

/// ¿Es la misma grabación con otro id? (plan 2 · 05.50): mismo título y
/// artista, misma versión y una duración que no difiere en más de 3 s.
bool sameRecording(Track a, Track b) {
  if (a.id == b.id) return true;
  final k = recordingKey(a);
  if (k.isEmpty || k != recordingKey(b)) return false;
  return a.durationSec == 0 ||
      b.durationSec == 0 ||
      (a.durationSec - b.durationSec).abs() <= 3;
}

/// Quita de [list] las repetidas, dejando la primera de cada una.
List<Track> withoutRepeated(Iterable<Track> list) {
  final byKey = <String, List<Track>>{};
  final ids = <String>{};
  final out = <Track>[];
  for (final t in list) {
    if (!ids.add(t.id)) continue;
    final k = recordingKey(t);
    if (k.isNotEmpty) {
      final same = byKey.putIfAbsent(k, () => []);
      if (same.any((x) => sameRecording(x, t))) continue;
      same.add(t);
    }
    out.add(t);
  }
  return out;
}

/// ¿[a] y [b] son la misma canción? (mismo id o mismo título y artista).
bool sameSong(Track? a, Track? b) {
  if (a == null || b == null) return false;
  if (a.id == b.id) return true;
  if (a.title.isEmpty || b.title.isEmpty) return false;
  return songKey(a.title, a.artist) == songKey(b.title, b.artist);
}

/// ¿La búsqueda [query] apunta al artista [name]? (para mostrar su tarjeta).
bool artistMatches(String query, String name) {
  String c(String s) =>
      TrackFilter._fold(s).replaceAll(RegExp(r'[^a-z0-9ñ ]+'), '').trim();
  final q = c(query), n = c(name);
  if (q.length < 2 || n.isEmpty) return false;
  if (q == n) return true;
  // "yiruma river flows" → Yiruma; "soda" → Soda Stereo.
  if (q.startsWith('$n ')) return true;
  if (q.length >= 3 && n.startsWith('$q ')) return true;
  return q.length >= 3 && n.startsWith(q) && q.length * 2 >= n.length;
}

/// Índice alfabético (plan 2 · 01.45): primera posición de cada inicial en
/// una lista ya ordenada. Acentos se pliegan (Á → A) y lo que no empieza
/// con letra va a «#».
Map<String, int> alphaIndex(List<String> sortedKeys) {
  const from = 'ÁÀÄÂÉÈËÊÍÌÏÎÓÒÖÔÚÙÜÛ';
  const to = 'AAAAEEEEIIIIOOOOUUUU';
  final out = <String, int>{};
  for (final (i, k) in sortedKeys.indexed) {
    var c = k.trim().isEmpty ? '#' : k.trim()[0].toUpperCase();
    final j = from.indexOf(c);
    if (j >= 0) c = to[j];
    if (!RegExp(r'^[A-ZÑ]$').hasMatch(c)) c = '#';
    out.putIfAbsent(c, () => i);
  }
  return out;
}
