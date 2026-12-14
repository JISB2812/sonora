import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'music_source.dart';
import 'settings.dart';

/// Descargas para escuchar sin conexión (Android, TV y Windows).
class Downloads extends ChangeNotifier {
  Downloads(this.source, this.settings);

  final MusicSource source;
  final Settings settings;
  late SharedPreferences _p;
  late Directory _dir;

  /// Canciones descargadas, más recientes primero.
  final List<Track> tracks = [];
  final Map<String, double> progress = {};
  final Map<String, String> errors = {};

  bool get supported => !kIsWeb;

  Future<void> load() async {
    if (!supported) return;
    _p = await SharedPreferences.getInstance();
    _dir = Directory(
      '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}downloads',
    );
    await _dir.create(recursive: true);
    final raw = _p.getString('downloads');
    if (raw != null) {
      tracks.addAll(
        (jsonDecode(raw) as List)
            .map((e) => Track.fromJson(e as Map<String, dynamic>))
            .where((t) => _file(t.id).existsSync()),
      );
    }
  }

  File _file(String id) =>
      File('${_dir.path}${Platform.pathSeparator}$id.audio');

  bool isDownloaded(Track t) => supported && tracks.contains(t);
  bool isDownloading(Track t) => progress.containsKey(t.id);

  /// Ruta local si está descargada.
  String? localPath(String id) {
    if (!supported) return null;
    final f = _file(id);
    return tracks.any((t) => t.id == id) && f.existsSync() ? f.path : null;
  }

  void _save() => _p.setString(
    'downloads',
    jsonEncode(tracks.map((t) => t.toJson()).toList()),
  );

  Future<void> download(Track t) async {
    if (!supported || isDownloaded(t) || isDownloading(t)) return;
    progress[t.id] = 0;
    errors.remove(t.id);
    notifyListeners();
    final tmp = File('${_file(t.id).path}.part');
    final client = http.Client();
    try {
      final src = await source.audioUrl(
        t.id,
        quality: settings.downloadQuality,
      );
      final req = http.Request('GET', src.url)..headers.addAll(src.headers);
      final res = await client.send(req);
      if (res.statusCode >= 400) throw Exception('HTTP ${res.statusCode}');
      final total = res.contentLength ?? 0;
      var received = 0;
      final sink = tmp.openWrite();
      var lastNotify = DateTime.now();
      await for (final chunk in res.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0 &&
            DateTime.now().difference(lastNotify).inMilliseconds > 300) {
          progress[t.id] = received / total;
          lastNotify = DateTime.now();
          notifyListeners();
        }
      }
      await sink.close();
      await tmp.rename(_file(t.id).path);
      tracks.insert(0, t);
      _save();
    } catch (e) {
      errors[t.id] = '$e';
      if (tmp.existsSync()) await tmp.delete();
    } finally {
      client.close();
      progress.remove(t.id);
      notifyListeners();
    }
  }

  Future<void> remove(Track t) async {
    tracks.remove(t);
    final f = _file(t.id);
    if (f.existsSync()) await f.delete();
    _save();
    notifyListeners();
  }

  int get totalBytes => tracks.fold(0, (s, t) {
    final f = _file(t.id);
    return s + (f.existsSync() ? f.lengthSync() : 0);
  });
}
