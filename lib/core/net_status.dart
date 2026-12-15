import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Detecta si hay internet (consulta DNS liviana). En web siempre "en línea".
class NetStatus extends ChangeNotifier {
  bool online = true;
  bool checking = false;
  Timer? _t;

  void start() {
    if (kIsWeb) return;
    check();
    _t = Timer.periodic(const Duration(seconds: 45), (_) => check());
  }

  Future<bool> check() async {
    if (kIsWeb || checking) return online;
    checking = true;
    var ok = false;
    for (final host in const ['music.youtube.com', 'one.one.one.one']) {
      try {
        final r = await InternetAddress.lookup(host)
            .timeout(const Duration(seconds: 4));
        if (r.isNotEmpty) {
          ok = true;
          break;
        }
      } catch (_) {}
    }
    checking = false;
    if (ok != online) {
      online = ok;
    }
    notifyListeners();
    return online;
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }
}
