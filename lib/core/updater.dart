import 'dart:async';
import 'dart:convert';

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';

import 'device_form.dart';
import 'diag.dart';
import 'platform.dart';
import 'scheduler.dart';
import 'shutdown.dart';

/// Número de compilación inyectado por CI con --dart-define=BUILD=N.
const int kBuild = int.fromEnvironment('BUILD', defaultValue: 0);
const String kRepo = 'JISB2812/sonora';

/// Versión de la app (pubspec), leída al iniciar.
String appVersion = '';

/// Entorno: 'prod' en las Releases (CI), 'dev' al compilar en un equipo.
const String kEnv = String.fromEnvironment('ENV', defaultValue: 'dev');

enum UpdateStatus {
  idle,
  checking,
  upToDate,
  downloading,
  ready,
  installing,
  error,
}

/// Busca la última Release en GitHub y, en Android/Android TV,
/// descarga el APK de la arquitectura del equipo y lanza el instalador.
class Updater extends ChangeNotifier {
  UpdateStatus status = UpdateStatus.idle;
  int? latestBuild;
  int progress = 0;
  String? message;

  bool get supported => (isAndroid || isWindows) && kBuild > 0;

  /// Canal: false = estable (Releases normales), true = beta (también
  /// las de prueba, que salen antes).
  bool beta = false;

  /// Release a instalar del listado de GitHub: la de número más alto
  /// mayor que [current]; en estable se ignoran las de prueba.
  static Map<String, dynamic>? pickRelease(
    List<Map<String, dynamic>> releases, {
    required bool beta,
    required int current,
  }) {
    Map<String, dynamic>? best;
    var bestN = current;
    for (final r in releases) {
      if (r['draft'] == true) continue;
      if (!beta && r['prerelease'] == true) continue;
      final n = buildOf(r);
      if (n != null && n > bestN) {
        best = r;
        bestN = n;
      }
    }
    return best;
  }

  /// La Release estable anterior a [current] (para volver atrás).
  static Map<String, dynamic>? previousRelease(
    List<Map<String, dynamic>> releases, {
    required int current,
  }) {
    Map<String, dynamic>? best;
    var bestN = 0;
    for (final r in releases) {
      if (r['draft'] == true || r['prerelease'] == true) continue;
      final n = buildOf(r);
      if (n != null && n < current && n > bestN) {
        best = r;
        bestN = n;
      }
    }
    return best;
  }

  static int? buildOf(Map<String, dynamic> r) =>
      int.tryParse('${r['tag_name']}'.replaceAll(RegExp(r'[^0-9]'), ''));

  Future<List<Map<String, dynamic>>> _releases() async {
    final res = await http
        .get(
          Uri.parse('https://api.github.com/repos/$kRepo/releases?per_page=30'),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    return (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
  }

  /// Windows: baja la versión estable anterior y la deja lista para
  /// instalar (por si la nueva falla). En Android el sistema no deja
  /// instalar una versión más vieja encima: allí se publica de nuevo la
  /// anterior con un número nuevo (workflow "Volver a una versión").
  Future<void> rollbackWindows() async {
    if (!isWindows || status == UpdateStatus.downloading) return;
    try {
      status = UpdateStatus.checking;
      notifyListeners();
      final prev = previousRelease(await _releases(), current: kBuild);
      if (prev == null) {
        throw Exception('no hay una versión anterior publicada');
      }
      latestBuild = buildOf(prev);
      final assets = (prev['assets'] as List).cast<Map<String, dynamic>>();
      final setup = assets.firstWhere(
        (a) => a['name'] == 'sonora-windows-setup.exe',
      );
      final sha = await _sha256For(setup, assets);
      if (sha == null) throw Exception('el instalador no trae huella SHA-256');
      await _downloadWindows(setup['browser_download_url'] as String, sha);
    } catch (e) {
      status = UpdateStatus.error;
      message = '$e';
      notifyListeners();
    }
  }

  /// Instalador de Windows ya descargado y verificado.
  String? readyPath;

  void start() {
    if (!supported) return;
    Scheduler.instance.add(
      'actualizaciones',
      const Duration(hours: 6),
      check,
      first: const Duration(seconds: 8),
      needsNet: true,
    );
  }

  Future<void> check({bool install = true}) async {
    if (!supported ||
        status == UpdateStatus.downloading ||
        status == UpdateStatus.ready) {
      return;
    }
    status = UpdateStatus.checking;
    notifyListeners();
    try {
      // Si la versión instalada es de otro tipo de equipo (por ejemplo la
      // de celular en la TV), se vuelve a bajar la misma, pero la correcta.
      final fix = DeviceInfo.mismatch;
      final rel = pickRelease(
        await _releases(),
        beta: beta,
        current: fix ? kBuild - 1 : kBuild,
      );
      if (rel == null) {
        status = UpdateStatus.upToDate;
        notifyListeners();
        return;
      }
      latestBuild = buildOf(rel);
      final assets = (rel['assets'] as List).cast<Map<String, dynamic>>();
      if (isWindows) {
        final setup = assets.firstWhere(
          (a) => a['name'] == 'sonora-windows-setup.exe',
        );
        final sha = await _sha256For(setup, assets);
        if (sha == null) {
          throw Exception('el instalador no trae huella SHA-256');
        }
        if (install) {
          await _downloadWindows(setup['browser_download_url'] as String, sha);
        }
        return;
      }
      // Cada tipo de equipo (celular, tablet, TV) baja su propia versión
      // y la arquitectura que su sistema ejecuta.
      final abis = DeviceInfo.abis.isEmpty
          ? [await androidAbi()]
          : DeviceInfo.abis;
      final asset = pickApk(assets, DeviceInfo.form, abis);
      if (asset == null) {
        throw Exception('la versión no trae APK para este equipo');
      }
      if (fix &&
          buildOf(rel) == kBuild &&
          !'${asset['name']}'.contains('-${DeviceInfo.form.name}-')) {
        status = UpdateStatus.upToDate;
        notifyListeners();
        return;
      }
      Diag.log(
        'actualización: ${asset['name']} (${DeviceInfo.form.label}, ${abis.join('/')})',
      );
      final sha = await _sha256For(asset, assets);
      if (sha == null) {
        Diag.log('actualización sin huella SHA-256: se instala sin verificar');
      }
      if (install) _install(asset['browser_download_url'] as String, sha);
    } catch (e) {
      status = UpdateStatus.error;
      message = '$e';
      notifyListeners();
    }
  }

  /// Huella SHA-256 esperada del APK: la que publica GitHub para el
  /// archivo ("digest") o, si no, la del SHA256SUMS.txt de la Release.
  Future<String?> _sha256For(
    Map<String, dynamic> asset,
    List<Map<String, dynamic>> assets,
  ) async {
    final d = asset['digest'] as String?;
    if (d != null && d.startsWith('sha256:')) return d.substring(7);
    try {
      final sums =
          assets.firstWhere(
                (a) => a['name'] == 'SHA256SUMS.txt',
              )['browser_download_url']
              as String;
      final res = await http
          .get(Uri.parse(sums))
          .timeout(const Duration(seconds: 15));
      return parseSha256Sums(res.body)[asset['name']];
    } catch (_) {
      return null;
    }
  }

  /// Lee un archivo "hash  nombre" por línea (formato de sha256sum).
  static Map<String, String> parseSha256Sums(String text) => {
    for (final l in text.split('\n'))
      if (RegExp(r'^[0-9a-f]{64}\s+\*?\S').hasMatch(l.trim()))
        l.trim().split(RegExp(r'\s+\*?')).last: l.trim().substring(0, 64),
  };

  /// Notas de la versión instalada (cuerpo de la Release bN), para
  /// mostrar "Novedades" una vez tras actualizar.
  static Future<String?> notesFor(int build) async {
    if (build <= 0) return null;
    try {
      final res = await http
          .get(
            Uri.parse(
              'https://api.github.com/repos/$kRepo/releases/tags/b$build',
            ),
            headers: {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final body = (jsonDecode(res.body) as Map)['body'] as String?;
      return body == null || body.trim().isEmpty ? null : body.trim();
    } catch (_) {
      return null;
    }
  }

  /// Windows: baja el instalador a la carpeta temporal y comprueba su
  /// huella antes de ofrecer "Instalar y reiniciar".
  Future<void> _downloadWindows(String url, String sha) async {
    status = UpdateStatus.downloading;
    progress = 0;
    notifyListeners();
    final f = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}sonora-setup-b$latestBuild.exe',
    );
    final client = http.Client();
    IOSink? sink;
    try {
      final res = await client
          .send(http.Request('GET', Uri.parse(url)))
          .timeout(stallLimit);
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final total = res.contentLength ?? 0;
      var got = 0;
      sink = f.openWrite();
      // Si deja de llegar, se corta: antes quedaba «descargando» para siempre.
      await for (final chunk in res.stream.timeout(stallLimit)) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) {
          final p = got * 100 ~/ total;
          if (p != progress) {
            progress = p;
            notifyListeners();
          }
        }
      }
      if (total > 0 && got != total) {
        throw Exception('la descarga quedó a medias ($got de $total bytes)');
      }
    } catch (_) {
      // El archivo a medias se suelta y se borra: Windows no deja volver a
      // escribirlo mientras siga abierto.
      await _closeQuietly(sink);
      sink = null;
      try {
        if (f.existsSync()) await f.delete();
      } catch (_) {}
      rethrow;
    } finally {
      await _closeQuietly(sink);
      client.close();
    }
    final digest = (await sha256.bind(f.openRead()).first).toString();
    if (digest != sha.toLowerCase()) {
      await f.delete();
      throw Exception(
        'La descarga no coincide con la publicada (posible archivo dañado). Se canceló por seguridad.',
      );
    }
    readyPath = f.path;
    status = UpdateStatus.ready;
    Diag.log('actualización b$latestBuild lista para instalar');
    notifyListeners();
  }

  /// Tiempo sin recibir nada antes de dar la descarga por cortada.
  static const stallLimit = Duration(seconds: 45);

  static Future<void> _closeQuietly(IOSink? s) async {
    try {
      await s?.close();
    } catch (_) {}
  }

  /// Ejecuta el instalador en modo silencioso y cierra Sonora; el
  /// instalador vuelve a abrirla al terminar.
  Future<void> installWindowsNow() async {
    final p = readyPath;
    if (p == null) return;
    status = UpdateStatus.installing;
    notifyListeners();
    await Process.start(p, const [
      '/SILENT',
      '/SUPPRESSMSGBOXES',
      '/NORESTART',
      '/CLOSEAPPLICATIONS',
    ], mode: ProcessStartMode.detached);
    await Shutdown.exitApp();
  }

  void _install(String url, String? sha256) {
    status = UpdateStatus.downloading;
    progress = 0;
    notifyListeners();
    OtaUpdate()
        .execute(
          url,
          destinationFilename: 'sonora-update.apk',
          sha256checksum: sha256,
        )
        .listen(
          (e) {
            switch (e.status) {
              case OtaStatus.DOWNLOADING:
                progress = int.tryParse(e.value ?? '') ?? progress;
              case OtaStatus.INSTALLING:
              case OtaStatus.INSTALLATION_DONE:
                status = UpdateStatus.installing;
              case OtaStatus.CHECKSUM_ERROR:
                status = UpdateStatus.error;
                message = 'La descarga no coincide con la publicada (posible archivo dañado). Se canceló por seguridad.';
              default:
                status = UpdateStatus.error;
                message = '${e.status.name}: ${e.value}';
            }
            notifyListeners();
          },
          onError: (Object e) {
            status = UpdateStatus.error;
            message = '$e';
            notifyListeners();
          },
        );
  }

  @override
  void dispose() {
    Scheduler.instance.remove('actualizaciones');
    super.dispose();
  }
}
