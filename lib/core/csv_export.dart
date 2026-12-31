import 'db.dart';
import 'models.dart';

/// Exportar a CSV (plan 2 · 06.46): historial, favoritas y listas del perfil
/// en una planilla que abre Excel o Google Sheets. Las columnas «Artista» y
/// «Canción» son las que lee la importación de Sonora (y Exportify), así que
/// el archivo también sirve para pasar listas a otro equipo o a otra app.
class CsvExport {
  CsvExport._();

  static const header = [
    'Tipo',
    'Lista',
    'Canción',
    'Artista',
    'Álbum',
    'Duración (s)',
    'Fecha',
    'Etiquetas',
    'Nota',
    'Enlace',
  ];

  /// Texto CSV (con BOM para que Excel lea bien los acentos).
  static String build({
    required List<(DateTime, Track)> plays,
    required List<Track> favorites,
    required List<Playlist> playlists,
    Set<String> Function(Track)? tagsOf,
    String? Function(Track)? noteOf,
  }) {
    final rows = <List<String>>[header];
    String date(DateTime d) => d.toIso8601String().substring(0, 19);
    List<String> row(String kind, String list, Track t, [DateTime? at]) => [
      kind,
      list,
      t.title,
      t.artist,
      t.album ?? '',
      t.durationSec > 0 ? '${t.durationSec}' : '',
      at == null ? '' : date(at),
      (tagsOf?.call(t).toList() ?? const <String>[]).join('; '),
      noteOf?.call(t) ?? '',
      link(t),
    ];
    for (final t in favorites) {
      rows.add(row('Favorita', '', t));
    }
    for (final p in playlists) {
      for (final t in p.tracks) {
        final added = p.added[t.id];
        rows.add(
          row(
            'Lista',
            p.name,
            t,
            added == null ? null : DateTime.fromMillisecondsSinceEpoch(added),
          ),
        );
      }
    }
    for (final (at, t) in plays) {
      rows.add(row('Escuchada', '', t, at));
    }
    return '\uFEFF${rows.map(_line).join('\r\n')}\r\n';
  }

  /// Enlace para abrir la canción (vacío en radios y episodios).
  static String link(Track t) =>
      t.isSong ? 'https://music.youtube.com/watch?v=${t.id}' : (t.url ?? '');

  static String _line(List<String> cells) => cells.map(escape).join(',');

  /// Comillas cuando hace falta (comas, comillas, saltos de línea), y un
  /// apóstrofo delante de lo que una planilla tomaría como fórmula.
  static String escape(String v) {
    var s = v;
    if (s.isNotEmpty && '=+-@\t\r'.contains(s[0])) s = "'$s";
    if (s.contains(RegExp(r'[",\r\n]'))) {
      s = '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }
}
