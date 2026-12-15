import 'package:flutter/services.dart';

/// Vibración breve de confirmación (sin efecto en Windows ni web).
class Haptics {
  static bool enabled = true;

  static void tap() {
    if (enabled) HapticFeedback.selectionClick();
  }

  static void success() {
    if (enabled) HapticFeedback.lightImpact();
  }
}
