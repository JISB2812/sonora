class Track {
  final String id;
  final String title;
  final String artist;
  final int durationSec;

  const Track({
    required this.id,
    required this.title,
    required this.artist,
    this.durationSec = 0,
  });

  String get thumb => 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
  String get thumbHigh => 'https://i.ytimg.com/vi/$id/maxresdefault.jpg';

  Duration get duration => Duration(seconds: durationSec);

  Map<String, dynamic> toJson() =>
      {'id': id, 'title': title, 'artist': artist, 'd': durationSec};

  factory Track.fromJson(Map<String, dynamic> j) => Track(
        id: j['id'] as String,
        title: j['title'] as String,
        artist: j['artist'] as String,
        durationSec: (j['d'] as num?)?.toInt() ?? 0,
      );

  @override
  bool operator ==(Object other) => other is Track && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

String fmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}
