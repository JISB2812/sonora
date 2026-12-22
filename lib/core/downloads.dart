import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio_proxy.dart';
import 'diag.dart';
import 'library.dart';
import 'models.dart';
import 'music_source.dart';
import 'settings.dart';

/// Descargas para escuchar sin conexión (Android, TV y Windows).
class Downloads extends ChangeNotifier {
  Downloads(this.source, this.settings, this.db);

  final MusicSource source;
  final Settings settings;
  final LibraryDb db;
  late Directory _dir;

  /// Canciones descargadas, más recientes primero.
  final List<Track> tracks = [];
  final Map<String, double> progress = {};
  final Map<String, String> errors = {};

  bool get supported => !kIsWeb;

  Future<void> load() async {
    if (!supported) return;
    _dir = Directory(
      '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}downloads',
    );
    await _dir.create(recursive: true);
    if (db.get('', 'downloadsMigrated') == null) {
      // Lista vieja (SharedPreferences) → tabla downloads con metadatos.
      final raw = (await SharedPreferences.getInstance()).getString(
        'downloads',
      );
      db.tx(() {
        for (final e in (raw == null ? const [] : jsonDecode(raw) as List)) {
          final t = Track.fromJson(e as Map<String, dynamic>);
          final f = _file(t.id);
          if (f.existsSync()) db.putDownload(t, f.path, f.lengthSync(), null);
        }
        db.set('', 'downloadsMigrated', '1');
      });
    }
    for (final (t, path, size, _) in db.downloads()) {
      if (File(path).existsSync()) {
        tracks.add(t);
        _saved[t.id] = (path, size);
      } else {
        db.removeDownload(t.id);
      }
    }
    try {
      final raw = db.get('', _autoKey);
      if (raw != null) {
        _auto.addAll((jsonDecode(raw) as List).cast<String>());
        _auto.removeWhere((id) => !_saved.containsKey(id));
      }
    } catch (_) {}
  }

  static const _autoKey = 'autoDownloads';

  /// Archivo y tamaño de cada descarga (id → ruta, bytes).
  final Map<String, (String, int)> _saved = {};

  /// Las que guardó Sonora sola: se pueden borrar para hacer lugar. Las que
  /// eligió la persona no se tocan nunca.
  final Set<String> _auto = {};
  final Set<String> _broken = {};

  bool isAuto(String id) => _auto.contains(id);
  int get autoCount => _auto.length;
  Map<String, int> get autoSizes => {
    for (final id in _auto) id: _saved[id]?.$2 ?? 0,
  };

  void _saveAuto() => db.set('', _autoKey, jsonEncode(_auto.toList()));

  File _file(String id, [String ext = 'audio']) =>
      File('${_dir.path}${Platform.pathSeparator}$id.$ext');

  bool isDownloaded(Track t) => supported && _saved.containsKey(t.id);
  bool isDownloading(Track t) => progress.containsKey(t.id);

  /// Ruta local si está descargada.
  String? localPath(String id) {
    final path = supported && !_broken.contains(id) ? _saved[id]?.$1 : null;
    return path != null && File(path).existsSync() ? path : null;
  }

  /// El reproductor no pudo abrir el archivo: esta canción vuelve a sonar por
  /// internet. Si era automática se borra, y más adelante se baja de nuevo.
  Future<void> reportBroken(Track t) async {
    _broken.add(t.id);
    if (isAuto(t.id)) await remove(t);
  }

  /// Formato según los primeros bytes, o null si no es audio (por ejemplo,
  /// una página de error).
  static String? audioExtension(List<int> h) {
    if (h.length < 12) return null;
    if (h[4] == 0x66 && h[5] == 0x74 && h[6] == 0x79 && h[7] == 0x70) {
      return 'm4a';
    }
    if (h[0] == 0x1A && h[1] == 0x45 && h[2] == 0xDF && h[3] == 0xA3) {
      return 'webm';
    }
    return null;
  }

  /// Guarda la canción. [auto]: la eligió Sonora por ser de las más
  /// escuchadas, en la calidad máxima. Devuelve si quedó guardada.
  Future<bool> download(Track t, {bool auto = false}) async {
    if (!supported) return false;
    if (isDownloaded(t)) {
      // La persona la pidió: deja de ser automática y ya no se borra sola.
      if (!auto && _auto.remove(t.id)) {
        _saveAuto();
        notifyListeners();
      }
      return true;
    }
    if (isDownloading(t)) return false;
    final quality = auto ? AudioQuality.high : settings.downloadQuality;
    progress[t.id] = 0;
    errors.remove(t.id);
    notifyListeners();
    final tmp = _file(t.id, 'part');
    final client = http.Client();
    Uri? local;
    try {
      final src = await source.downloadUrl(t.id, quality);
      if (AudioProxy.isLocal(src.url)) local = src.url;
      final req = http.Request('GET', src.url)..headers.addAll(src.headers);
      final res = await client.send(req).timeout(const Duration(seconds: 60));
      if (res.statusCode >= 400) throw Exception('HTTP ${res.statusCode}');
      final total = res.contentLength ?? 0;
      var received = 0;
      final head = <int>[];
      final sink = tmp.openWrite();
      try {
        var lastNotify = DateTime.now();
        // Sin datos por un minuto = conexión muerta.
        await for (final chunk in res.stream.timeout(
          const Duration(seconds: 60),
        )) {
          if (head.length < 12) head.addAll(chunk.take(12 - head.length));
          sink.add(chunk);
          received += chunk.length;
          if (total > 0 &&
              DateTime.now().difference(lastNotify).inMilliseconds > 300) {
            progress[t.id] = received / total;
            lastNotify = DateTime.now();
            notifyListeners();
          }
        }
      } finally {
        await sink.close();
      }
      if (total > 0 && received != total) {
        throw Exception('descarga incompleta ($received de $total bytes)');
      }
      final ext = audioExtension(head);
      if (ext == null) throw Exception('la respuesta no es audio');
      final done = await tmp.rename(_file(t.id, ext).path);
      tracks.insert(0, t);
      _saved[t.id] = (done.path, received);
      _broken.remove(t.id);
      if (auto) {
        _auto.add(t.id);
        _saveAuto();
      }
      db.putDownload(t, done.path, received, quality.name);
      return true;
    } catch (e) {
      errors[t.id] = '$e';
      Diag.log('descarga ${t.id} falló: $e');
      if (tmp.existsSync()) await tmp.delete();
      return false;
    } finally {
      client.close();
      if (local != null) AudioProxy.instance.release(local);
      progress.remove(t.id);
      notifyListeners();
    }
  }

  Future<void> remove(Track t) async {
    tracks.remove(t);
    final path = _saved.remove(t.id)?.$1;
    if (_auto.remove(t.id)) _saveAuto();
    db.removeDownload(t.id);
    notifyListeners();
    try {
      if (path != null) await File(path).delete();
    } catch (e) {
      // Windows no deja borrar un archivo que está sonando.
      Diag.log('no se pudo borrar $path: $e');
    }
  }

  int get totalBytes => _saved.values.fold(0, (s, f) => s + f.$2);
}
