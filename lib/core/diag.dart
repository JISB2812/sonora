import 'package:flutter/foundation.dart';

/// Registro de diagnóstico en memoria (últimas 400 líneas), visible y
/// copiable desde Ajustes › Actualizaciones y acerca de › Registro.
class Diag {
  static final List<String> lines = [];
  static final ValueNotifier<int> changes = ValueNotifier(0);

  static void log(String msg) {
    final t = DateTime.now();
    final ts =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
    // Nunca guardamos URLs completas: solo host y parámetros útiles.
    final clean = msg.replaceAllMapped(
      RegExp(r'https?://([^/\s]+)/\S*'),
      (m) {
        final u = m[0]!;
        final c = RegExp(r'[?&]c=([A-Z_]+)').firstMatch(u)?[1];
        final itag = RegExp(r'[?&]itag=(\d+)').firstMatch(u)?[1];
        return '<${m[1]}${c != null ? ' c=$c' : ''}${itag != null ? ' itag=$itag' : ''}>';
      },
    );
    lines.add('$ts $clean');
    if (lines.length > 400) lines.removeRange(0, lines.length - 400);
    changes.value++;
    debugPrint('[Sonora] $clean');
  }

  static String dump() => lines.join('\n');
}
