import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Ajuste de sincronía de la letra por canción (plan 2 · 06.53): si la letra
/// va adelantada o atrasada, se corrige una vez y queda guardado.
class LyricsOffset {
  LyricsOffset._();

  static const _key = 'lyricsOffsets';
  static const step = Duration(milliseconds: 500);
  static const limit = Duration(seconds: 10);
  static const keep = 500;

  static Future<Map<String, int>> _all() async {
    final p = await SharedPreferences.getInstance();
    try {
      final j = jsonDecode(p.getString(_key) ?? '{}') as Map;
      return {for (final e in j.entries) '${e.key}': (e.value as num).toInt()};
    } catch (_) {
      return {};
    }
  }

  /// Ajuste guardado para [id] (positivo: la letra se adelanta).
  static Future<Duration> of(String id) async =>
      Duration(milliseconds: (await _all())[id] ?? 0);

  static Future<void> set(String id, Duration d) async {
    final all = await _all();
    final ms = d.inMilliseconds.clamp(
      -limit.inMilliseconds,
      limit.inMilliseconds,
    );
    all.remove(id);
    if (ms != 0) all[id] = ms;
    // Las más viejas se van primero.
    while (all.length > keep) {
      all.remove(all.keys.first);
    }
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(all));
  }

  /// «+1,5 s» / «−0,5 s».
  static String label(Duration d) {
    final s = (d.inMilliseconds / 1000).abs().toStringAsFixed(1);
    return '${d.isNegative ? '−' : '+'}${s.replaceAll('.', ',')} s';
  }
}
