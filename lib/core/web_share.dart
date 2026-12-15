import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart' as io;
import 'package:sonora_server/sonora_server.dart';

/// "Compartir por link" (Windows): sirve la versión web desde este PC,
/// usando su IP de casa (YouTube no la bloquea), y la publica con un
/// túnel gratuito de Cloudflare (https://xxxx.trycloudflare.com).
class WebShare extends ChangeNotifier {
  static const port = 8787;
  static const _cloudflaredUrl =
      'https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe';

  HttpServer? _server;
  Process? _tunnel;
  String? publicUrl;
  String? lanUrl;
  String? status;
  bool busy = false;

  bool get running => _server != null;

  String get _webDir =>
      '${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}web';

  Future<void> start() async {
    if (running || busy) return;
    busy = true;
    status = 'Iniciando servidor…';
    notifyListeners();
    try {
      if (!Directory(_webDir).existsSync()) {
        throw Exception('Falta la carpeta web junto a la app');
      }
      _server = await io.serve(
        createSonoraHandler(webDir: _webDir, log: false),
        InternetAddress.anyIPv4,
        port,
      );
      lanUrl = await _lanAddress().then(
        (ip) => ip == null ? null : 'http://$ip:$port',
      );

      status = 'Preparando túnel…';
      notifyListeners();
      final exe = await _ensureCloudflared();
      _tunnel = await Process.start(exe, [
        'tunnel',
        '--no-autoupdate',
        '--url',
        'http://localhost:$port',
      ]);
      final urlRe = RegExp(r'https://[a-z0-9-]+\.trycloudflare\.com');
      final found = Completer<String>();
      void scan(String line) {
        final m = urlRe.firstMatch(line);
        if (m != null && !found.isCompleted) found.complete(m.group(0));
      }

      _tunnel!.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(scan);
      _tunnel!.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(scan);
      publicUrl = await found.future.timeout(const Duration(seconds: 40));
      status = null;
    } catch (e) {
      status = 'Error: $e';
      if (_server != null && publicUrl == null) {
        status = '$status (solo disponible en tu red local)';
      }
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> stop() async {
    _tunnel?.kill();
    _tunnel = null;
    await _server?.close(force: true);
    _server = null;
    publicUrl = null;
    lanUrl = null;
    status = null;
    notifyListeners();
  }

  Future<String> _ensureCloudflared() async {
    final dir = Directory(
      '${Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path}\\Sonora',
    );
    await dir.create(recursive: true);
    final file = File('${dir.path}\\cloudflared.exe');
    if (!file.existsSync()) {
      status = 'Descargando cloudflared (una sola vez)…';
      notifyListeners();
      final res = await http.get(Uri.parse(_cloudflaredUrl));
      if (res.statusCode != 200) {
        throw Exception('descarga cloudflared: HTTP ${res.statusCode}');
      }
      await file.writeAsBytes(res.bodyBytes);
    }
    return file.path;
  }

  Future<String?> _lanAddress() async {
    final ifaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    for (final i in ifaces) {
      for (final a in i.addresses) {
        if (!a.isLoopback &&
            (a.address.startsWith('192.168.') ||
                a.address.startsWith('10.') ||
                a.address.startsWith('172.'))) {
          return a.address;
        }
      }
    }
    return null;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
