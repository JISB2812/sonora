import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;

import 'diag.dart';
import 'downloads.dart' show PendingDownload;
import 'settings.dart';

/// Windows: usa yt-dlp (muy mantenido) + deno para resolver el audio.
/// Ambos se descargan una vez en %LOCALAPPDATA%\Sonora y yt-dlp se
/// actualiza solo cada 3 días.
class YtDlp {
  static const _ytdlpRepo = 'yt-dlp/yt-dlp';
  static const _ytdlpAsset = 'yt-dlp.exe';
  static const _denoRepo = 'denoland/deno';
  static const _denoAsset = 'deno-x86_64-pc-windows-msvc.zip';

  static Directory get _dir => Directory(
    '${Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path}\\Sonora\\bin',
  );

  static Future<void>? _setup;

  /// Baja [asset] de la última Release de [repo] y verifica su SHA-256
  /// (plan 2 · 09.26): la huella sale de la API de GitHub («digest») o del
  /// archivo de sumas que publica el proyecto. Si no coincide, no se usa.
  static Future<File> _download(String repo, String asset, String name) async {
    final want = await _expectedSha(repo, asset);
    final url = 'https://github.com/$repo/releases/latest/download/$asset';
    final res = await http
        .get(Uri.parse(url))
        .timeout(const Duration(minutes: 4));
    if (res.statusCode != 200) {
      throw Exception('Descarga $name: HTTP ${res.statusCode}');
    }
    if (want == null) {
      Diag.log('$name: sin huella publicada para verificar');
    } else if (!shaMatches(res.bodyBytes, want)) {
      throw Exception('Descarga $name: la huella SHA-256 no coincide');
    }
    // Se escribe aparte y se renombra: si la app se cierra a mitad, no queda
    // un programa cortado que después falle para siempre.
    final part = File('${_dir.path}\\$name.part');
    await part.writeAsBytes(res.bodyBytes, flush: true);
    return part.rename('${_dir.path}\\$name');
  }

  static Future<String?> _expectedSha(String repo, String asset) async {
    try {
      final r = await http
          .get(
            Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
            headers: {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) {
        final sha = expectedSha(jsonDecode(r.body) as Map, asset);
        if (sha != null) return sha;
      }
    } catch (_) {}
    // Respaldo: SHA2-256SUMS (yt-dlp) o <asset>.sha256sum (deno).
    for (final f in ['SHA2-256SUMS', '$asset.sha256sum']) {
      try {
        final r = await http
            .get(
              Uri.parse('https://github.com/$repo/releases/latest/download/$f'),
            )
            .timeout(const Duration(seconds: 15));
        if (r.statusCode != 200) continue;
        final sha = shaFromText(r.body, asset);
        if (sha != null) return sha;
      } catch (_) {}
    }
    return null;
  }

  /// Huella del asset [name] en la respuesta de `releases/latest`.
  static String? expectedSha(Map release, String name) {
    for (final a in (release['assets'] as List? ?? const [])) {
      if (a is Map && a['name'] == name) {
        final d = a['digest'];
        if (d is String && d.startsWith('sha256:')) {
          return d.substring(7).toLowerCase();
        }
      }
    }
    return null;
  }

  /// Huella en un archivo de sumas: la línea que nombra [name] o, si el
  /// archivo es de un solo asset, el único hash que trae.
  static String? shaFromText(String text, String name) {
    final hex = RegExp(r'\b[0-9a-fA-F]{64}\b');
    for (final l in text.split('\n')) {
      final m = hex.firstMatch(l);
      if (m != null && l.contains(name)) return m.group(0)!.toLowerCase();
    }
    final all = hex.allMatches(text).toList();
    return all.length == 1 ? all.first.group(0)!.toLowerCase() : null;
  }

  static bool shaMatches(List<int> bytes, String hex) =>
      sha256.convert(bytes).toString() == hex.toLowerCase();

  static Future<void> _ensure() async {
    await _dir.create(recursive: true);
    final ytdlp = File('${_dir.path}\\yt-dlp.exe');
    if (!ytdlp.existsSync()) {
      await _download(_ytdlpRepo, _ytdlpAsset, 'yt-dlp.exe');
    }
    final deno = File('${_dir.path}\\deno.exe');
    if (!deno.existsSync()) {
      final zip = await _download(_denoRepo, _denoAsset, 'deno.zip');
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
      // Se espera: actualizar reemplaza el .exe y mientras tanto no abre.
      try {
        await Process.run(ytdlp.path, [
          '-U',
        ]).timeout(const Duration(seconds: 60));
      } catch (e) {
        Diag.log('yt-dlp: no se pudo actualizar ($e)');
      }
    }
  }

  /// Ejecuta yt-dlp con límite de tiempo y lo cierra si se pasa (antes
  /// quedaba corriendo de fondo). Si el programa está dañado, se vuelve a
  /// bajar la próxima vez.
  static Future<ProcessResult> _run(List<String> args, Duration limit) async {
    final exe = '${_dir.path}\\yt-dlp.exe';
    final Process p;
    try {
      p = await Process.start(exe, args);
    } on ProcessException catch (e) {
      Diag.log('yt-dlp no arranca: $e');
      try {
        await File(exe).delete();
      } catch (_) {}
      _setup = null;
      throw Exception('yt-dlp no arranca: ${e.message}');
    }
    final out = p.stdout.transform(const Utf8Decoder(allowMalformed: true));
    final err = p.stderr.transform(const Utf8Decoder(allowMalformed: true));
    final both = Future.wait([out.join(), err.join()]);
    final code = await p.exitCode.timeout(
      limit,
      onTimeout: () {
        p.kill();
        throw TimeoutException('yt-dlp tardó demasiado', limit);
      },
    );
    final r = await both;
    return ProcessResult(p.pid, code, r[0], r[1]);
  }

  /// Prepara yt-dlp y deno (al abrir la app, para que la primera canción no
  /// tenga que esperar la descarga).
  static Future<void> ready() => _ready();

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
    final r = await _run([
      '--flat-playlist',
      '-J',
      '--playlist-items',
      '$start:${start + count - 1}',
      '--no-warnings',
      url,
    ], const Duration(seconds: 20));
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

  static String _format(AudioQuality q) => switch (q) {
    AudioQuality.high => 'bestaudio[ext=m4a]/bestaudio',
    AudioQuality.normal =>
      'bestaudio[abr<=140][ext=m4a]/bestaudio[abr<=140]/worstaudio',
    AudioQuality.low => 'worstaudio[ext=m4a]/worstaudio',
  };

  // --- Descargas con Sonora cerrada (plan 2 · 05.27) ---

  /// Argumentos de yt-dlp para bajar [items] a [dir]. Escribe `.part` y
  /// renombra al terminar: si se corta, no queda una canción a medias.
  @visibleForTesting
  static List<String> backgroundArgs(
    String dir,
    String bin,
    List<PendingDownload> items,
  ) => [
    '--js-runtimes',
    'deno:$bin\\deno.exe',
    '-f',
    _format(items.first.quality),
    '-o',
    '$dir\\%(id)s.%(ext)s',
    '--no-playlist',
    '--no-mtime',
    '--no-warnings',
    '--ignore-errors',
    '--retries',
    '5',
    '--sleep-interval',
    '3',
    '--max-sleep-interval',
    '8',
    for (final p in items) 'https://www.youtube.com/watch?v=${p.track.id}',
  ];

  static File _pid(Directory d) => File('${d.path}\\segundo-plano.pid');

  /// Deja un proceso aparte bajando lo pendiente (hasta 20 canciones).
  static Future<void> downloadInBackground(
    Directory dir,
    List<PendingDownload> items,
  ) async {
    final exe = '${_dir.path}\\yt-dlp.exe';
    if (items.isEmpty || !File(exe).existsSync()) return;
    // Primero las que pidió la persona.
    final list = [
      ...items.where((p) => !p.auto),
      ...items.where((p) => p.auto),
    ].take(20).toList();
    final p = await Process.start(
      exe,
      backgroundArgs(dir.path, _dir.path, list),
      mode: ProcessStartMode.detached,
    );
    await _pid(dir).writeAsString('${p.pid}');
    Diag.log('descargas: siguen ${list.length} con Sonora cerrada');
  }

  /// Sonora volvió: el proceso aparte se detiene y sigue ella.
  static Future<void> stopBackground(Directory dir) async {
    final f = _pid(dir);
    try {
      if (!f.existsSync()) return;
      final pid = int.tryParse(f.readAsStringSync().trim());
      f.deleteSync();
      if (pid == null) return;
      // El número puede ser ya de otro programa: se confirma el nombre.
      await Process.run('taskkill', [
        '/F',
        '/T',
        '/FI',
        'PID eq $pid',
        '/FI',
        'IMAGENAME eq yt-dlp.exe',
      ]).timeout(const Duration(seconds: 5));
    } catch (e) {
      Diag.log('descargas: no se pudo detener el proceso aparte ($e)');
    }
  }

  static Future<String> audioUrl(String id, AudioQuality quality) async {
    await _ready();
    final r = await _run([
      '--js-runtimes',
      'deno:${_dir.path}\\deno.exe',
      '-f',
      _format(quality),
      '-g',
      '--no-playlist',
      '--no-warnings',
      'https://www.youtube.com/watch?v=$id',
    ], const Duration(seconds: 25));
    final url = (r.stdout as String).trim().split('\n').first.trim();
    if (r.exitCode != 0 || !url.startsWith('http')) {
      throw Exception('yt-dlp: ${(r.stderr as String).trim()}');
    }
    return url;
  }
}
