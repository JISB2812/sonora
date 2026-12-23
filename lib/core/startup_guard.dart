import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'diag.dart';

/// Cuida los ajustes guardados en la PC. En Windows y Linux son un solo
/// archivo JSON: un apagón o un cierre forzado puede dejarlo a medias y la
/// app no llegaba a mostrar su ventana. Al arrancar se revisa; si está
/// dañado se aparta y se recupera la última copia buena.
class StartupGuard {
  static const file = 'shared_preferences.json';

  static Future<void> repairPrefs() async {
    if (kIsWeb || !(Platform.isWindows || Platform.isLinux)) return;
    try {
      repairIn(await getApplicationSupportDirectory());
    } catch (e) {
      Diag.log('ajustes: no se pudieron revisar ($e)');
    }
  }

  /// Revisa los ajustes de [dir]. Devuelve true si estaban dañados.
  @visibleForTesting
  static bool repairIn(Directory dir) {
    final sep = Platform.pathSeparator;
    final f = File('${dir.path}$sep$file');
    final copy = File('${dir.path}${sep}ajustes-copia.json');
    if (!f.existsSync()) return false;
    if (_valid(f)) {
      f.copySync(copy.path);
      return false;
    }
    f.renameSync(
      '${dir.path}${sep}ajustes-danados-${DateTime.now().millisecondsSinceEpoch}.json',
    );
    final ok = copy.existsSync() && _valid(copy);
    if (ok) copy.copySync(f.path);
    Diag.log(
      'ajustes dañados: ${ok ? 'se recuperó la última copia' : 'se empieza con los de fábrica'}',
    );
    return true;
  }

  static bool _valid(File f) {
    try {
      final s = f.readAsStringSync();
      return s.isEmpty || jsonDecode(s) is Map;
    } catch (_) {
      return false;
    }
  }

  /// Aparta (no borra) los datos de este equipo para poder abrir con todo
  /// de fábrica. Devuelve la carpeta donde quedaron.
  static Future<String> setAside() async {
    final dir = await getApplicationSupportDirectory();
    final sep = Platform.pathSeparator;
    final to = Directory(
      '${dir.path}${sep}apartado-${DateTime.now().millisecondsSinceEpoch}',
    );
    await to.create(recursive: true);
    await for (final e in dir.list()) {
      final name = e.path.split(sep).last;
      if (e is! File || name.startsWith('sonora.log')) continue;
      try {
        await e.rename('${to.path}$sep$name');
      } catch (_) {}
    }
    return to.path;
  }
}
