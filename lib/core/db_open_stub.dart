import 'package:sqlite3/common.dart';

Future<CommonDatabase> openFile(String name) =>
    throw UnsupportedError('SQLite no disponible');

CommonDatabase openMemory() => throw UnsupportedError('SQLite no disponible');
