import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'diag.dart';

/// Limpieza automática al arrancar (en segundo plano): instaladores ya
/// usados, descargas cortadas y temporales de audio viejos.
class Cleanup {
  /// Archivos que se pueden borrar en [files] (nombre → fecha), sin tocar
  /// nada de la build actual [build] ni lo que tenga menos de [maxAge].
  static List<String> pick(
    Map<String, DateTime> files, {
    required int build,
    required DateTime now,
    Duration maxAge = const Duration(days: 1),
  }) {
    final out = <String>[];
    final setup = RegExp(r'sonora-setup-b(\d+)\.exe$');
    for (final e in files.entries) {
      final name = e.key.split(RegExp(r'[\\/]')).last;
      final m = setup.firstMatch(name);
      if (m != null) {
        if (int.parse(m.group(1)!) <= build) out.add(e.key);
      } else if ((name.endsWith('.part') ||
              (name.startsWith('sonora_') && name.endsWith('.m4a'))) &&
          now.difference(e.value) > maxAge) {
        out.add(e.key);
      }
    }
    return out;
  }

  static Future<void> run(int build) async {
    if (kIsWeb) return;
    try {
      final dirs = <Directory>[
        Directory.systemTemp,
        await getTemporaryDirectory(),
        Directory(
          '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}downloads',
        ),
      ];
      final files = <String, DateTime>{};
      for (final d in dirs) {
        if (!d.existsSync()) continue;
        await for (final f in d.list()) {
          if (f is File) files[f.path] = (await f.stat()).modified;
        }
      }
      final del = pick(files, build: build, now: DateTime.now());
      for (final p in del) {
        try {
          await File(p).delete();
        } catch (_) {}
      }
      if (del.isNotEmpty) Diag.log('limpieza: ${del.length} archivos viejos');
    } catch (_) {}
  }
}
