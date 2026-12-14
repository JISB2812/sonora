import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';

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
      if (install) _install(asset['browser_download_url'] as String);
    } catch (e) {
      status = UpdateStatus.error;
      message = '$e';
      notifyListeners();
    }
  }

  void _install(String url) {
    status = UpdateStatus.downloading;
    progress = 0;
    notifyListeners();
    OtaUpdate()
        .execute(url, destinationFilename: 'sonora-update.apk')
        .listen(
          (e) {
            switch (e.status) {
              case OtaStatus.DOWNLOADING:
                progress = int.tryParse(e.value ?? '') ?? progress;
              case OtaStatus.INSTALLING:
              case OtaStatus.INSTALLATION_DONE:
                status = UpdateStatus.installing;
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
