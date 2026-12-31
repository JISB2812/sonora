import 'package:sqlite3/wasm.dart';

import 'diag.dart';

WasmSqlite3? _sqlite;

Future<WasmSqlite3> _load() async {
  final s = await WasmSqlite3.loadFromUrlString('sqlite3.wasm');
  try {
    s.registerVirtualFileSystem(
      await IndexedDbFileSystem.open(dbName: 'sonora'),
      makeDefault: true,
    );
  } catch (e) {
    Diag.log('base web: sin IndexedDB ($e), solo en memoria');
    s.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
  }
  return _sqlite = s;
}

/// En la web la base vive en IndexedDB del navegador.
Future<CommonDatabase> openFile(String name) async =>
    (_sqlite ?? await _load()).open('/$name');

CommonDatabase openMemory() {
  final s = _sqlite;
  if (s == null) throw StateError('SQLite web no cargado');
  return s.openInMemory();
}

/// En la web no hay archivos sueltos para copiar.
Future<List<int>?> exportBytes(CommonDatabase db) async => null;
