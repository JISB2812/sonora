import 'dart:async';
import 'dart:math' as math;

import 'db.dart';
import 'diag.dart';
import 'scheduler.dart';

/// Cómo terminó un envío.
enum Sent {
  /// Listo: se saca de la cola.
  done,

  /// Falló: se prueba de nuevo, cada vez más espaciado.
  retry,

  /// Todavía no se puede (el otro equipo está apagado): no cuenta como falla.
  later,

  /// No tiene arreglo (el servicio lo rechazó): se descarta.
  drop,
}

/// Envíos que esperan (plan 2 · 05.48, 06.31): quedan en la base, así que
/// sobreviven a cerrar la app, a la falta de red y al otro equipo apagado.
class Outbox {
  Outbox(this.db, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final LibraryDb db;
  final DateTime Function() _now;

  /// Quién envía cada tipo de pendiente.
  final Map<String, Future<Sent> Function(String payload)> handlers = {};

  /// Más allá de esto se van los más viejos.
  static const maxItems = 1000;

  int get _ms => _now().millisecondsSinceEpoch;

  void put(String coll, String payload) {
    db.db.execute(
      'INSERT OR IGNORE INTO outbox(coll, payload, created) VALUES(?,?,?)',
      [coll, payload, _ms],
    );
    db.db.execute(
      'DELETE FROM outbox WHERE id <= '
      '(SELECT max(id) FROM outbox) - $maxItems',
    );
  }

  void remove(String coll, String payload) => db.db.execute(
    'DELETE FROM outbox WHERE coll = ? AND payload = ?',
    [coll, payload],
  );

  bool has(String coll, String payload) => db.db.select(
    'SELECT 1 FROM outbox WHERE coll = ? AND payload = ?',
    [coll, payload],
  ).isNotEmpty;

  /// ¿Hay que esperar antes de volver a intentar?
  bool waiting(String coll, String payload) => db.db.select(
    'SELECT 1 FROM outbox WHERE coll = ? AND payload = ? AND next > ?',
    [coll, payload, _ms],
  ).isNotEmpty;

  int count([String? coll]) =>
      db.db.select(
            'SELECT count(*) n FROM outbox WHERE coll = coalesce(?, coll)',
            [coll],
          ).first['n']
          as int;

  /// 30 s, 1 min, 2 min… hasta 1 h.
  static Duration wait(int tries) =>
      Duration(seconds: math.min(3600, 30 * (1 << math.min(tries, 7))));

  void failed(String coll, String payload) {
    put(coll, payload);
    final r = db.db.select(
      'SELECT tries FROM outbox WHERE coll = ? AND payload = ?',
      [coll, payload],
    );
    if (r.isEmpty) return;
    final tries = r.first['tries'] as int;
    db.db.execute(
      'UPDATE outbox SET tries = ?, next = ? WHERE coll = ? AND payload = ?',
      [tries + 1, _ms + wait(tries).inMilliseconds, coll, payload],
    );
  }

  bool _running = false;

  /// Envía lo que ya le toca. Devuelve cuántos salieron.
  Future<int> run() async {
    if (_running) return 0;
    _running = true;
    var ok = 0;
    try {
      final due = db.db.select(
        'SELECT coll, payload FROM outbox WHERE next <= ? ORDER BY id LIMIT 50',
        [_ms],
      );
      final stop = <String>{};
      for (final r in due) {
        final coll = r['coll'] as String, payload = r['payload'] as String;
        final send = handlers[coll];
        if (send == null || stop.contains(coll)) continue;
        Sent res;
        try {
          res = await send(payload);
        } catch (e) {
          Diag.log('pendientes: $coll falló ($e)');
          res = Sent.retry;
        }
        switch (res) {
          case Sent.done:
            ok++;
            remove(coll, payload);
          case Sent.drop:
            remove(coll, payload);
          case Sent.later:
            break;
          case Sent.retry:
            failed(coll, payload);
            // Un servicio caído no se insiste con el resto de la tanda; los
            // equipos sí son independientes entre ellos.
            if (coll != 'sync') stop.add(coll);
        }
      }
    } finally {
      _running = false;
    }
    if (ok > 0) Diag.log('pendientes: $ok enviados, quedan ${count()}');
    return ok;
  }

  void schedule([Scheduler? s]) => (s ?? Scheduler.instance).add(
    'pendientes',
    const Duration(minutes: 1),
    run,
    first: const Duration(seconds: 20),
    needsNet: true,
    savingFactor: 5,
  );
}
