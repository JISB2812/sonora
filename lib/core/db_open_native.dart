import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart' show CommonDatabase;
import 'package:sqlite3/sqlite3.dart';

import 'diag.dart';

/// Abre (o crea) la base en la carpeta de datos de la app. Si la
/// comprobación de integridad falla, aparta el archivo dañado y empieza
/// uno nuevo: la biblioteca se vuelve a importar de la copia anterior.
Future<Database> openFile(String name) async {
  final dir = await getApplicationSupportDirectory();
  await dir.create(recursive: true);
  final path = '${dir.path}${Platform.pathSeparator}$name';
  Database db = sqlite3.open(path);
  String check;
  try {
    check = db.select('PRAGMA quick_check').first.values.first as String;
  } catch (e) {
    check = '$e';
  }
  if (check != 'ok') {
    Diag.log('base dañada ($check): se aparta y se crea una nueva');
    db.dispose();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    for (final suffix in ['', '-wal', '-shm']) {
      final f = File('$path$suffix');
      if (f.existsSync()) f.renameSync('$path.danada-$stamp$suffix');
    }
    db = sqlite3.open(path);
  }
  // Si otro arranque (un reintento) todavía la tiene abierta, espera un
  // poco en vez de fallar enseguida con «database is locked».
  db.execute('PRAGMA busy_timeout = 3000');
  db.execute('PRAGMA journal_mode = WAL');
  db.execute('PRAGMA synchronous = NORMAL');
  return db;
}

Database openMemory() => sqlite3.openInMemory();

/// Copia compacta de la base como bytes (plan 2 · 06.57).
Future<List<int>?> exportBytes(CommonDatabase db) async {
  final tmp = Directory.systemTemp.createTempSync('sonora_db');
  try {
    final path = '${tmp.path}${Platform.pathSeparator}copia.db';
    db.execute("VACUUM INTO '${path.replaceAll("'", "''")}'");
    return await File(path).readAsBytes();
  } finally {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  }
}
