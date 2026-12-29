import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Detecta si hay internet. En web siempre "en línea".
///
/// Un DNS lento o una consulta perdida no alcanzan para avisar «Sin
/// conexión»: hace falta fallar dos veces seguidas, y cada intento prueba
/// también una conexión directa (sin DNS).
class NetStatus extends ChangeNotifier with WidgetsBindingObserver {
  NetStatus({Future<bool> Function()? probe}) : _probe = probe ?? probeInternet;

  final Future<bool> Function() _probe;
  bool online = true;

  /// Último resultado, para quien no tiene la instancia (el planificador).
  static bool last = true;

  /// La red de ahora cobra por uso (datos móviles o Wi-Fi compartido).
  static bool metered = false;
  static DateTime? _meteredAt;

  /// Actualiza [metered] si el dato tiene más de [maxAge]. Con la app cerrada
  /// Android no contesta: vale lo último que se supo.
  static Future<void> checkMetered({
    Duration maxAge = const Duration(seconds: 15),
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final at = _meteredAt, now = DateTime.now();
    if (at != null && now.difference(at) < maxAge) return;
    _meteredAt = now;
    try {
      final m = await const MethodChannel('sonora/platform')
          .invokeMapMethod<String, dynamic>('netInfo')
          .timeout(const Duration(milliseconds: 400));
      if (m?['metered'] case final bool v) metered = v;
    } catch (_) {}
  }

  bool checking = false;
  Timer? _t;

  /// Pausa antes de confirmar una falla y mientras se espera la vuelta.
  static const confirmDelay = Duration(seconds: 3);
  static const offlineEvery = Duration(seconds: 8);
  static const onlineEvery = Duration(seconds: 45);

  void start() {
    if (kIsWeb) return;
    WidgetsBinding.instance.addObserver(this);
    check();
  }

  /// Al volver a la app el estado puede ser viejo: con la pantalla apagada
  /// Android corta la red de las apps.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  Future<bool> check() async {
    if (kIsWeb || checking) return online;
    checking = true;
    unawaited(checkMetered());
    try {
      var ok = await _probe();
      if (!ok && online) {
        await Future<void>.delayed(confirmDelay);
        ok = await _probe();
      }
      last = online = ok;
    } finally {
      checking = false;
    }
    _t?.cancel();
    if (!_disposed) {
      _t = Timer(online ? onlineEvery : offlineEvery, check);
      notifyListeners();
    }
    return online;
  }

  /// true en cuanto responde cualquiera: DNS o conexión directa.
  static Future<bool> probeInternet() {
    final done = Completer<bool>();
    final tries = <Future<bool>>[
      for (final h in const ['music.youtube.com', 'one.one.one.one'])
        InternetAddress.lookup(h).then((r) => r.isNotEmpty),
      for (final ip in const ['1.1.1.1', '8.8.8.8'])
        Socket.connect(ip, 443, timeout: const Duration(seconds: 6)).then((s) {
          s.destroy();
          return true;
        }),
    ];
    var left = tries.length;
    for (final t in tries) {
      t
          .timeout(const Duration(seconds: 6))
          .then((ok) => ok, onError: (_) => false)
          .then((ok) {
            left--;
            if (done.isCompleted) return;
            if (ok) done.complete(true);
            if (!ok && left == 0) done.complete(false);
          });
    }
    return done.future;
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _t?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
