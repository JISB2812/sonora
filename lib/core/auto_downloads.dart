import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'diag.dart';
import 'downloads.dart';
import 'library.dart';
import 'models.dart';
import 'net_status.dart';
import 'platform.dart';
import 'player_controller.dart';
import 'scheduler.dart';
import 'settings.dart';

/// Guarda solas las canciones más escuchadas para que suenen sin depender
/// de internet, dentro de un límite de espacio. Trabaja mientras la app está
/// abierta o sonando, de a una canción.
class AutoDownloads {
  AutoDownloads(
    this.downloads,
    this.library,
    this.settings,
    this.player,
    this.net,
  );

  final Downloads downloads;
  final Library library;
  final Settings settings;
  final PlayerController player;
  final NetStatus net;

  static const _ch = MethodChannel('sonora/platform');

  /// Más largas que esto (mezclas, conciertos) no se guardan solas.
  static const maxSeconds = 15 * 60;

  /// Espacio que siempre se le deja libre al equipo.
  static const minFreeMb = 1024;

  static const _task = 'guardado automático';

  /// Canciones por tanda: entre tanda y tanda pasan las otras tareas.
  static const perRun = 5;

  bool _running = false;
  String? _lastPlayed;
  final Map<String, int> _fails = {};

  void start() {
    if (!downloads.supported) return;
    Scheduler.instance.add(
      _task,
      const Duration(minutes: 30),
      run,
      first: const Duration(minutes: 1),
      priority: TaskPriority.low,
      needsNet: true,
      pauseWhenSaving: true,
    );
    // Cada canción nueva puede cambiar cuáles son las más escuchadas.
    library.addListener(() {
      final last = library.history.firstOrNull?.id;
      if (last == _lastPlayed) return;
      _lastPlayed = last;
      schedule(const Duration(minutes: 2));
    });
    var online = net.online;
    net.addListener(() {
      if (net.online && !online) schedule(const Duration(seconds: 30));
      online = net.online;
    });
    var on = settings.autoDownload;
    var mb = settings.autoDownloadMb;
    settings.addListener(() {
      if (settings.autoDownload == on && settings.autoDownloadMb == mb) return;
      on = settings.autoDownload;
      mb = settings.autoDownloadMb;
      schedule(const Duration(seconds: 3));
    });
  }

  void schedule(Duration d) => Scheduler.instance.soon(_task, d);

  static int estimate(Track t) =>
      // AAC de 128 kbps ≈ 16,2 KB por segundo.
      (t.durationSec > 0 ? t.durationSec : 240) * 16500;

  /// Qué bajar y qué borrar. [wanted] va de la más a la menos escuchada;
  /// [have] son las automáticas ya guardadas (id → bytes) y [manual] las que
  /// eligió la persona, que no cuentan para el límite ni se borran.
  static ({List<Track> get, List<String> drop}) plan({
    required List<Track> wanted,
    required Map<String, int> have,
    required Set<String> manual,
    required int limit,
  }) {
    final keep = <String>{};
    final get = <Track>[];
    var used = 0;
    for (final t in wanted) {
      if (manual.contains(t.id) || keep.contains(t.id)) continue;
      // Margen para las que faltan: si el archivo real saliera más grande
      // que lo estimado, se borraría y se volvería a bajar en cada vuelta.
      final size = have[t.id] ?? estimate(t) * 5 ~/ 4;
      if (used + size > limit) break;
      used += size;
      keep.add(t.id);
      if (!have.containsKey(t.id)) get.add(t);
    }
    // Las que ya no están entre las más escuchadas se quedan mientras haya
    // lugar (puede ser de otra persona de la casa).
    var total = used;
    final drop = <String>[];
    for (final e in have.entries) {
      if (keep.contains(e.key)) continue;
      if (total + e.value <= limit) {
        total += e.value;
      } else {
        drop.add(e.key);
      }
    }
    return (get: get, drop: drop);
  }

  List<Track> _wanted() {
    final seen = <String>{};
    return library
        .withoutBlocked([
          for (final (t, n) in library.topTracks(limit: 600))
            if (n >= 2) t,
          ...library.favorites,
        ])
        .where(
          (t) =>
              t.isSong &&
              t.url == null &&
              t.durationSec <= maxSeconds &&
              seen.add(t.id),
        )
        .toList();
  }

  /// Por qué no se puede bajar ahora, o null si se puede.
  Future<String?> _blocked() async {
    if (!settings.autoDownload) return 'apagado';
    if (!net.online) return 'sin internet';
    if (downloads.source.blocked) return 'YouTube frena los pedidos';
    if (!isAndroid) return null;
    try {
      final m = await _ch.invokeMapMethod<String, dynamic>('netInfo');
      if (settings.autoDownloadWifi && m?['metered'] == true) {
        return 'con datos móviles';
      }
      if (((m?['freeMb'] as int?) ?? minFreeMb) < minFreeMb) {
        return 'queda poco espacio';
      }
      return null;
    } catch (_) {
      // Sin respuesta (app en segundo plano): no gastar datos por las dudas.
      return settings.autoDownloadWifi ? 'red desconocida' : null;
    }
  }

  Future<void> run() async {
    if (_running) return;
    _running = true;
    await downloads.importFinished();
    var ok = 0, streak = 0;
    try {
      final all = {for (final t in downloads.tracks) t.id: t};
      final p = plan(
        wanted: settings.autoDownload ? _wanted() : const [],
        have: downloads.autoSizes,
        manual: {
          for (final id in all.keys)
            if (!downloads.isAuto(id)) id,
        },
        limit: settings.autoDownloadMb * 1024 * 1024,
      );
      final playing = player.current?.id;
      for (final id in p.drop) {
        if (id != playing && all[id] != null) await downloads.remove(all[id]!);
      }
      // Quedan anotadas: si la app se cierra, siguen en segundo plano.
      await downloads.planAuto(p.get);
      for (final t in p.get) {
        if (ok >= perRun) {
          schedule(const Duration(seconds: 10));
          break;
        }
        if ((_fails[t.id] ?? 0) >= 3) continue;
        final why = await _blocked();
        if (why != null) {
          if (why != 'apagado') Diag.log('guardado automático en pausa: $why');
          break;
        }
        // Lo que está cargando para sonar va primero.
        for (var i = 0; i < 30 && (player.loading || player.buffering); i++) {
          await Future<void>.delayed(const Duration(seconds: 2));
        }
        if (await downloads.download(t, auto: true)) {
          ok++;
          streak = 0;
          _fails.remove(t.id);
        } else {
          _fails[t.id] = (_fails[t.id] ?? 0) + 1;
          // YouTube o la red no responden: seguir en la próxima vuelta.
          if (++streak >= 3) break;
        }
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      if (ok > 0) Diag.log('guardado automático: $ok canciones nuevas');
    } on FileSystemException catch (e) {
      Diag.log('guardado automático: $e');
    } finally {
      _running = false;
    }
  }
}
