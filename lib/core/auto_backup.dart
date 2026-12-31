import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backup.dart';
import 'db.dart';
import 'diag.dart';

/// Copia automática semanal (plan 2 · 06.37): al abrir la app, si pasó una
/// semana, guarda un respaldo en la carpeta de la app y conserva los 4 más
/// nuevos. Sirve para volver atrás si algo sale mal (Ajustes › Respaldo).
class AutoBackup {
  AutoBackup._();

  static const keep = 4;
  static const every = Duration(days: 7);
  static const _pref = 'autoBackupAt';

  static bool due(int? lastMs, DateTime now) =>
      lastMs == null ||
      now.difference(DateTime.fromMillisecondsSinceEpoch(lastMs)) >= every;

  /// Archivos a borrar para dejar solo los [keep] más nuevos (por nombre).
  static List<String> toPrune(List<String> names) {
    final s = [...names]..sort();
    return s.length <= keep ? const [] : s.sublist(0, s.length - keep);
  }

  static String _join(String a, String b) => '$a${Platform.pathSeparator}$b';
  static String _base(String path) => path.split(RegExp(r'[\\/]')).last;

  static Future<Directory> folder() async => Directory(
    _join((await getApplicationSupportDirectory()).path, 'respaldos'),
  );

  /// Respaldos automáticos guardados en el equipo.
  static Future<List<File>> files() async {
    final dir = await folder();
    if (!dir.existsSync()) return const [];
    return [
      for (final f in dir.listSync().whereType<File>())
        if (_base(f.path).startsWith('sonora-auto-') &&
            _base(f.path).endsWith('.json'))
          f,
    ];
  }

  /// Borra los respaldos automáticos (panel de privacidad).
  static Future<int> deleteAll() async {
    var n = 0;
    for (final f in await files()) {
      try {
        await f.delete();
        n++;
      } catch (_) {}
    }
    return n;
  }

  static Future<void> run(SharedPreferences prefs, LibraryDb db) async {
    final now = DateTime.now();
    if (!due(prefs.getInt(_pref), now)) return;
    try {
      final dir = await folder();
      await dir.create(recursive: true);
      final stamp = now.toIso8601String().substring(0, 10).replaceAll('-', '');
      // Se escribe aparte y se renombra al terminar: un corte a la mitad no
      // deja una copia rota entre las buenas.
      final name = 'sonora-auto-$stamp.json';
      final part = File(_join(dir.path, '$name.part'));
      await part.writeAsString(
        Backup.export(prefs, db: db, now: now),
        flush: true,
      );
      await part.rename(_join(dir.path, name));
      final names = <String>[];
      for (final f in dir.listSync().whereType<File>()) {
        final n = _base(f.path);
        if (!n.startsWith('sonora-auto-')) continue;
        if (n.endsWith('.json')) {
          names.add(n);
        } else if (n.endsWith('.part')) {
          await f.delete();
        }
      }
      for (final n in toPrune(names)) {
        await File(_join(dir.path, n)).delete();
      }
      await prefs.setInt(_pref, now.millisecondsSinceEpoch);
      Diag.log('respaldo automático: sonora-auto-$stamp.json');
    } catch (e) {
      Diag.log('respaldo automático falló: $e');
    }
  }
}
