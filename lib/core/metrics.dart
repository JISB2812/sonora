import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'diag.dart';

/// Métricas de calidad percibida (plan 2 · 05.25, 04.26, 12.22).
///
/// Solo locales: nunca salen del equipo. Se muestran en
/// Ajustes › Diagnóstico › Calidad.
class QualityMetrics {
  static const _key = 'qualityMetrics';
  static const _max = 60;

  /// Milisegundos desde tocar una canción hasta que suena.
  static final List<int> startMs = [];

  /// Milisegundos desde abrir la app hasta el primer cuadro.
  static final List<int> launchMs = [];

  /// Canciones que no se pudieron cargar (por día, últimos 14 días).
  static final Map<String, int> failsByDay = {};

  /// Uso de pantallas (plan 2 · 06.33 y 12.31): pantalla → visitas, por
  /// mes (`2026-12`). Solo cuentas, sin canciones ni horarios.
  static final Map<String, Map<String, int>> screens = {};

  static SharedPreferences? _prefs;

  static Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final raw = _prefs!.getString(_key);
      if (raw == null) return;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      startMs.addAll((m['start'] as List? ?? const []).cast<int>());
      launchMs.addAll((m['launch'] as List? ?? const []).cast<int>());
      failsByDay.addAll((m['fails'] as Map? ?? const {}).cast<String, int>());
      for (final e in (m['screens'] as Map? ?? const {}).entries) {
        screens['${e.key}'] = (e.value as Map).cast<String, int>();
      }
    } catch (_) {
      // Datos corruptos: se empieza de cero.
    }
  }

  static void _save() {
    final p = _prefs;
    if (p == null) return;
    final days = failsByDay.keys.toList()..sort();
    while (days.length > 14) {
      failsByDay.remove(days.removeAt(0));
    }
    final months = screens.keys.toList()..sort();
    while (months.length > 6) {
      screens.remove(months.removeAt(0));
    }
    p.setString(
      _key,
      jsonEncode({
        'start': startMs,
        'launch': launchMs,
        'fails': failsByDay,
        'screens': screens,
      }),
    );
  }

  static void _push(List<int> l, int v) {
    l.add(v);
    if (l.length > _max) l.removeAt(0);
  }

  static void recordStart(Duration d) {
    _push(startMs, d.inMilliseconds);
    Diag.log('primer sonido en ${d.inMilliseconds} ms');
    _save();
  }

  static void recordLaunch(Duration d) {
    _push(launchMs, d.inMilliseconds);
    Diag.log('arranque: primer cuadro en ${d.inMilliseconds} ms');
    _save();
  }

  static void recordScreen(String screen, [DateTime? at]) {
    final m = (at ?? DateTime.now()).toIso8601String().substring(0, 7);
    final s = screens.putIfAbsent(m, () => {});
    s[screen] = (s[screen] ?? 0) + 1;
    _save();
  }

  /// Pantallas más usadas en los últimos [months] meses, de más a menos.
  static List<(String, int)> topScreens({int months = 3, DateTime? now}) {
    final n = now ?? DateTime.now();
    final keep = {
      for (var i = 0; i < months; i++)
        DateTime(n.year, n.month - i).toIso8601String().substring(0, 7),
    };
    final total = <String, int>{};
    for (final e in screens.entries) {
      if (!keep.contains(e.key)) continue;
      for (final x in e.value.entries) {
        total[x.key] = (total[x.key] ?? 0) + x.value;
      }
    }
    return [for (final e in total.entries) (e.key, e.value)]
      ..sort((a, b) => b.$2.compareTo(a.$2));
  }

  /// Todo lo medido, para que la persona lo exporte (nada sale solo).
  static String exportJson() => const JsonEncoder.withIndent(' ').convert({
    'primerSonidoMs': startMs,
    'arranqueMs': launchMs,
    'fallosPorDia': failsByDay,
    'pantallasPorMes': screens,
  });

  static void recordFail([DateTime? at]) {
    final d = (at ?? DateTime.now()).toIso8601String().substring(0, 10);
    failsByDay[d] = (failsByDay[d] ?? 0) + 1;
    _save();
  }

  /// Percentil [p] (0–100) de [l], o null si no hay datos.
  static int? percentile(List<int> l, int p) {
    if (l.isEmpty) return null;
    final s = [...l]..sort();
    final i = ((p / 100) * (s.length - 1)).round();
    return s[i];
  }

  /// Resumen en una línea, para la pantalla y el registro técnico.
  static String summary() {
    String ms(int? v) => v == null ? '—' : '${(v / 1000).toStringAsFixed(1)} s';
    final fails7 = failsByDay.entries
        .where(
          (e) =>
              DateTime.parse(e.key)
                  .isAfter(DateTime.now().subtract(const Duration(days: 7))),
        )
        .fold<int>(0, (a, e) => a + e.value);
    return 'Primer sonido: típico ${ms(percentile(startMs, 50))}, '
        'lento ${ms(percentile(startMs, 95))} · '
        'Arranque: ${ms(percentile(launchMs, 50))} · '
        'Fallos en 7 días: $fails7';
  }
}
