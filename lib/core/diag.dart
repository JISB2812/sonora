import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

enum DiagLevel { info, aviso, error }

/// Un renglón del registro con sus datos separados (plan 2 · 05.47).
class DiagEntry {
  DiagEntry(this.at, this.level, this.module, this.track, this.message);
  final DateTime at;
  final DiagLevel level;
  final String module;

  /// Canción que sonaba, si había una.
  final String? track;
  final String message;

  String get line {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(at.hour)}:${two(at.minute)}:${two(at.second)} $message';
  }

  String toJson() => jsonEncode({
    'ts': at.toUtc().toIso8601String(),
    'nivel': level.name,
    'modulo': module,
    'cancion': ?track,
    'mensaje': message,
  });
}

/// Registro de diagnóstico: últimas 400 líneas en memoria (visibles y
/// copiables desde Ajustes › Actualizaciones y acerca de › Registro) y
/// copia en disco rotativa (sonora.jsonl + sonora.1.jsonl, 512 KB cada uno),
/// un JSON por renglón, para revisar fallos de sesiones anteriores.
class Diag {
  static final List<DiagEntry> entries = [];
  static List<String> get lines => [for (final e in entries) e.line];
  static final ValueNotifier<int> changes = ValueNotifier(0);
  static const _maxFile = 512 * 1024;
  static File? _file;
  static IOSink? _sink;
  static int _written = 0;

  /// Canción actual: acompaña a cada renglón.
  static String? track;

  /// Abre el archivo de registro (no en web).
  static Future<void> attachFile([Directory? folder]) async {
    if (kIsWeb) return;
    try {
      final dir = folder ?? await getApplicationSupportDirectory();
      final sep = Platform.pathSeparator;
      // Los registros de antes de v1.53 eran texto suelto.
      for (final n in const ['sonora.log', 'sonora.1.log']) {
        final old = File('${dir.path}$sep$n');
        if (old.existsSync()) old.deleteSync();
      }
      final f = File('${dir.path}${sep}sonora.jsonl');
      _file = f;
      _written = await f.exists() ? await f.length() : 0;
      if (_written > _maxFile) await _rotate();
      _sink ??= f.openWrite(mode: FileMode.append);
      log('--- inicio de sesión ---', module: 'app');
    } catch (_) {}
  }

  static File _old(File f) =>
      File(f.path.replaceFirst('sonora.jsonl', 'sonora.1.jsonl'));

  /// Termina de escribir lo pendiente (al cerrar la app).
  static Future<void> flush() async {
    try {
      await _sink?.flush();
    } catch (_) {}
  }

  @visibleForTesting
  static Future<void> detachFile() async {
    final s = _sink;
    _sink = null;
    _file = null;
    await s?.close();
  }

  /// Renglones que llegan mientras se cambia de archivo.
  static List<String>? _held;

  /// Se pasa a sonora.1.jsonl y se empieza otro. Espera a soltar el archivo
  /// antes de moverlo: Windows no deja renombrar un archivo abierto, y antes
  /// el registro dejaba de guardarse en disco a mitad de la sesión.
  static Future<void> _rotate() async {
    final f = _file;
    if (f == null || _held != null) return;
    final held = _held = <String>[];
    final s = _sink;
    _sink = null;
    try {
      await s?.close();
    } catch (_) {}
    final old = _old(f);
    try {
      if (old.existsSync()) old.deleteSync();
      f.renameSync(old.path);
    } catch (_) {
      // No se pudo mover: se copia y se empieza el actual de cero.
      try {
        f.copySync(old.path);
      } catch (_) {}
    }
    try {
      // ignore: close_sinks
      final sink = File(f.path).openWrite(mode: FileMode.write);
      _written = 0;
      for (final l in held) {
        sink.write(l);
        _written += l.length;
      }
      _sink = sink;
    } catch (_) {}
    _held = null;
  }

  @visibleForTesting
  static Future<void> rotateForTest() => _rotate();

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

  static final _prefix = RegExp(r'^([A-Za-zÁ-úñ_\- ]{2,28}?)(?: [\w-]{11})?: ');
  static final _bad = RegExp(
    r'\berror\b|exception|no se pudo arrancar|no capturado',
    caseSensitive: false,
  );
  static final _warn = RegExp(
    r'fall[óo]|no se pudo|corte|frena|sin internet|rechaz|demor|timeout|HTTP [45]\d\d',
    caseSensitive: false,
  );

  /// Los avisos ya vienen como «módulo: qué pasó».
  static String moduleOf(String msg) =>
      _prefix.firstMatch(msg)?[1]?.toLowerCase() ?? 'app';

  static DiagLevel levelOf(String msg) => _bad.hasMatch(msg)
      ? DiagLevel.error
      : _warn.hasMatch(msg)
      ? DiagLevel.aviso
      : DiagLevel.info;

  static void log(
    String msg, {
    DiagLevel? level,
    String? module,
    String? track,
  }) {
    final clean = sanitize(msg);
    final e = DiagEntry(
      DateTime.now(),
      level ?? levelOf(clean),
      module ?? moduleOf(clean),
      track ?? Diag.track,
      clean,
    );
    entries.add(e);
    if (entries.length > 400) entries.removeRange(0, entries.length - 400);
    changes.value++;
    debugPrint('[Sonora] $clean');
    final line = '${e.toJson()}\n';
    final held = _held;
    final s = _sink;
    if (held != null) {
      held.add(line);
    } else if (s != null) {
      s.write(line);
      _written += line.length;
      if (_written > _maxFile) unawaited(_rotate());
    }
  }

  /// Bytes del registro en disco (panel de privacidad).
  static Future<int> bytes() async {
    final f = _file;
    if (f == null) return 0;
    await flush();
    var n = 0;
    for (final x in [f, _old(f)]) {
      if (x.existsSync()) n += await x.length();
    }
    return n;
  }

  /// Borra el registro (lo de la memoria y lo del disco).
  static Future<void> clear() async {
    entries.clear();
    changes.value++;
    final f = _file;
    if (f == null) return;
    final s = _sink;
    _sink = null;
    try {
      await s?.close();
    } catch (_) {}
    try {
      final old = _old(f);
      if (old.existsSync()) old.deleteSync();
    } catch (_) {}
    try {
      _sink = f.openWrite(mode: FileMode.write);
      _written = 0;
    } catch (_) {}
    log('registro borrado a pedido', module: 'app');
  }

  /// Versión y equipo: va primero al copiar el registro.
  static String about = '';

  static String dump() => [if (about.isNotEmpty) about, ...lines].join('\n');

  /// Todo lo guardado (también de sesiones anteriores), un JSON por renglón.
  static Future<String> exportJsonl() async {
    final head = jsonEncode({
      'ts': DateTime.now().toUtc().toIso8601String(),
      'nivel': 'info',
      'modulo': 'equipo',
      'mensaje': about,
    });
    final f = _file;
    if (f != null) {
      try {
        await flush();
        final old = _old(f);
        final all = [
          if (old.existsSync()) await old.readAsString(),
          if (f.existsSync()) await f.readAsString(),
        ].join();
        if (all.isNotEmpty) return '$head\n$all';
      } catch (_) {}
    }
    return [head, for (final e in entries) e.toJson()].join('\n');
  }
}
