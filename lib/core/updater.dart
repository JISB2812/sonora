import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';

import 'diag.dart';
import 'platform.dart';

/// Número de compilación inyectado por CI con --dart-define=BUILD=N.
const int kBuild = int.fromEnvironment('BUILD', defaultValue: 0);
const String kRepo = 'JISB2812/sonora';

enum UpdateStatus { idle, checking, upToDate, downloading, installing, error }

/// Busca la última Release en GitHub y, en Android/Android TV,
/// descarga el APK de la arquitectura del equipo y lanza el instalador.
class Updater extends ChangeNotifier {
  UpdateStatus status = UpdateStatus.idle;
  int? latestBuild;
  int progress = 0;
  String? message;
  Timer? _timer;

  bool get supported => isAndroid && kBuild > 0;

  void start() {
    if (!supported) return;
    Future.delayed(const Duration(seconds: 8), check);
    _timer = Timer.periodic(const Duration(hours: 6), (_) => check());
  }

  Future<void> check({bool install = true}) async {
    if (!supported || status == UpdateStatus.downloading) return;
    status = UpdateStatus.checking;
    notifyListeners();
    try {
      final res = await http.get(
        Uri.parse('https://api.github.com/repos/$kRepo/releases/latest'),
        headers: {'Accept': 'application/vnd.github+json'},
      );
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final rel = jsonDecode(res.body) as Map<String, dynamic>;
      final tag = rel['tag_name'] as String; // formato: b123
      latestBuild = int.tryParse(tag.replaceAll(RegExp(r'[^0-9]'), ''));
      if (latestBuild == null || latestBuild! <= kBuild) {
        status = UpdateStatus.upToDate;
        notifyListeners();
        return;
      }
      final abi = await androidAbi();
      final assets = (rel['assets'] as List).cast<Map<String, dynamic>>();
      final asset = assets.firstWhere(
        (a) => (a['name'] as String).contains(abi),
        orElse: () => assets.firstWhere(
          (a) => (a['name'] as String).contains('armeabi-v7a'),
        ),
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
    _timer?.cancel();
    super.dispose();
  }
}
