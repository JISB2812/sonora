import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'diag.dart';
import 'platform.dart';
import 'power_stub.dart' if (dart.library.ffi) 'power_windows.dart';

/// Ahorro de batería (plan 2 · 05.40): con menos de 20 % y sin cargar (o si el
/// equipo ya está ahorrando), Sonora adelanta menos canciones, apaga las
/// animaciones y sincroniza más espaciado. La música suena igual.
class Power {
  static const lowLevel = 20;

  /// Está ahorrando ahora.
  static final saving = ValueNotifier<bool>(false);

  /// Ajuste de la persona.
  static bool enabled = true;

  static bool judge({
    required int? level,
    required bool charging,
    required bool saver,
    bool enabled = true,
  }) =>
      enabled &&
      !charging &&
      (saver || (level != null && level >= 0 && level < lowLevel));

  /// Lee la batería: (nivel 0–100 o null, cargando, ahorro del sistema). Se
  /// reemplaza en las pruebas.
  static Future<(int?, bool, bool)> Function() read = _read;

  static Future<(int?, bool, bool)> _read() async {
    if (kIsWeb) return (null, true, false);
    if (isWindows) return windowsPower();
    if (!isAndroid) return (null, true, false);
    final m = await const MethodChannel('sonora/platform')
        .invokeMapMethod<String, dynamic>('battery')
        .timeout(const Duration(seconds: 2));
    return (
      (m?['level'] as num?)?.toInt(),
      m?['charging'] == true,
      m?['saver'] == true,
    );
  }

  static Future<void> check() async {
    try {
      final (level, charging, saver) = await read();
      final v = judge(
        level: level,
        charging: charging,
        saver: saver,
        enabled: enabled,
      );
      if (v == saving.value) return;
      Diag.log(
        v
            ? 'batería: ${saver ? 'el equipo ahorra' : '$level %'}, modo ahorro'
            : 'batería: fin del modo ahorro',
      );
      saving.value = v;
    } catch (_) {
      // Sin dato (la app cerrada, por ejemplo): queda como estaba.
    }
  }
}
