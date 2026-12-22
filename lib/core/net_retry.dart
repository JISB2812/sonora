import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;

/// Límites de tiempo comunes de la app (un solo lugar para ajustarlos).
class Timeouts {
  /// Búsquedas y listas (YouTube Music, NewPipe, Radio Browser, iTunes).
  static const search = Duration(seconds: 10);

  /// Resolver la URL de audio de una canción.
  static const resolve = Duration(seconds: 15);

  /// Lo que la TV espera al celular antes de probar por su cuenta.
  static const helper = Duration(seconds: 8);

  /// Peticiones cortas (letras, metadatos, ListenBrainz).
  static const short = Duration(seconds: 8);

  /// Si en este tiempo no empezó a sonar, se pasa a la siguiente fuente.
  static const startPlayback = Duration(seconds: 15);
}

/// Reintentos con espera exponencial y aleatoria ("jitter"): 0,4 s, 0,8 s,
/// 1,6 s… ± 30 %. Solo reintenta fallos de red o del servidor (5xx, 429),
/// nunca respuestas definitivas como 404.
class NetRetry {
  static final _rnd = Random();

  static Duration delayFor(
    int attempt, {
    Duration base = const Duration(milliseconds: 400),
  }) {
    final ms = base.inMilliseconds * pow(2, attempt);
    final jitter = 0.7 + _rnd.nextDouble() * 0.6;
    return Duration(milliseconds: (ms * jitter).round());
  }

  static bool isTransient(Object e) =>
      e is SocketException ||
      e is TimeoutException ||
      e is HttpException ||
      e is http.ClientException ||
      (e is RetryableStatus);

  static Future<T> run<T>(
    Future<T> Function() f, {
    int attempts = 3,
    bool Function(Object e)? retryIf,
  }) async {
    for (var i = 0; ; i++) {
      try {
        return await f();
      } catch (e) {
        final retry = (retryIf ?? isTransient)(e);
        if (!retry || i >= attempts - 1) rethrow;
        await Future<void>.delayed(delayFor(i));
      }
    }
  }

  /// GET con reintentos; lanza [RetryableStatus] para 429/5xx.
  static Future<http.Response> get(
    Uri url, {
    Map<String, String>? headers,
    Duration timeout = Timeouts.short,
    int attempts = 3,
  }) => run(() async {
    final r = await http.get(url, headers: headers).timeout(timeout);
    if (r.statusCode == 429 || r.statusCode >= 500) {
      throw RetryableStatus(r.statusCode);
    }
    return r;
  }, attempts: attempts);
}

class RetryableStatus implements Exception {
  RetryableStatus(this.code);
  final int code;
  @override
  String toString() => 'HTTP $code';
}
