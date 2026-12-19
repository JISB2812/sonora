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
    p.setString(
      _key,
      jsonEncode({'start': startMs, 'launch': launchMs, 'fails': failsByDay}),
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
