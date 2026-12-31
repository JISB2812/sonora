import 'dart:math';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';

import 'diag.dart';

/// Pide otra dirección para la misma canción (null si no se puede).
typedef RenewUrl = Future<(Uri, Map<String, String>)?> Function();

/// Proxy local de audio (127.0.0.1). mpv le pide el audio con GET + Range,
/// y el proxy lo pide a YouTube como lo hace la app NewPipe: POST con cuerpo
/// "x\0", rango como parámetro (&range=a-b), número de petición (&rn=) y el
/// User-Agent del cliente que generó la URL. Lo hace por bloques para evitar
/// la limitación de velocidad de googlevideo.
///
/// Cada bloque se valida antes de enviarlo a mpv: se siguen redirecciones a
/// mano, se rechazan respuestas que no son audio (HTML, JSON, vacías), se
/// decodifica el formato UMP de googlevideo y, si un modo no sirve, se prueba
/// el siguiente (POST → GET con &range → GET con cabecera Range).
class AudioProxy {
  AudioProxy._();
  static final AudioProxy instance = AudioProxy._();

  static const _chunk = 1024 * 1024; // 1 MB por petición
  HttpServer? _server;
  final Map<String, _Entry> _entries = {};
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..idleTimeout = const Duration(seconds: 15)
    ..autoUncompress = false;
  int _seq = 0;

  Future<HttpServer>? _opening;

  /// Abre el puerto una sola vez aunque lleguen varios pedidos juntos (antes
  /// cada uno abría el suyo y quedaban puertos sueltos sin cerrar).
  Future<HttpServer> _ensure() {
    final cur = _server;
    if (cur != null) return Future.value(cur);
    return _opening ??= () async {
      try {
        final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        _server = s..listen(_handle);
        return s;
      } finally {
        _opening = null;
      }
    }();
  }

  static final _rnd = Random.secure();
  static String _token() => List.generate(
    16,
    (_) => _rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  static bool shouldProxy(Uri u) =>
      u.host.endsWith('googlevideo.com') ||
      (testHost != null && u.authority == testHost);

  /// Servidor de audio simulado de las pruebas (máquina:puerto).
  @visibleForTesting
  static String? testHost;

  static bool isLocal(Uri u) =>
      u.host == '127.0.0.1' && u.pathSegments.firstOrNull == 'a';

  /// Registra una URL de googlevideo y devuelve la URL local equivalente.
  ///
  /// Con [background] (descargas) la pista no desaloja de memoria a las del
  /// reproductor; quien la pide la suelta con [release].
  ///
  /// [renew] consigue otra dirección cuando YouTube rechaza esta a mitad de
  /// canción: se cambia sin que el reproductor se entere.
  ///
  /// [tag] identifica a la canción en [onComplete].
  Future<Uri> wrap(
    Uri url,
    Map<String, String> headers, {
    bool background = false,
    RenewUrl? renew,
    String? tag,
  }) async {
    final server = await _ensure();
    // Misma URL que una pista reciente (p. ej. al retomar tras un corte):
    // se reutiliza, con el audio que ya está en memoria.
    final orig = url.toString();
    for (final en in _entries.entries) {
      if (en.value.origin == orig && !en.value.dropped) {
        // Pasa a ser la más nueva: si no, al precargar las siguientes se
        // borraba de memoria justo la que está sonando.
        _entries.remove(en.key);
        _entries[en.key] = en.value;
        if (!background) en.value.background = false;
        en.value
          ..renew = renew ?? en.value.renew
          ..rejected = false;
        return Uri.parse('http://127.0.0.1:${server.port}/a/${en.key}');
      }
    }
    // Clave aleatoria por pista: otra app del equipo no puede adivinarla.
    final key = '${++_seq}x${_token()}';
    _entries[key] = _Entry(url, headers['User-Agent'])
      ..background = background
      ..tag = tag
      ..renew = renew;
    if (_entries.length > 200) _entries.remove(_entries.keys.first);
    // Solo las 3 pistas más nuevas con audio lo conservan en memoria. Las
    // precargadas (solo la dirección) no cuentan ni desalojan a nadie.
    final old = [
      for (final o in _entries.values)
        if (!o.background && (o.blocks.isNotEmpty || o.prefetching)) o,
    ];
    for (final o in old.take(max(0, old.length - 3))) {
      o.dropped = true;
      o.blocks.clear();
    }
    return Uri.parse('http://127.0.0.1:${server.port}/a/$key');
  }

  /// Libera la memoria de una descarga terminada (salvo que la pista ya la
  /// esté usando el reproductor).
  void release(Uri local) {
    final e =
        _entries[local.pathSegments.length == 2 ? local.pathSegments[1] : ''];
    if (e == null || !e.background) return;
    e.dropped = true;
    e.blocks.clear();
  }

  /// Una canción que pidió el reproductor terminó de bajar entera.
  void Function(String tag, String mime, List<Uint8List> blocks)? onComplete;

  /// Parte de la canción ya cargada, de corrido desde [from] (0 a 1). Null si
  /// no se sabe.
  double? loadedTo(Uri? local, double from) {
    final e = _of(local);
    final clen = e?.clen;
    if (e == null || clen == null || clen == 0) return null;
    var i = (from.clamp(0.0, 1.0) * clen) ~/ _chunk;
    if (!e.blocks.containsKey(i)) return null;
    while (e.blocks.containsKey(i)) {
      i++;
    }
    return min(1, i * _chunk / clen);
  }

  /// Cierra el puerto y corta lo que estuviera bajando (al salir de la app).
  /// Si algo vuelve a pedir audio, se abre de nuevo solo.
  Future<void> close() async {
    for (final e in _entries.values) {
      e
        ..dropped = true
        ..blocks.clear();
    }
    _entries.clear();
    final s = _server;
    _server = null;
    await s?.close(force: true);
  }

  @visibleForTesting
  int? get port => _server?.port;

  /// La que suena ahora es [local]: se dejan de adelantar las canciones que
  /// se pasaron de largo (siguen si el reproductor las vuelve a pedir).
  void focus(Uri? local) {
    final now = _of(local);
    for (final e in _entries.values) {
      if (e != now && !e.background && e.prefetching) e.halted = true;
    }
  }

  /// Plan B: descarga el audio completo a un archivo temporal (mismos modos y
  /// validaciones) para que mpv lo abra como archivo local.
  Future<String> toFile(
    Uri local, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final e =
        _entries[local.pathSegments.length == 2 ? local.pathSegments[1] : ''];
    if (e == null) throw Exception('entrada del proxy vencida');
    final dir = await getTemporaryDirectory();
    // Conservar solo los últimos archivos temporales.
    try {
      final old =
          dir
              .listSync()
              .whereType<File>()
              .where(
                (f) => f.path.contains('sonora_') && f.path.endsWith('.m4a'),
              )
              .toList()
            ..sort(
              (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
            );
      for (final f in old.skip(8)) {
        f.deleteSync();
      }
    } catch (_) {}
    final f = File('${dir.path}/sonora_${local.pathSegments[1]}.m4a');
    final sw = Stopwatch()..start();
    final sink = f.openWrite();
    try {
      if (e.clen != null) {
        for (var i = 0; i < e.blockCount; i++) {
          if (sw.elapsed > timeout) throw TimeoutException('descarga lenta');
          sink.add(await _getBlock(e, i));
        }
        await sink.flush();
        Diag.log(
          'proxy: archivo listo ${(await f.length()) ~/ 1024} KB en ${sw.elapsedMilliseconds} ms',
        );
        return f.path;
      }
      var pos = 0;
      final clen = e.clen;
      var first = true;
      while (clen == null ? first : pos < clen) {
        if (sw.elapsed > timeout) throw TimeoutException('descarga lenta');
        final to = clen == null
            ? pos + _chunk - 1
            : (pos + _chunk - 1).clamp(0, clen - 1);
        final b = first
            ? await _firstBlock(e, pos, to)
            : await _block(e, pos, to);
        if (b.isEmpty) break;
        sink.add(b);
        pos += b.length;
        first = false;
        if (clen == null && b.length < _chunk) break;
      }
    } finally {
      await sink.close();
    }
    Diag.log(
      'proxy: archivo listo ${(await f.length()) ~/ 1024} KB en ${sw.elapsedMilliseconds} ms',
    );
    return f.path;
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    _Entry? e;
    try {
      final key = req.uri.pathSegments.length == 2
          ? req.uri.pathSegments[1]
          : '';
      e = _entries[key];
      if (e == null) {
        res.statusCode = 404;
        await res.close();
        return;
      }
      final clen = e.clen;
      final rangeHdr = req.headers.value(HttpHeaders.rangeHeader);
      final range = RegExp(r'bytes=(\d*)-(\d*)').firstMatch(rangeHdr ?? '');
      final start = int.tryParse(range?[1] ?? '') ?? 0;
      int? end = int.tryParse(range?[2] ?? '');
      if (e.requests++ < 3) {
        Diag.log(
          'proxy: mpv ${req.method} Range=${rangeHdr ?? '-'} clen=${clen ?? '?'}',
        );
      }
      if (clen != null) {
        end = (end == null || end >= clen) ? clen - 1 : end;
        if (start >= clen) {
          res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
          res.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$clen');
          await res.close();
          return;
        }
      }
      if (clen != null) {
        await _serveCached(req, res, e, start, end!, range != null);
        return;
      }
      final firstEnd = start + _chunk - 1;
      final first = await _firstBlock(e, start, firstEnd);

      res.headers.contentType = ContentType.parse(e.mime);
      res.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      if (clen != null) {
        res.statusCode = range != null
            ? HttpStatus.partialContent
            : HttpStatus.ok;
        res.contentLength = end! - start + 1;
        if (range != null) {
          res.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $start-$end/$clen',
          );
        }
      } else {
        res.statusCode = HttpStatus.ok;
      }
      if (req.method == 'HEAD') {
        await res.close();
        return;
      }
      if (e.requests <= 3) {
        Diag.log(
          'proxy: → mpv ${res.statusCode} ${res.contentLength} B (${e.mime}), primer bloque ${first.length} B',
        );
      }
      res.add(first);
      if (clen == null) {
        await res.close();
        return;
      }
      var pos = start + first.length;
      while (pos <= end!) {
        final to = pos + _chunk - 1 < end ? pos + _chunk - 1 : end;
        final b = await _block(e, pos, to);
        if (b.isEmpty) throw Exception('bloque vacío en $pos');
        res.add(b);
        await res.flush();
        pos += b.length;
      }
      await res.close();
    } on _ProxyFail catch (err) {
      Diag.log('proxy: $err');
      try {
        res.statusCode = HttpStatus.badGateway;
        await res.close();
      } catch (_) {}
    } catch (err) {
      // El reproductor cerró la conexión (salto, seek) o se cortó un bloque.
      if (e != null && e.requests <= 3) {
        Diag.log('proxy: conexión cerrada: $err');
      }
      // Si aún no se mandó nada, que el reproductor vea el error (antes
      // recibía un «200» vacío y lo tomaba por una canción terminada).
      try {
        res.statusCode = HttpStatus.badGateway;
        res.contentLength = 0;
      } catch (_) {}
      try {
        await res.close();
      } catch (_) {}
    }
  }

  /// Responde a mpv desde la caché de bloques. Al primer pedido arranca la
  /// descarga por adelantado de toda la canción: si la red se traba un rato,
  /// el audio ya está en memoria y no se corta.
  Future<void> _serveCached(
    HttpRequest req,
    HttpResponse res,
    _Entry e,
    int start,
    int end,
    bool partial,
  ) async {
    e.halted = false; // la están pidiendo
    final bi0 = start ~/ _chunk;
    final first = await _getBlock(e, bi0);
    _prefetch(e, bi0);
    res.headers.contentType = ContentType.parse(e.mime);
    res.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    res.statusCode = partial ? HttpStatus.partialContent : HttpStatus.ok;
    res.contentLength = end - start + 1;
    if (partial) {
      res.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-$end/${e.clen}',
      );
    }
    if (req.method == 'HEAD') {
      await res.close();
      return;
    }
    if (e.requests <= 3) {
      Diag.log(
        'proxy: → mpv ${res.statusCode} ${res.contentLength} B (${e.mime}), caché por bloques',
      );
    }
    var pos = start;
    var b = first;
    var bi = bi0;
    // Dart no avisa al escribir si el reproductor ya cerró (cambió de
    // canción): sin mirar esto se seguía bajando hasta el final.
    var gone = false;
    void left(_) => gone = true;
    res.done.then(left, onError: left);
    while (pos <= end) {
      if (gone || req.connectionInfo == null) return;
      if (pos ~/ _chunk != bi) {
        bi = pos ~/ _chunk;
        b = await _getBlock(e, bi);
        _prefetch(e, bi);
      }
      final off = pos - bi * _chunk;
      final take = min(b.length - off, end - pos + 1);
      if (take <= 0) throw Exception('bloque corto en $pos');
      res.add(Uint8List.sublistView(b, off, off + take));
      await res.flush();
      pos += take;
    }
    await res.close();
  }

  /// Baja en segundo plano los bloques que faltan (2 a la vez).
  void _prefetch(_Entry e, int from) {
    if (e.prefetching || e.halted || e.clen == null) return;
    if (e.blocks.length == e.blockCount) return;
    e.prefetching = true;
    final n = e.blockCount;
    var next = from;
    var fails = 0;
    final sw = Stopwatch()..start();
    Future<void> worker() async {
      while (!e.dropped && !e.halted) {
        // Primero lo que viene después de donde suena; luego lo de antes.
        int? i;
        for (var k = 0; k < n; k++) {
          final c = (next + k) % n;
          if (!e.blocks.containsKey(c) && !e.pending.containsKey(c)) {
            i = c;
            break;
          }
        }
        if (i == null) return;
        next = i + 1;
        try {
          await _getBlock(e, i);
          fails = 0;
        } catch (_) {
          // Adelantar es un extra: con la red caída repetía los mismos
          // bloques sin fin. Se deja, y vuelve a arrancar cuando el
          // reproductor consiga el próximo bloque.
          if (e.offline || e.rejected || ++fails >= 3) return;
          await Future.delayed(const Duration(seconds: 2));
        }
      }
    }

    Future.wait([worker(), worker()]).whenComplete(() {
      e.prefetching = false;
      if (!e.dropped && e.blocks.length == n) {
        Diag.log(
          'proxy: canción completa en memoria ($n MB aprox.) en ${sw.elapsedMilliseconds} ms',
        );
      }
    });
  }

  /// Un bloque alineado (de caché, en camino o pedido ahora con reintentos).
  Future<Uint8List> _getBlock(_Entry e, int i) {
    final hit = e.blocks[i];
    if (hit != null) return Future.value(hit);
    return e.pending[i] ??= _downloadBlock(e, i).then(
      (b) {
        e.pending.remove(i);
        if (!e.dropped) {
          e.blocks[i] = b;
          _checkComplete(e);
        }
        return b;
      },
      onError: (Object err) {
        e.pending.remove(i);
        throw err;
      },
    );
  }

  void _checkComplete(_Entry e) {
    final tag = e.tag, done = onComplete;
    if (tag == null || done == null || e.background || e.told) return;
    if (e.blocks.length < e.blockCount) return;
    e.told = true;
    done(tag, e.mime, [for (var i = 0; i < e.blockCount; i++) e.blocks[i]!]);
  }

  Future<Uint8List> _downloadBlock(_Entry e, int i) async {
    final from = i * _chunk;
    final to = min(from + _chunk - 1, e.clen! - 1);
    Object? last;
    // Rechazada hace un momento: el reproductor insiste cada pocos segundos y
    // volver a pedir lo mismo solo hace que YouTube frene más.
    if (e.rejected && !e.canRenew) {
      throw Exception('bloque $i: HTTP 403, a la espera de otra dirección');
    }
    var renewed = false;
    for (var attempt = 0; attempt < 5; attempt++) {
      final gen = e.gen;
      if (renewed) {
        renewed = false;
      } else if (attempt > 0) {
        await Future.delayed(Duration(milliseconds: 500 << (attempt - 1)));
        if (e.dropped) break;
      }
      try {
        final Uint8List b;
        if (e.modeOk) {
          b = await _block(e, from, to);
        } else {
          b = await _firstBlock(e, from, to);
          e.modeOk = true;
        }
        final full = await _complete(e, b, from, to);
        e.offline = false;
        return full;
      } catch (err) {
        last = err;
        // Otro bloque ya cambió la dirección: este se pide con la nueva.
        if (e.gen != gen) {
          renewed = true;
          continue;
        }
        if (attempt == 0) Diag.log('proxy: bloque $i falló: $err');
        if (isLookupError(err)) {
          if (!await _hasNetwork()) {
            if (!e.offline) Diag.log('proxy: sin internet (DNS), se espera');
            e.offline = true;
            break;
          }
          // Hay internet pero no se encuentra ESE servidor de YouTube:
          // se pide a otro que tiene la misma canción.
          final alt = _nextHost(e);
          if (alt == null) break;
          Diag.log('proxy: servidor no encontrado, pruebo con $alt');
          e.url = e.url.replace(host: alt);
          continue;
        }
        // Dirección vencida, de otra red (cambio de Wi-Fi a datos) o que
        // YouTube solo dejó empezar: insistir no sirve, hace falta otra. Se
        // cambia acá mismo y la canción sigue desde este bloque.
        if (RegExp(r'HTTP (403|410)\b').hasMatch('$err')) {
          if (await _renew(e)) {
            renewed = true;
            continue;
          }
          e.rejected = true;
          break;
        }
        // La primera vez ya se probaron todos los modos.
        if (!e.modeOk) break;
      }
    }
    if (last is _ProxyFail) throw last;
    throw Exception('bloque $i: $last');
  }

  /// Cambia la dirección de [e] por una nueva del mismo audio.
  Future<bool> _renew(_Entry e) =>
      e.renewing ??= _doRenew(e).whenComplete(() => e.renewing = null);

  Future<bool> _doRenew(_Entry e) async {
    if (!e.canRenew || e.dropped) return false;
    e.renewals.add(DateTime.now());
    try {
      final r = await e.renew!().timeout(const Duration(seconds: 25));
      if (r == null) return false;
      final (url, headers) = r;
      // Los bloques ya bajados solo sirven si es exactamente el mismo audio.
      final was = Uri.parse(e.origin).queryParameters;
      final now = url.queryParameters;
      for (final k in const ['clen', 'itag', 'lmt']) {
        if (was[k] != now[k]) {
          Diag.log('proxy: la dirección nueva es de otro audio ($k)');
          return false;
        }
      }
      // Del mismo cliente de YouTube: sirve el modo que ya funcionaba.
      if (was['c'] != now['c']) {
        e
          ..mode = _Mode.post
          ..modeOk = false
          ..ump = false;
      }
      e
        ..url = url
        ..origin = url.toString()
        ..ua = headers['User-Agent']
        ..rejected = false
        ..gen += 1;
      e.triedHosts.clear();
      Diag.log('proxy: dirección renovada, sigue sin cortarse');
      return true;
    } catch (err) {
      Diag.log('proxy: no se pudo renovar la dirección: $err');
      return false;
    }
  }

  static bool isLookupError(Object e) {
    final l = '$e'.toLowerCase();
    return l.contains('failed host lookup') ||
        l.contains('no address associated') ||
        l.contains('network is unreachable');
  }

  /// Consulta DNS (se reemplaza en las pruebas).
  static Future<List<InternetAddress>> Function(String host) lookup =
      InternetAddress.lookup;

  /// ¿Hay internet, más allá del servidor de audio que falló?
  static Future<bool> _hasNetwork() async {
    for (final h in const ['music.youtube.com', 'one.one.one.one']) {
      try {
        final r = await lookup(h).timeout(const Duration(seconds: 4));
        if (r.isNotEmpty) return true;
      } catch (_) {}
    }
    return false;
  }

  String? _nextHost(_Entry e) {
    e.triedHosts.add(e.url.host);
    for (final h in altHosts(e.url)) {
      if (e.triedHosts.add(h)) return h;
    }
    return null;
  }

  /// Otros servidores de googlevideo con el mismo audio: los que lista la
  /// propia dirección (`mn`, con número `fvip`) y el repartidor general.
  static List<String> altHosts(Uri u) {
    final m = RegExp(r'^(rr?\d+)---(sn-[\w-]+)\.googlevideo\.com$')
        .firstMatch(u.host);
    final fvip = u.queryParameters['fvip'];
    final prefix = fvip != null ? 'rr$fvip' : m?[1];
    return [
      if (m != null && prefix != null)
        for (final n in (u.queryParameters['mn'] ?? '').split(','))
          if (n.startsWith('sn-') && n != m[2]) '$prefix---$n.googlevideo.com',
      if (u.host.endsWith('.googlevideo.com') &&
          u.host != 'redirector.googlevideo.com')
        'redirector.googlevideo.com',
    ];
  }

  _Entry? _of(Uri? local) => local == null || local.pathSegments.length != 2
      ? null
      : _entries[local.pathSegments[1]];

  /// La canción se cortó porque este equipo no tiene internet.
  bool isOffline(Uri? local) => _of(local)?.offline ?? false;

  /// YouTube ya no acepta esta dirección: hay que pedir otra.
  bool isRejected(Uri? local) => _of(local)?.rejected ?? false;

  /// Si el servidor mandó menos de lo pedido, se pide el resto.
  Future<Uint8List> _complete(_Entry e, Uint8List b, int from, int to) async {
    final want = to - from + 1;
    if (b.length >= want) return b;
    final out = BytesBuilder(copy: false)..add(b);
    var got = b.length;
    for (var k = 0; k < 8 && got < want; k++) {
      final more = await _block(e, from + got, to);
      if (more.isEmpty) break;
      out.add(more);
      got += more.length;
    }
    if (got < want) throw Exception('bloque incompleto $got/$want');
    return out.takeBytes();
  }

  /// Primer bloque de una petición: elige el modo que funcione.
  Future<Uint8List> _firstBlock(_Entry e, int from, int to) async {
    final errors = <String>[];
    final gen = e.gen;
    for (final mode in _Mode.values.skip(e.mode.index)) {
      try {
        final b = await _block(e, from, to, check: from == 0, mode: mode);
        if (e.gen == gen) e.mode = mode;
        if (!e.logged) {
          e.logged = true;
          Diag.log(
            'proxy: OK modo ${e.mode.name}${e.ump ? ' (UMP)' : ''} ${e.url}',
          );
        }
        return b;
      } catch (err) {
        // Sin red no hay modo que sirva: no gastar los que quedan.
        if (isLookupError(err)) rethrow;
        errors.add('${mode.name}: $err');
      }
    }
    throw _ProxyFail('falló con todos los modos → ${errors.join(' | ')}');
  }

  /// Pide un bloque [from, to] y devuelve sus bytes de audio ya validados.
  Future<Uint8List> _block(
    _Entry e,
    int from,
    int to, {
    bool check = false,
    _Mode? mode,
  }) async {
    var url = e.url;
    final gen = e.gen;
    for (var hop = 0; hop < 5; hop++) {
      final r = await _fetch(e, url, from, to, mode ?? e.mode);
      final status = r.statusCode;
      final ctype = r.headers.contentType?.mimeType ?? '';
      if (status >= 300 && status < 400) {
        final loc = r.headers.value(HttpHeaders.locationHeader);
        await r.drain<void>();
        if (loc == null) throw Exception('HTTP $status sin Location');
        final to = url.resolve(loc);
        // Quitar range/rn que añadimos nosotros; se vuelven a poner por bloque.
        url = to.replace(
          queryParameters: Map.of(to.queryParameters)
            ..remove('range')
            ..remove('rn'),
        );
        // Las siguientes peticiones van directo al destino (salvo que
        // mientras tanto se haya cambiado la dirección).
        if (e.gen == gen) e.url = url;
        Diag.log('proxy: redirección $status → ${url.host}');
        continue;
      }
      final body = await r
          .fold<BytesBuilder>(BytesBuilder(copy: false), (b, d) => b..add(d))
          .timeout(const Duration(seconds: 30));
      var bytes = body.takeBytes();
      if (status < 200 || status >= 300) {
        throw Exception('HTTP $status $ctype ${bytes.length} B');
      }
      if (ctype.contains('vnd.yt-ump')) {
        e.ump = true;
        bytes = decodeUmp(bytes);
      }
      if (bytes.isEmpty) throw Exception('HTTP $status vacío ($ctype)');
      if (ctype == 'text/html' ||
          ctype.contains('json') ||
          ctype.contains('xml')) {
        throw Exception('HTTP $status devolvió $ctype, no audio');
      }
      if (check && !looksLikeMedia(bytes)) {
        throw Exception(
          'HTTP $status no parece audio ($ctype): ${_hex(bytes)}',
        );
      }
      // Si el servidor ignoró el rango y mandó más, recortar a lo pedido.
      final want = to - from + 1;
      if (bytes.length > want) bytes = Uint8List.sublistView(bytes, 0, want);
      return bytes;
    }
    throw Exception('demasiadas redirecciones');
  }

  Future<HttpClientResponse> _fetch(
    _Entry e,
    Uri url,
    int from,
    int to,
    _Mode mode,
  ) async {
    final rn = ++e.rn;
    final base = url.toString();
    final HttpClientRequest req;
    switch (mode) {
      case _Mode.post:
        req = await _client.postUrl(Uri.parse('$base&range=$from-$to&rn=$rn'));
      case _Mode.getParam:
        req = await _client.getUrl(Uri.parse('$base&range=$from-$to&rn=$rn'));
      case _Mode.getHeader:
        req = await _client.getUrl(url);
        req.headers.set(HttpHeaders.rangeHeader, 'bytes=$from-$to');
    }
    req.followRedirects = false;
    req.headers.set(HttpHeaders.userAgentHeader, e.ua ?? _defaultUa);
    req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    if (url.queryParameters['c']?.startsWith('WEB') ?? false) {
      req.headers.set('Origin', 'https://www.youtube.com');
      req.headers.set('Referer', 'https://www.youtube.com/');
    }
    if (mode == _Mode.post) {
      req.headers.contentLength = 2;
      req.add(const [0x78, 0]);
    }
    return req.close().timeout(const Duration(seconds: 15));
  }

  static const _defaultUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0';

  static String _hex(List<int> b) =>
      b.take(12).map((x) => x.toRadixString(16).padLeft(2, '0')).join(' ');

  /// ¿Empieza como un archivo de audio (MP4/M4A o WebM)?
  static bool looksLikeMedia(List<int> b) {
    if (b.length >= 4 &&
        b[0] == 0x1A &&
        b[1] == 0x45 &&
        b[2] == 0xDF &&
        b[3] == 0xA3) {
      return true; // WebM/Matroska
    }
    if (b.length >= 8) {
      final box = String.fromCharCodes(b.sublist(4, 8));
      return const {
        'ftyp',
        'styp',
        'sidx',
        'moov',
        'moof',
        'free',
        'mdat',
      }.contains(box);
    }
    return false;
  }

  /// Formato UMP de googlevideo: secuencia de partes [tipo][tamaño][datos]
  /// con enteros de longitud variable. Las partes MEDIA (21) llevan un byte
  /// de cabecera y luego el audio.
  static Uint8List decodeUmp(Uint8List data) {
    final out = BytesBuilder(copy: false);
    var i = 0;
    (int, int)? varint() {
      if (i >= data.length) return null;
      final b0 = data[i];
      final size = b0 < 0x80
          ? 1
          : b0 < 0xC0
          ? 2
          : b0 < 0xE0
          ? 3
          : b0 < 0xF0
          ? 4
          : 5;
      if (i + size > data.length) return null;
      int v;
      switch (size) {
        case 1:
          v = b0;
        case 2:
          v = (b0 & 0x3F) + 64 * data[i + 1];
        case 3:
          v = (b0 & 0x1F) + 32 * (data[i + 1] + 256 * data[i + 2]);
        case 4:
          v =
              (b0 & 0x0F) +
              16 * (data[i + 1] + 256 * (data[i + 2] + 256 * data[i + 3]));
        default:
          v =
              data[i + 1] +
              256 * (data[i + 2] + 256 * (data[i + 3] + 256 * data[i + 4]));
      }
      i += size;
      return (v, size);
    }

    while (i < data.length) {
      final type = varint();
      final len = varint();
      if (type == null || len == null || i + len.$1 > data.length) break;
      if (type.$1 == 21 && len.$1 > 1) {
        out.add(Uint8List.sublistView(data, i + 1, i + len.$1));
      }
      i += len.$1;
    }
    return out.takeBytes();
  }
}

class _ProxyFail implements Exception {
  _ProxyFail(this.message);
  final String message;
  @override
  String toString() => message;
}

enum _Mode { post, getParam, getHeader }

class _Entry {
  _Entry(this.url, this.ua)
    : clen = int.tryParse(url.queryParameters['clen'] ?? ''),
      mime = (url.queryParameters['mime'] ?? 'audio/mp4').split(';').first,
      origin = url.toString();
  Uri url;
  String origin;
  String? ua;
  final int? clen;
  final String mime;
  _Mode mode = _Mode.post;
  int rn = 0;
  int requests = 0;
  bool logged = false;
  bool ump = false;

  /// Bloques ya bajados (índice = posición / 1 MB) y los que están en camino.
  final Map<int, Uint8List> blocks = {};
  final Map<int, Future<Uint8List>> pending = {};
  bool modeOk = false, prefetching = false, dropped = false;

  /// Canción a la que pertenece, y si ya se avisó que está completa.
  String? tag;
  bool told = false;

  /// La pidió una descarga, no el reproductor.
  bool background = false;

  /// Sin internet en el último intento / dirección rechazada por YouTube.
  bool offline = false, rejected = false;
  final Set<String> triedHosts = {};

  /// Cómo conseguir otra dirección, y cuántas veces cambió ([gen]).
  RenewUrl? renew;
  Future<bool>? renewing;
  int gen = 0;
  final List<DateTime> renewals = [];

  /// Hasta 4 veces por canción cada 10 minutos; si una falla, se espera antes
  /// de probar de nuevo.
  bool get canRenew {
    if (renew == null) return false;
    final now = DateTime.now();
    renewals.removeWhere((t) => now.difference(t).inMinutes >= 10);
    if (renewals.isEmpty) return true;
    if (renewals.length >= 4) return false;
    return !rejected || now.difference(renewals.last).inSeconds >= 15;
  }

  /// Se pasó de largo: no seguir adelantándola.
  bool halted = false;

  int get blockCount =>
      clen == null ? 0 : (clen! + AudioProxy._chunk - 1) ~/ AudioProxy._chunk;
}
