import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio_proxy.dart';
import 'diag.dart';
import 'library.dart';
import 'models.dart';
import 'music_source.dart';
import 'platform.dart';
import 'settings.dart';
import 'ytdlp.dart';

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
        List<Object?> old;
        try {
          old = raw == null ? const [] : jsonDecode(raw) as List;
        } catch (e) {
          // La lista vieja ilegible no impide abrir la app.
          Diag.log('descargas: lista vieja ilegible ($e)');
          old = const [];
        }
        for (final e in old) {
          try {
            final t = Track.fromJson(e! as Map<String, dynamic>);
            final f = _file(t.id);
            if (f.existsSync()) {
              db.putDownload(t, f.path, f.lengthSync(), null);
            }
          } catch (_) {}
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
      _readQueue();
      final raw = db.get('', _autoKey);
      if (raw != null) {
        _auto.addAll((jsonDecode(raw) as List).cast<String>());
        _auto.removeWhere((id) => !_saved.containsKey(id));
      }
    } catch (_) {}
    if (isWindows) await YtDlp.stopBackground(_dir);
    await importFinished();
    if (_queue.isNotEmpty) await _saveQueue();
  }

  // --- Pendientes: sobreviven al cierre de la app (05.27) ---

  /// Lo que falta bajar, en orden. Lo leen también DownloadWorker.kt y el
  /// proceso aparte de Windows.
  final Map<String, PendingDownload> _queue = {};
  List<PendingDownload> get pending => List.unmodifiable(_queue.values);
  static const maxTries = 5;

  File get _queueFile =>
      File('${_dir.path}${Platform.pathSeparator}queue.json');

  void _readQueue() {
    if (!_queueFile.existsSync()) return;
    try {
      final j = jsonDecode(_queueFile.readAsStringSync()) as Map;
      for (final e in j['items'] as List) {
        final p = PendingDownload.fromJson((e as Map).cast<String, dynamic>());
        if (!_saved.containsKey(p.track.id)) _queue[p.track.id] = p;
      }
    } catch (e) {
      Diag.log('descargas: lista de pendientes ilegible ($e)');
    }
  }

  Future<void> _saveQueue() async {
    try {
      // Sin espera: la app puede cerrarse en cualquier momento.
      final tmp = File('${_queueFile.path}.tmp')
        ..writeAsStringSync(
          jsonEncode({
            'wifi': settings.autoDownloadWifi,
            'items': [for (final p in _queue.values) p.toJson()],
          }),
        );
      tmp.renameSync(_queueFile.path);
    } catch (e) {
      Diag.log('descargas: no se pudo anotar lo pendiente ($e)');
    }
    await _tellSystem(pending: _queue.length);
  }

  static const _ch = MethodChannel('sonora/platform');

  @visibleForTesting
  static bool tellInTests = false;

  /// Android: cuántas faltan, y que la app sigue viva descargando.
  Future<void> _tellSystem({int? pending}) async {
    if (!isAndroid && !tellInTests) return;
    try {
      await _ch
          .invokeMethod<void>('bgDownloads', {
            'pending': ?pending,
            'wifiOnly':
                settings.autoDownloadWifi && _queue.values.every((p) => p.auto),
          })
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // Sin actividad (o en pruebas): el trabajo ya programado sigue.
    }
  }

  /// Reemplaza las automáticas pendientes por [tracks].
  Future<void> planAuto(List<Track> tracks) async {
    _queue.removeWhere((_, p) => p.auto);
    for (final t in tracks) {
      if (_saved.containsKey(t.id)) continue;
      _queue.putIfAbsent(
        t.id,
        () => PendingDownload(t, AudioQuality.high, auto: true),
      );
    }
    await _saveQueue();
  }

  /// Suma a la biblioteca lo que se terminó de bajar con la app cerrada.
  Future<int> importFinished() async {
    if (!supported || _queue.isEmpty) return 0;
    var n = 0;
    for (final p in _queue.values.toList()) {
      final t = p.track;
      if (_saved.containsKey(t.id) || progress.containsKey(t.id)) continue;
      for (final ext in const ['m4a', 'webm']) {
        final f = _file(t.id, ext);
        if (!f.existsSync()) continue;
        try {
          final r = await f.open();
          final head = await r.read(12);
          await r.close();
          if (audioExtension(head) == null) {
            await f.delete();
            continue;
          }
          _register(t, f.path, f.lengthSync(), p.quality, p.auto);
          n++;
        } catch (e) {
          Diag.log('descargas: ${t.id} no se pudo sumar ($e)');
        }
        break;
      }
    }
    if (n > 0) {
      Diag.log('descargas: $n terminadas en segundo plano');
      await _saveQueue();
      notifyListeners();
    }
    return n;
  }

  void _register(Track t, String path, int size, AudioQuality q, bool auto) {
    tracks.insert(0, t);
    _saved[t.id] = (path, size);
    _broken.remove(t.id);
    _queue.remove(t.id);
    if (auto) {
      _auto.add(t.id);
      _saveAuto();
    }
    db.putDownload(t, path, size, q.name);
  }

  /// Sigue con las que pidió la persona y quedaron a medias.
  Future<void> resumePending() async {
    await importFinished();
    for (final p in _queue.values.where((p) => !p.auto).toList()) {
      if (source.blocked) return;
      await download(p.track);
    }
  }

  /// La app se cierra. En Windows sigue un proceso aparte.
  Future<void> handOver() async {
    if (!supported || _queue.isEmpty || !isWindows) return;
    if (source.blocked) return;
    await YtDlp.downloadInBackground(_dir, pending);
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
    final wait = _queue[t.id] ?? PendingDownload(t, quality, auto: auto);
    if (!auto) wait.auto = false;
    _queue[t.id] = wait;
    await _saveQueue();
    // Señal de vida: mientras tanto el sistema no baja lo mismo.
    final beat = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _tellSystem(),
    );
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
      _register(t, done.path, received, quality, wait.auto);
      await _saveQueue();
      return true;
    } catch (e) {
      errors[t.id] = '$e';
      Diag.log('descarga ${t.id} falló: $e');
      if (tmp.existsSync()) await tmp.delete();
      if (++wait.tries >= maxTries) _queue.remove(t.id);
      await _saveQueue();
      return false;
    } finally {
      beat.cancel();
      client.close();
      if (local != null) AudioProxy.instance.release(local);
      progress.remove(t.id);
      notifyListeners();
    }
  }

  Future<void> remove(Track t) async {
    tracks.remove(t);
    final path = _saved.remove(t.id)?.$1;
    if (_queue.remove(t.id) != null) await _saveQueue();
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

/// Una descarga que falta terminar.
class PendingDownload {
  PendingDownload(
    this.track,
    this.quality, {
    this.auto = false,
    this.tries = 0,
  });
  factory PendingDownload.fromJson(Map<String, dynamic> j) => PendingDownload(
    Track.fromJson((j['t'] as Map).cast<String, dynamic>()),
    AudioQuality.values.asNameMap()[j['q']] ?? AudioQuality.high,
    auto: j['auto'] == true,
    tries: (j['n'] as num?)?.toInt() ?? 0,
  );
  final Track track;
  final AudioQuality quality;
  bool auto;
  int tries;
  Map<String, Object?> toJson() => {
    't': track.toJson(),
    'q': quality.name,
    'auto': auto,
    'n': tries,
  };
}
