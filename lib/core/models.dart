class Track {
  final String id;
  final String title;
  final String artist;
  final int durationSec;

  /// Audio directo (radio en vivo o episodio de podcast). Null = YouTube.
  final String? url;

  /// Imagen propia (logo de radio o portada de podcast).
  final String? art;

  /// 'song', 'radio' o 'podcast'.
  final String kind;

  /// Álbum de YouTube Music (browseId), si se sabe.
  final String? album;

  const Track({
    required this.id,
    required this.title,
    required this.artist,
    this.durationSec = 0,
    this.url,
    this.art,
    this.kind = 'song',
    this.album,
  });

  Track withAlbum(String? id, {String? artist}) => Track(
    id: this.id,
    title: title,
    artist: artist ?? this.artist,
    durationSec: durationSec,
    url: url,
    art: art,
    kind: kind,
    album: id ?? album,
  );

  bool get isSong => kind == 'song';
  bool get isRadio => kind == 'radio';
  bool get isPodcast => kind == 'podcast';

  String get thumb => art ?? 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
  String get thumbHigh => art ?? 'https://i.ytimg.com/vi/$id/maxresdefault.jpg';

  /// Portada del tamaño que se va a mostrar, en píxeles físicos (plan 2 ·
  /// 04.31): las miniaturas chicas bajan ~4 veces menos datos.
  String thumbFor(int px) {
    final a = art;
    if (a != null) return sizedArt(a, px);
    // De la miniatura se usa el cuadrado central: 180, 270 o 720 px.
    return 'https://i.ytimg.com/vi/$id/${px <= 200
        ? 'mqdefault'
        : px <= 300
        ? 'hqdefault'
        : 'hq720'}.jpg';
  }

  static final _gSize = RegExp(r'=w\d+-h\d+[^/]*$');

  /// Ajusta el tamaño pedido en portadas de Google (`…=w544-h544-l90-rj`).
  static String sizedArt(String url, int px) {
    if (!url.contains('googleusercontent.com') && !url.contains('ggpht.com')) {
      return url;
    }
    final p = px.clamp(60, 1200);
    return _gSize.hasMatch(url)
        ? url.replaceFirst(_gSize, '=w$p-h$p-l90-rj')
        : url;
  }

  Duration get duration => Duration(seconds: durationSec);

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'd': durationSec,
    if (url != null) 'u': url,
    if (art != null) 'a': art,
    if (kind != 'song') 'k': kind,
    if (album != null) 'al': album,
  };

  factory Track.fromJson(Map<String, dynamic> j) => Track(
    id: j['id'] as String,
    title: j['title'] as String,
    artist: j['artist'] as String,
    durationSec: (j['d'] as num?)?.toInt() ?? 0,
    url: j['u'] as String?,
    art: j['a'] as String?,
    kind: (j['k'] as String?) ?? 'song',
    album: j['al'] as String?,
  );

  @override
  bool operator ==(Object other) => other is Track && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Álbum de YouTube Music.
class Album {
  const Album({
    required this.id,
    required this.title,
    required this.artist,
    this.year,
    this.thumb,
  });

  /// browseId de YouTube Music (MPREb_…).
  final String id;
  final String title;
  final String artist;
  final String? year;
  final String? thumb;
}

/// Artista de YouTube Music (resultado de búsqueda o "fans también…").
class ArtistInfo {
  const ArtistInfo({
    required this.id,
    required this.name,
    this.thumb,
    this.subtitle = '',
  });

  /// browseId de YouTube Music (UC…).
  final String id;
  final String name;
  final String? thumb;
  final String subtitle;
}

/// Página de artista de YouTube Music.
class ArtistData {
  const ArtistData({
    required this.info,
    this.songs = const [],
    this.albums = const [],
    this.singles = const [],
    this.related = const [],
    this.songsBrowseId,
    this.description,
  });
  final ArtistInfo info;
  final List<Track> songs;
  final List<Album> albums;
  final List<Album> singles;
  final List<ArtistInfo> related;

  /// Lista con todas sus canciones (VL…), si YouTube la ofrece.
  final String? songsBrowseId;
  final String? description;
}

/// Momento o género de YouTube Music ("Para entrenar", "Rock"…).
class MoodCategory {
  const MoodCategory({
    required this.title,
    required this.params,
    this.section = '',
    this.color,
  });
  final String title;

  /// Identificador interno de la categoría.
  final String params;
  final String section;

  /// Color ARGB que le asigna YouTube Music.
  final int? color;
}

/// Lista curada de un momento o género.
class MoodPlaylist {
  const MoodPlaylist({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.thumb,
  });

  /// browseId (VL…).
  final String id;
  final String title;
  final String subtitle;
  final String? thumb;
}

String fmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}
