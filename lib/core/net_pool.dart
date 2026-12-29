import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Tope de pedidos simultáneos (plan 2 · 05.54). Una TV con poca memoria y
/// Wi-Fi flojo se ahoga con 20 portadas a la vez y el audio lo paga. El audio
/// no pasa por acá (tiene su propio camino, sin espera).
class NetPool {
  NetPool({this.limit = 0});
  static final NetPool instance = NetPool();

  /// Pedidos a la vez; 0 = sin tope.
  int limit;

  /// Lugares que las portadas no pueden ocupar: quedan para buscar y resolver.
  static const reserved = 2;

  int _active = 0;
  int get active => _active;
  int peak = 0;
  final _first = Queue<Completer<void>>();
  final _later = Queue<Completer<void>>();

  static bool isImage(Uri u) =>
      u.host.endsWith('ytimg.com') ||
      u.host.endsWith('ggpht.com') ||
      u.host.endsWith('googleusercontent.com');

  Future<void Function()> take({bool image = false}) async {
    if (limit <= 0) return () {};
    if (!_room(image)) {
      final c = Completer<void>();
      (image ? _later : _first).add(c);
      await c.future; // _next ya contó el lugar
    } else {
      _enter();
    }
    var done = false;
    late final Timer guard;
    void release() {
      if (done) return;
      done = true;
      guard.cancel();
      _active--;
      _next();
    }

    // Una respuesta que nadie termina de leer no puede ocupar el lugar.
    guard = Timer(const Duration(seconds: 45), release);
    return release;
  }

  bool _room(bool image) => _active < limit - (image ? reserved : 0);

  void _enter() {
    _active++;
    if (_active > peak) peak = _active;
  }

  void _next() {
    while (_first.isNotEmpty && _room(false)) {
      _enter();
      _first.removeFirst().complete();
    }
    while (_later.isNotEmpty && _room(true)) {
      _enter();
      _later.removeFirst().complete();
    }
  }
}

/// Cliente http que respeta el tope. Con `http.runWithClient` todos los
/// `http.get` y `http.Client()` de la app pasan por acá.
class PooledClient extends http.BaseClient {
  PooledClient(this._inner, [NetPool? pool]) : _pool = pool ?? NetPool.instance;

  /// Para `runWithClient`: el cliente de verdad se crea fuera de la zona.
  static http.Client create() => PooledClient(Zone.root.run(() => base()));

  /// Las pruebas ponen acá un cliente que habla con un YouTube simulado.
  @visibleForTesting
  static http.Client Function() base = http.Client.new;

  final http.Client _inner;
  final NetPool _pool;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    // Lo local (el audio, otro equipo de la casa) no compite por internet.
    if (request.url.host == '127.0.0.1') return _inner.send(request);
    final release = await _pool.take(image: NetPool.isImage(request.url));
    try {
      final r = await _inner.send(request);
      return http.StreamedResponse(
        r.stream.transform(
          StreamTransformer.fromHandlers(
            handleDone: (sink) {
              release();
              sink.close();
            },
            handleError: (e, st, sink) {
              release();
              sink.addError(e, st);
            },
          ),
        ),
        r.statusCode,
        contentLength: r.contentLength,
        request: r.request,
        headers: r.headers,
        isRedirect: r.isRedirect,
        persistentConnection: r.persistentConnection,
        reasonPhrase: r.reasonPhrase,
      );
    } catch (_) {
      release();
      rethrow;
    }
  }

  @override
  void close() => _inner.close();
}
