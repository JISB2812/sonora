import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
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
    try {
      var ok = await _probe();
      if (!ok && online) {
        await Future<void>.delayed(confirmDelay);
        ok = await _probe();
      }
      online = ok;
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
