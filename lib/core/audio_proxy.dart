import 'dart:async';
import 'dart:io';

import 'diag.dart';

/// Proxy local de audio (127.0.0.1). mpv le pide el audio con GET + Range,
/// y el proxy lo pide a YouTube como lo hace la app NewPipe: POST con cuerpo
/// "x\0", rango como parámetro (&range=a-b), número de petición (&rn=) y el
/// User-Agent del cliente que generó la URL. Lo hace por bloques para evitar
/// la limitación de velocidad de googlevideo.
class AudioProxy {
  AudioProxy._();
  static final AudioProxy instance = AudioProxy._();

  static const _chunk = 1024 * 1024; // 1 MB por petición
  HttpServer? _server;
  final Map<String, _Entry> _entries = {};
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..idleTimeout = const Duration(seconds: 15);
  int _seq = 0;

  Future<void> _ensure() async {
    _server ??= await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..listen(_handle);
  }

  static bool shouldProxy(Uri u) => u.host.endsWith('googlevideo.com');

  /// Registra una URL de googlevideo y devuelve la URL local equivalente.
  Future<Uri> wrap(Uri url, Map<String, String> headers) async {
    await _ensure();
    final key = '${++_seq}';
    _entries[key] = _Entry(url, headers['User-Agent']);
    if (_entries.length > 200) _entries.remove(_entries.keys.first);
    return Uri.parse('http://127.0.0.1:${_server!.port}/a/$key');
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      final key = req.uri.pathSegments.length == 2 ? req.uri.pathSegments[1] : '';
      final e = _entries[key];
      if (e == null) {
        res.statusCode = 404;
        await res.close();
        return;
      }
      final clen = int.tryParse(e.url.queryParameters['clen'] ?? '');
      final mime = e.url.queryParameters['mime'] ?? 'audio/mp4';
      final range = RegExp(r'bytes=(\d*)-(\d*)').firstMatch(
        req.headers.value(HttpHeaders.rangeHeader) ?? '',
      );
      var start = int.tryParse(range?[1] ?? '') ?? 0;
      int? end = int.tryParse(range?[2] ?? '');
      if (clen != null) {
        end = (end == null || end >= clen) ? clen - 1 : end;
        if (start >= clen) {
          res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
          res.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$clen');
          await res.close();
          return;
        }
      }

      // Primer bloque: decide el modo que acepta el servidor.
      final firstEnd = clen == null
          ? start + _chunk - 1
          : (start + _chunk - 1 < end! ? start + _chunk - 1 : end);
      var first = await _fetch(e, start, firstEnd);
      if (first.statusCode >= 400) {
        Diag.log('proxy: ${e.mode} → HTTP ${first.statusCode}; pruebo otro modo');
        await first.drain<void>();
        e.mode = e.mode == _Mode.post ? _Mode.getParam : _Mode.getHeader;
        first = await _fetch(e, start, firstEnd);
        if (first.statusCode >= 400 && e.mode != _Mode.getHeader) {
          await first.drain<void>();
          e.mode = _Mode.getHeader;
          first = await _fetch(e, start, firstEnd);
        }
      }
      if (first.statusCode >= 400) {
        Diag.log('proxy: falló con todos los modos (HTTP ${first.statusCode}) ${e.url}');
        await first.drain<void>();
        res.statusCode = first.statusCode;
        await res.close();
        return;
      }
      if (!e.logged) {
        e.logged = true;
        Diag.log('proxy: OK modo ${e.mode.name} ${e.url}');
      }

      res.headers.contentType = ContentType.parse(mime);
      res.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      if (clen != null) {
        res.statusCode = range != null ? HttpStatus.partialContent : HttpStatus.ok;
        res.contentLength = end! - start + 1;
        if (range != null) {
          res.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-$end/$clen');
        }
      }
      if (req.method == 'HEAD') {
        await first.drain<void>();
        await res.close();
        return;
      }
      await res.addStream(first);
      if (clen == null) {
        await res.close();
        return;
      }
      var pos = firstEnd + 1;
      while (pos <= end!) {
        final to = pos + _chunk - 1 < end ? pos + _chunk - 1 : end;
        final r = await _fetch(e, pos, to);
        if (r.statusCode >= 400) {
          Diag.log('proxy: bloque $pos falló HTTP ${r.statusCode}');
          await r.drain<void>();
          break;
        }
        await res.addStream(r);
        pos = to + 1;
      }
      await res.close();
    } catch (err) {
      // El reproductor cerró la conexión (salto, seek): es normal.
      try {
        await res.close();
      } catch (_) {}
    }
  }

  Future<HttpClientResponse> _fetch(_Entry e, int from, int to) async {
    final rn = ++e.rn;
    final base = e.url.toString();
    final HttpClientRequest req;
    switch (e.mode) {
      case _Mode.post:
        req = await _client.postUrl(Uri.parse('$base&range=$from-$to&rn=$rn'));
      case _Mode.getParam:
        req = await _client.getUrl(Uri.parse('$base&range=$from-$to&rn=$rn'));
      case _Mode.getHeader:
        req = await _client.getUrl(e.url);
        req.headers.set(HttpHeaders.rangeHeader, 'bytes=$from-$to');
    }
    req.headers.set(HttpHeaders.userAgentHeader, e.ua ?? _defaultUa);
    req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    if (e.url.queryParameters['c']?.startsWith('WEB') ?? false) {
      req.headers.set('Origin', 'https://www.youtube.com');
      req.headers.set('Referer', 'https://www.youtube.com/');
    }
    if (e.mode == _Mode.post) {
      req.headers.contentLength = 2;
      req.add(const [0x78, 0]);
    }
    return req.close().timeout(const Duration(seconds: 15));
  }

  static const _defaultUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0';
}

enum _Mode { post, getParam, getHeader }

class _Entry {
  _Entry(this.url, this.ua);
  final Uri url;
  final String? ua;
  _Mode mode = _Mode.post;
  int rn = 0;
  bool logged = false;
}
