import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Registro de diagnóstico: últimas 400 líneas en memoria (visibles y
/// copiables desde Ajustes › Actualizaciones y acerca de › Registro) y
/// copia en disco rotativa (sonora.log + sonora.1.log, 512 KB cada uno)
/// para poder revisar fallos de sesiones anteriores.
class Diag {
  static final List<String> lines = [];
  static final ValueNotifier<int> changes = ValueNotifier(0);
  static const _maxFile = 512 * 1024;
  static File? _file;
  static IOSink? _sink;
  static int _written = 0;

  /// Abre el archivo de registro (no en web).
  static Future<void> attachFile() async {
    if (kIsWeb) return;
    try {
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}${Platform.pathSeparator}sonora.log');
      _file = f;
      _written = await f.exists() ? await f.length() : 0;
      if (_written > _maxFile) _rotate();
      _sink ??= f.openWrite(mode: FileMode.append);
      log('--- inicio de sesión ---');
    } catch (_) {}
  }

  /// Termina de escribir lo pendiente (al cerrar la app).
  static Future<void> flush() async {
    try {
      await _sink?.flush();
    } catch (_) {}
  }

  static void _rotate() {
    final f = _file;
    if (f == null) return;
    try {
      _sink?.close();
      _sink = null;
      final old = File(f.path.replaceFirst('sonora.log', 'sonora.1.log'));
      if (old.existsSync()) old.deleteSync();
      f.renameSync(old.path);
      _written = 0;
      _sink = File(f.path).openWrite(mode: FileMode.append);
    } catch (_) {}
  }

  /// Quita URLs completas: solo deja host y parámetros útiles.
  static String sanitize(String msg) => msg
      .replaceAllMapped(
        RegExp(r'https?://([^/\s]+)/\S*'),
        (m) {
          final u = m[0]!;
          final c = RegExp(r'[?&]c=([A-Z_]+)').firstMatch(u)?[1];
          final itag = RegExp(r'[?&]itag=(\d+)').firstMatch(u)?[1];
          return '<${m[1]}${c != null ? ' c=$c' : ''}${itag != null ? ' itag=$itag' : ''}>';
        },
        // Claves de API que pudieran colarse en un mensaje de error.
      )
      .replaceAllMapped(
        RegExp(r'(key|token)=[A-Za-z0-9_\-]{12,}'),
        (m) => '${m[1]}=***',
      );

  static void log(String msg) {
    final t = DateTime.now();
    final ts =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
    final clean = sanitize(msg);
    lines.add('$ts $clean');
    if (lines.length > 400) lines.removeRange(0, lines.length - 400);
    changes.value++;
    debugPrint('[Sonora] $clean');
    final s = _sink;
    if (s != null) {
      final line = '${t.toIso8601String().substring(0, 19)} $clean\n';
      s.write(line);
      _written += line.length;
      if (_written > _maxFile) _rotate();
    }
  }

  /// Versión y equipo: va primero al copiar el registro.
  static String about = '';

  static String dump() => [if (about.isNotEmpty) about, ...lines].join('\n');
}
