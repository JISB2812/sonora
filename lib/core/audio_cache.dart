import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'device_form.dart';
import 'diag.dart';
import 'settings.dart';

/// Canciones ya escuchadas guardadas en el equipo (plan 2 · 05.41): al
/// repetirlas suenan al instante y sin pedirle nada a YouTube. Se borran
/// solas las que hace más tiempo que no suenan.
class AudioCache extends ChangeNotifier {
  AudioCache(this.settings, {this.dir});

  final Settings settings;

  /// Carpeta (la pone [load]).
  Directory? dir;

  static const maxSongs = 200;
  static const sizes = [0, 256, 512, 1024, 2048];

  int get limitMb => settings.audioCacheMb >= 0
      ? settings.audioCacheMb
      : (DeviceInfo.form == DeviceForm.tv ? 256 : 1024);

  /// id → datos, de la que hace más que no suena a la última.
  final Map<String, CachedAudio> _items = {};
  int get count => _items.length;
  int get totalBytes => _items.values.fold(0, (s, e) => s + e.size);

  File get _index => File('${dir!.path}${Platform.pathSeparator}index.json');

  Future<void> load() async {
    if (kIsWeb) return;
    try {
      final d = dir ??= Directory(
        '${(await getApplicationSupportDirectory()).path}'
        '${Platform.pathSeparator}songcache',
      );
      await d.create(recursive: true);
      _readIndex();
      // Archivos que el índice no nombra: si son canciones completas (el
      // índice se perdió o quedó a medias) se recuperan; si no, son restos
      // de una escritura cortada y se borran.
      final known = {for (final c in _items.values) c.file, 'index.json'};
      final found = <(File, CachedAudio, DateTime)>[];
      await for (final f in d.list()) {
        final name = f.path.split(RegExp(r'[\\/]')).last;
        if (f is! File || known.contains(name)) continue;
        final c = recover(name, f.lengthSync());
        if (c != null && !_items.containsKey(c.id)) {
          found.add((f, c, f.lastModifiedSync()));
        } else {
          await f.delete();
        }
      }
      if (found.isNotEmpty) {
        found.sort((a, b) => a.$3.compareTo(b.$3));
        // Van primero en la fila de borrado: no se sabe cuándo sonaron.
        final rest = Map.of(_items);
        _items
          ..clear()
          ..addAll({for (final (_, c, _) in found) c.id: c})
          ..addAll(rest);
        Diag.log('caché de canciones: ${found.length} recuperadas sin índice');
      }
      await _trim();
    } catch (e) {
      Diag.log('caché de canciones: $e');
    }
  }

  void _readIndex() {
    if (!_index.existsSync()) return;
    List<Object?> list;
    try {
      list = jsonDecode(_index.readAsStringSync()) as List;
    } catch (e) {
      Diag.log('caché de canciones: índice ilegible, se rearma ($e)');
      return;
    }
    for (final e in list) {
      try {
        final c = CachedAudio.fromJson(e! as Map<String, dynamic>);
        if (File(_path(c.file)).existsSync()) _items[c.id] = c;
      } catch (_) {
        // Una entrada rara no tira abajo las demás.
      }
    }
  }

  static final _name = RegExp(r'^(.+)\.(high|normal|low)\.(m4a|webm)$');

  /// Datos de una canción guardada a partir del nombre de su archivo
  /// («id.calidad.ext»), o null si no es uno de los nuestros.
  @visibleForTesting
  static CachedAudio? recover(String file, int size) {
    final m = _name.firstMatch(file);
    if (m == null || size <= 0) return null;
    return CachedAudio(m[1]!, file, size, AudioQuality.values.byName(m[2]!));
  }

  String _path(String file) => '${dir!.path}${Platform.pathSeparator}$file';

  /// Archivo de [id] si está con [quality] o mejor ([any]: con la que sea).
  String? pathOf(String id, AudioQuality quality, {bool any = false}) {
    final c = _items[id];
    if (c == null || (!any && c.quality.index > quality.index)) return null;
    final p = _path(c.file);
    if (File(p).existsSync()) return p;
    _items.remove(id);
    return null;
  }

  /// Sonó recién: pasa al final de la fila de borrado.
  void touch(String id) {
    final c = _items.remove(id);
    if (c == null) return;
    _items[id] = c;
    unawaited(_save());
  }

  bool _writing = false;

  Future<void> store(
    String id,
    AudioQuality quality,
    String mime,
    List<Uint8List> blocks,
  ) async {
    if (dir == null || limitMb == 0 || _writing) return;
    final old = _items[id];
    if (old != null && old.quality.index <= quality.index) return;
    final size = blocks.fold(0, (s, b) => s + b.length);
    // Una mezcla de horas vaciaría la caché.
    if (size > limitMb * 1024 * 1024 ~/ 4) return;
    _writing = true;
    try {
      final file =
          '$id.${quality.name}.${mime.contains('webm') ? 'webm' : 'm4a'}';
      final tmp = File(_path('$file.part'));
      final sink = tmp.openWrite();
      try {
        for (final b in blocks) {
          sink.add(b);
        }
      } finally {
        await sink.close();
      }
      await tmp.rename(_path(file));
      if (old != null) await _delete(old);
      _items
        ..remove(id)
        ..[id] = CachedAudio(id, file, size, quality);
      await _trim();
    } catch (e) {
      Diag.log('caché de canciones: no se pudo guardar ($e)');
    } finally {
      _writing = false;
    }
    notifyListeners();
  }

  /// Qué borrar para respetar los límites ([items] de vieja a nueva).
  static List<String> pick(
    Map<String, int> items, {
    required int maxBytes,
    int max = maxSongs,
  }) {
    var n = items.length;
    var total = items.values.fold(0, (s, v) => s + v);
    final out = <String>[];
    for (final e in items.entries) {
      if (n <= max && total <= maxBytes) break;
      out.add(e.key);
      n--;
      total -= e.value;
    }
    return out;
  }

  Future<void> _trim() async {
    final drop = pick({
      for (final e in _items.entries) e.key: e.value.size,
    }, maxBytes: limitMb * 1024 * 1024);
    for (final id in drop) {
      await _delete(_items.remove(id)!);
    }
    await _save();
  }

  /// Cambió el límite en Ajustes.
  Future<void> applyLimit() async {
    if (dir == null) return;
    await _trim();
    notifyListeners();
  }

  /// No abre: se olvida y la próxima vez suena por internet.
  Future<void> remove(String id) async {
    final c = _items.remove(id);
    if (c == null) return;
    await _delete(c);
    await _save();
    notifyListeners();
  }

  Future<void> clear() async {
    for (final c in _items.values.toList()) {
      await _delete(c);
    }
    _items.clear();
    await _save();
    notifyListeners();
  }

  Future<void> _delete(CachedAudio c) async {
    try {
      await File(_path(c.file)).delete();
    } catch (_) {
      // Windows no deja borrar lo que está sonando: se limpia al arrancar.
    }
  }

  Future<void> _saves = Future.value();

  /// Guarda el índice. Una escritura a la vez y por archivo aparte que
  /// después se renombra: dos guardados juntos o un cierre a mitad ya no
  /// dejan un índice roto.
  Future<void> _save() {
    if (dir == null) return Future.value();
    return _saves = _saves.then((_) async {
      try {
        final tmp = File('${_index.path}.tmp');
        await tmp.writeAsString(
          jsonEncode([for (final c in _items.values) c.toJson()]),
          flush: true,
        );
        await tmp.rename(_index.path);
      } catch (_) {}
    });
  }
}

class CachedAudio {
  CachedAudio(this.id, this.file, this.size, this.quality);
  factory CachedAudio.fromJson(Map<String, dynamic> j) => CachedAudio(
    j['id'] as String,
    j['f'] as String,
    (j['s'] as num).toInt(),
    AudioQuality.values.byName(j['q'] as String),
  );
  final String id, file;
  final int size;
  final AudioQuality quality;
  Map<String, Object?> toJson() => {
    'id': id,
    'f': file,
    's': size,
    'q': quality.name,
  };
}
