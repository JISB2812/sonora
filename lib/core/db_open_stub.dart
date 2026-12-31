import 'package:sqlite3/common.dart';

Future<CommonDatabase> openFile(String name) =>
    throw UnsupportedError('SQLite no disponible');

CommonDatabase openMemory() => throw UnsupportedError('SQLite no disponible');

/// Copia compacta de la base como bytes (null donde no se puede).
Future<List<int>?> exportBytes(CommonDatabase db) async => null;
