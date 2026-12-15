import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'settings.dart';

/// Windows: usa yt-dlp (muy mantenido) + deno para resolver el audio.
/// Ambos se descargan una vez en %LOCALAPPDATA%\Sonora y yt-dlp se
/// actualiza solo cada 3 días.
class YtDlp {
  static const _ytdlpUrl =
      'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe';
  static const _denoUrl =
      'https://github.com/denoland/deno/releases/latest/download/deno-x86_64-pc-windows-msvc.zip';

  static Directory get _dir => Directory(
    '${Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path}\\Sonora\\bin',
  );

  static Future<void>? _setup;

  static Future<File> _download(String url, String name) async {
    final res = await http.get(Uri.parse(url));
    if (res.statusCode != 200) {
      throw Exception('Descarga $name: HTTP ${res.statusCode}');
    }
    final f = File('${_dir.path}\\$name');
    await f.writeAsBytes(res.bodyBytes);
    return f;
  }

  static Future<void> _ensure() async {
    await _dir.create(recursive: true);
    final ytdlp = File('${_dir.path}\\yt-dlp.exe');
    if (!ytdlp.existsSync()) await _download(_ytdlpUrl, 'yt-dlp.exe');
    final deno = File('${_dir.path}\\deno.exe');
    if (!deno.existsSync()) {
      final zip = await _download(_denoUrl, 'deno.zip');
      final r = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        'Expand-Archive -Force -Path "${zip.path}" -DestinationPath "${_dir.path}"',
      ]);
      if (r.exitCode != 0) {
        throw Exception('No se pudo descomprimir deno: ${r.stderr}');
      }
      await zip.delete();
    }
    // Autoactualización de yt-dlp.
    final stamp = File('${_dir.path}\\updated');
    if (!stamp.existsSync() ||
        DateTime.now().difference(stamp.lastModifiedSync()).inDays >= 3) {
      await stamp.writeAsString('${DateTime.now()}');
      Process.run(ytdlp.path, ['-U']);
    }
  }

  static Future<void> _ready() async {
    _setup ??= _ensure();
    try {
      await _setup;
    } catch (_) {
      _setup = null;
      rethrow;
    }
  }

  /// Búsqueda de respaldo (YouTube, lista plana, sin resolver audio).
  /// Devuelve mapas {id, title, artist, d}.
  static Future<List<Map<String, dynamic>>> search(
    String query, {
    int start = 1,
    int count = 30,
  }) async {
    await _ready();
    final url = 'ytsearch${start + count - 1}:$query';
    final r = await Process.run('${_dir.path}\\yt-dlp.exe', [
      '--flat-playlist',
      '-J',
      '--playlist-items',
      '$start:${start + count - 1}',
      '--no-warnings',
      url,
    ], stdoutEncoding: utf8);
    if (r.exitCode != 0) {
      throw Exception('yt-dlp: ${(r.stderr as String).trim()}');
    }
    final data = jsonDecode(r.stdout as String) as Map<String, dynamic>;
    final out = <Map<String, dynamic>>[];
    for (final e in (data['entries'] as List? ?? const [])) {
      if (e is! Map) continue;
      final id = e['id'];
      if (id is! String || id.length != 11) continue;
      final artists = e['artists'];
      final artist = (artists is List && artists.isNotEmpty)
          ? artists.join(', ')
          : (e['channel'] ?? e['uploader'] ?? '') as String;
      out.add({
        'id': id,
        'title': (e['title'] ?? '') as String,
        'artist': artist.replaceAll(RegExp(r'\s*-\s*Topic$'), ''),
        'd': ((e['duration'] as num?) ?? 0).toInt(),
      });
    }
    return out;
  }

  static Future<String> audioUrl(String id, AudioQuality quality) async {
    await _ready();
    final r = await Process.run('${_dir.path}\\yt-dlp.exe', [
      '--js-runtimes',
      'deno:${_dir.path}\\deno.exe',
      '-f',
      switch (quality) {
        AudioQuality.high => 'bestaudio[ext=m4a]/bestaudio',
        AudioQuality.normal =>
          'bestaudio[abr<=140][ext=m4a]/bestaudio[abr<=140]/worstaudio',
        AudioQuality.low => 'worstaudio[ext=m4a]/worstaudio',
      },
      '-g',
      '--no-playlist',
      '--no-warnings',
      'https://www.youtube.com/watch?v=$id',
    ]);
    final url = (r.stdout as String).trim().split('\n').first.trim();
    if (r.exitCode != 0 || !url.startsWith('http')) {
      throw Exception('yt-dlp: ${(r.stderr as String).trim()}');
    }
    return url;
  }
}
