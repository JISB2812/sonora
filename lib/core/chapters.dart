/// Capítulos de un video largo, sacados de las marcas de tiempo de su
/// descripción (00:00 Intro, 09:00 Bienvenida…), como hace YouTube.
class Chapter {
  const Chapter(this.start, this.title);
  final Duration start;
  final String title;
}

final _stamp = RegExp(r'(?<![\d:])(?:(\d{1,2}):)?(\d{1,2}):(\d{2})(?![\d:])');

/// Lista de capítulos de [description]. Vacía si no hay al menos dos
/// marcas en orden y la primera no está cerca del inicio.
List<Chapter> parseChapters(String description, {Duration? duration}) {
  final out = <Chapter>[];
  for (final raw in description.split('\n')) {
    final line = raw.trim();
    final m = _stamp.firstMatch(line);
    if (m == null) continue;
    final h = int.tryParse(m.group(1) ?? '0') ?? 0;
    final min = int.parse(m.group(2)!);
    final s = int.parse(m.group(3)!);
    if (s > 59 || (m.group(1) != null && min > 59)) continue;
    final start = Duration(hours: h, minutes: min, seconds: s);
    if (out.isNotEmpty && start <= out.last.start) continue;
    if (duration != null && duration > Duration.zero && start >= duration) {
      continue;
    }
    var title = line
        .replaceFirst(m.group(0)!, '')
        .replaceAll(RegExp(r'^[\s\-–—:|·.)\]\[(]+|[\s\-–—:|·(\[]+$'), '')
        .trim();
    if (title.isEmpty) title = 'Parte ${out.length + 1}';
    out.add(Chapter(start, title));
  }
  if (out.length < 2 || out.first.start > const Duration(seconds: 15)) {
    return const [];
  }
  if (out.first.start != Duration.zero) {
    out[0] = Chapter(Duration.zero, out.first.title);
  }
  return out;
}

/// Índice del capítulo que suena en [pos] (-1 si no hay).
int chapterAt(List<Chapter> list, Duration pos) {
  var i = -1;
  for (var k = 0; k < list.length; k++) {
    if (list[k].start <= pos) i = k;
  }
  return i;
}
