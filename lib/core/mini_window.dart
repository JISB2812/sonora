import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:window_manager/window_manager.dart';

import 'diag.dart';
import 'platform.dart';

/// Mini reproductor de Windows: ventana compacta y siempre visible.
class MiniWindow {
  static final ValueNotifier<bool> active = ValueNotifier(false);
  static Rect? _before;
  static bool _ready = false;

  static bool get supported => isWindows;

  static Future<void> init() async {
    if (!supported) return;
    try {
      await windowManager.ensureInitialized();
      _ready = true;
    } catch (e) {
      Diag.log('ventana: $e');
    }
  }

  static Future<void> toggle() => active.value ? exit() : enter();

  static Future<void> enter() async {
    if (!_ready || active.value) return;
    try {
      _before = await windowManager.getBounds();
      await windowManager.setMinimumSize(const Size(340, 132));
      await windowManager.setSize(const Size(400, 150));
      await windowManager.setAlwaysOnTop(true);
      active.value = true;
    } catch (e) {
      Diag.log('mini reproductor: $e');
    }
  }

  static Future<void> exit() async {
    if (!_ready || !active.value) return;
    try {
      await windowManager.setAlwaysOnTop(false);
      await windowManager.setMinimumSize(const Size(480, 400));
      final b = _before;
      if (b != null) await windowManager.setBounds(b);
    } catch (e) {
      Diag.log('mini reproductor: $e');
    }
    active.value = false;
  }
}
