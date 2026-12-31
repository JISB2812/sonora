import 'package:flutter/services.dart';

/// Vibración breve de confirmación (sin efecto en Windows ni web). Cada
/// tipo de evento tiene su patrón (plan 2 · 03.57), para distinguirlos sin
/// mirar: elegir es un toque, lograr algo un golpe suave, un aviso uno firme.
class Haptics {
  static bool enabled = true;

  /// Elegir o cambiar algo (favorito, siguiente canción).
  static void tap() {
    if (enabled) HapticFeedback.selectionClick();
  }

  /// Algo salió bien (lista guardada, canción agregada).
  static void success() {
    if (enabled) HapticFeedback.lightImpact();
  }

  /// Un aviso importante en pantalla (algo falló o cambió solo).
  static void warning() {
    if (enabled) HapticFeedback.heavyImpact();
  }
}
