import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db.dart';

/// Copia de seguridad de todo lo guardado en el equipo (perfiles, favoritos,
/// historial, listas, estadísticas, podcasts y ajustes). Las claves privadas
/// (Gemini, ListenBrainz) no se incluyen nunca.
class Backup {
  static const _skip = {'geminiKey', 'lbToken'};

  /// [db]: biblioteca (perfiles, listas, reproducciones…). Formato 2.
  static String export(SharedPreferences p, {LibraryDb? db, DateTime? now}) {
    final data = <String, Object>{};
    for (final k in p.getKeys()) {
      if (_skip.contains(k) || k.startsWith('flutter.')) continue;
      final v = p.get(k);
      if (v != null) data[k] = v;
    }
    final dump = db?.dump();
    return const JsonEncoder.withIndent(' ').convert({
      'app': 'sonora',
      'version': db == null ? 1 : 2,
      'created': (now ?? DateTime.now()).toIso8601String(),
      // Huella del contenido (plan 2 · 06.47): una copia cortada o cambiada
      // por error se reconoce antes de pisar los datos de este equipo.
      'sha256': checksum(data, dump),
      'data': data,
      'db': ?dump,
    });
  }

  /// Huella de los datos de una copia.
  static String checksum(Object? data, Object? db) => sha256
      .convert(utf8.encode(jsonEncode({'data': data, 'db': db})))
      .toString();

  /// Restaura una copia. Devuelve cuántos datos se escribieron.
  /// Lanza [FormatException] si el archivo no es una copia de Sonora.
  /// Una copia de formato 1 (sin 'db') vacía la base y deja que la
  /// biblioteca se vuelva a importar de los datos viejos al reabrir.
  static Future<int> restore(
    SharedPreferences p,
    String text, {
    LibraryDb? db,
  }) async {
    final Object? j;
    try {
      j = jsonDecode(text);
    } catch (_) {
      throw const FormatException('El archivo no es una copia de Sonora.');
    }
    if (j is! Map || j['app'] != 'sonora' || j['data'] is! Map) {
      throw const FormatException('El archivo no es una copia de Sonora.');
    }
    // Las copias de antes de v1.54 no traen huella: se aceptan igual.
    final sum = j['sha256'];
    if (sum is String && sum != checksum(j['data'], j['db'])) {
      throw const FormatException(
        'La copia está dañada o incompleta. No se cambió nada.',
      );
    }
    final data = (j['data'] as Map).cast<String, Object?>();
    var n = 0;
    for (final e in data.entries) {
      if (_skip.contains(e.key)) continue;
      final v = e.value;
      if (v is bool) {
        await p.setBool(e.key, v);
      } else if (v is int) {
        await p.setInt(e.key, v);
      } else if (v is double) {
        await p.setDouble(e.key, v);
      } else if (v is String) {
        await p.setString(e.key, v);
      } else if (v is List) {
        await p.setStringList(e.key, v.map((x) => '$x').toList());
      } else {
        continue;
      }
      n++;
    }
    if (db != null) {
      final dbData = j['db'];
      if (dbData is Map) {
        n += db.restore(dbData.cast<String, dynamic>());
        db.set('', 'migrated', DateTime.now().toIso8601String());
      } else {
        db.restore(const {});
        db.set('', 'migrated', null);
        db.set('', 'downloadsMigrated', null);
      }
    }
    return n;
  }
}
