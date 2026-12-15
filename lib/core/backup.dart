import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Copia de seguridad de todo lo guardado en el equipo (perfiles, favoritos,
/// historial, listas, estadísticas, podcasts y ajustes). Las claves privadas
/// (Gemini, ListenBrainz) no se incluyen nunca.
class Backup {
  static const _skip = {'geminiKey', 'lbToken'};

  static String export(SharedPreferences p, {DateTime? now}) {
    final data = <String, Object>{};
    for (final k in p.getKeys()) {
      if (_skip.contains(k) || k.startsWith('flutter.')) continue;
      final v = p.get(k);
      if (v != null) data[k] = v;
    }
    return const JsonEncoder.withIndent(' ').convert({
      'app': 'sonora',
      'version': 1,
      'created': (now ?? DateTime.now()).toIso8601String(),
      'data': data,
    });
  }

  /// Restaura una copia. Devuelve cuántos datos se escribieron.
  /// Lanza [FormatException] si el archivo no es una copia de Sonora.
  static Future<int> restore(SharedPreferences p, String text) async {
    final Object? j;
    try {
      j = jsonDecode(text);
    } catch (_) {
      throw const FormatException('El archivo no es una copia de Sonora.');
    }
    if (j is! Map || j['app'] != 'sonora' || j['data'] is! Map) {
      throw const FormatException('El archivo no es una copia de Sonora.');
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
    return n;
  }
}
