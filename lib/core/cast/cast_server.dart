import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../connect_service.dart' show ConnectService;
import '../downloads.dart';

/// Sirve al Chromecast la canción que tiene que sonar. Existe solo mientras
/// hay una conexión, atiende solo a la red local y cada canción tiene una
/// dirección al azar que nadie más conoce.
class CastServer {
  CastServer._(this._server) {
    _server.listen(_handle, onError: (Object _) {});
  }

  static Future<CastServer> start() async =>
      CastServer._(await HttpServer.bind(InternetAddress.anyIPv4, 0));

  final HttpServer _server;
  final _items = <String, _Item>{};
  final _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..autoUncompress = false;
  static final _rnd = Random.secure();

  /// Pedidos que llegaron: en cero, el Chromecast no alcanza a este equipo.
  int hits = 0;

  /// Publica un archivo descargado y devuelve su dirección y tipo.
  Future<(String, String)> file(String host, String path) async {
    final f = File(path);
    final head = await f
        .openRead(0, 12)
        .fold<List<int>>([], (a, b) => a..addAll(b));
    final mime = Downloads.audioExtension(head) == 'webm'
        ? 'audio/webm'
        : 'audio/mp4';
    return (_add(host, _Item(mime, file: f)), mime);
  }

  /// Publica una dirección de internet (o del proxy de audio de Sonora). Se
  /// piden los primeros bytes para saber el formato y si de verdad suena.
  Future<(String, String)> remote(
    String host,
    Uri url,
    Map<String, String> headers,
  ) async {
    final req = await _client.getUrl(url);
    headers.forEach(req.headers.set);
    req.headers.set(HttpHeaders.rangeHeader, 'bytes=0-1');
    final res = await req.close().timeout(const Duration(seconds: 25));
    final type = res.headers.contentType?.mimeType ?? 'audio/mp4';
    // Quien ignora el rango mandaría la canción entera: se corta ahí.
    unawaited(res.listen((_) {}).cancel());
    if (res.statusCode >= 400) {
      throw HttpException('el audio respondió ${res.statusCode}');
    }
    return (_add(host, _Item(type, url: url, headers: headers)), type);
  }

  String _add(String host, _Item it) {
    final key = List.generate(
      16,
      (_) => _rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    _items[key] = it;
    if (_items.length > 6) _items.remove(_items.keys.first);
    return 'http://$host:${_server.port}/cast/$key';
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      final ip = req.connectionInfo?.remoteAddress;
      final seg = req.uri.pathSegments;
      final it = seg.length == 2 && seg[0] == 'cast' ? _items[seg[1]] : null;
      if (ip == null || !ConnectService.isLocalAddress(ip) || it == null) {
        res.statusCode = HttpStatus.notFound;
        return await res.close();
      }
      hits++;
      // El receptor de Google es una página web: sin esto no lee el audio.
      res.headers
        ..set('Access-Control-Allow-Origin', '*')
        ..set('Access-Control-Allow-Headers', 'Range, Content-Type')
        ..set('Access-Control-Expose-Headers', 'Content-Length, Content-Range');
      if (req.method == 'OPTIONS') {
        res.statusCode = HttpStatus.noContent;
        return await res.close();
      }
      if (req.method != 'GET' && req.method != 'HEAD') {
        res.statusCode = HttpStatus.methodNotAllowed;
        return await res.close();
      }
      res.headers
        ..set(HttpHeaders.contentTypeHeader, it.mime)
        ..set(HttpHeaders.acceptRangesHeader, 'bytes');
      await (it.file != null ? _sendFile(req, it) : _pipe(req, it));
    } catch (_) {
      // El Chromecast cortó (salto o canción nueva) o falló la fuente.
      try {
        res.statusCode = HttpStatus.badGateway;
      } catch (_) {}
      try {
        await res.close();
      } catch (_) {}
    }
  }

  Future<void> _sendFile(HttpRequest req, _Item it) async {
    final res = req.response;
    final size = await it.file!.length();
    final r = parseRange(req.headers.value(HttpHeaders.rangeHeader), size);
    if (r == null) {
      res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      res.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$size');
      await res.close();
      return;
    }
    final (from, to, partial) = r;
    res.contentLength = to - from + 1;
    if (partial) {
      res.statusCode = HttpStatus.partialContent;
      res.headers.set(HttpHeaders.contentRangeHeader, 'bytes $from-$to/$size');
    }
    if (req.method == 'GET') {
      await res.addStream(it.file!.openRead(from, to + 1));
    }
    await res.close();
  }

  Future<void> _pipe(HttpRequest req, _Item it) async {
    final res = req.response;
    final up = await _client.openUrl(req.method, it.url!);
    it.headers.forEach(up.headers.set);
    final range = req.headers.value(HttpHeaders.rangeHeader);
    if (range != null) up.headers.set(HttpHeaders.rangeHeader, range);
    final r = await up.close();
    res.statusCode = r.statusCode;
    res.contentLength = r.contentLength;
    final cr = r.headers.value(HttpHeaders.contentRangeHeader);
    if (cr != null) res.headers.set(HttpHeaders.contentRangeHeader, cr);
    await res.addStream(r);
    await res.close();
  }

  /// (desde, hasta, parcial) de una cabecera Range, o null si se pasa.
  static (int, int, bool)? parseRange(String? h, int size) {
    final m = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(h ?? '');
    final a = int.tryParse(m?[1] ?? ''), b = int.tryParse(m?[2] ?? '');
    if (a == null && b == null) return (0, size - 1, false);
    // «-500»: los últimos 500 bytes.
    if (a == null) return (max(0, size - b!), size - 1, true);
    if (a >= size || (b != null && b < a)) return null;
    return (a, b == null ? size - 1 : min(b, size - 1), true);
  }

  Future<void> close() async {
    _items.clear();
    _client.close(force: true);
    await _server.close(force: true);
  }
}

class _Item {
  const _Item(this.mime, {this.file, this.url, this.headers = const {}});
  final String mime;
  final File? file;
  final Uri? url;
  final Map<String, String> headers;
}
