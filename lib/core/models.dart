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

  const Track({
    required this.id,
    required this.title,
    required this.artist,
    this.durationSec = 0,
    this.url,
    this.art,
    this.kind = 'song',
  });

  bool get isSong => kind == 'song';
  bool get isRadio => kind == 'radio';
  bool get isPodcast => kind == 'podcast';

  String get thumb => art ?? 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
  String get thumbHigh => art ?? 'https://i.ytimg.com/vi/$id/maxresdefault.jpg';

  Duration get duration => Duration(seconds: durationSec);

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'd': durationSec,
    if (url != null) 'u': url,
    if (art != null) 'a': art,
    if (kind != 'song') 'k': kind,
  };

  factory Track.fromJson(Map<String, dynamic> j) => Track(
    id: j['id'] as String,
    title: j['title'] as String,
    artist: j['artist'] as String,
    durationSec: (j['d'] as num?)?.toInt() ?? 0,
    url: j['u'] as String?,
    art: j['a'] as String?,
    kind: (j['k'] as String?) ?? 'song',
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

String fmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}
