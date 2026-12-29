import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:sqlite3/common.dart' show Row;

import 'db.dart';

/// Sincronización entre equipos: qué se comparte y cómo se juntan los
/// datos de dos equipos sin perder nada.
///
/// Favoritos, listas, estilos, podcasts y artistas seguidos se guardan
/// como "conjuntos con fecha": cada elemento recuerda cuándo se agregó,
/// cambió o quitó por última vez, y al juntar gana el cambio más nuevo.
/// Así quitar un favorito en el celular también lo quita en la TV.
/// El historial y las reproducciones se suman (nunca se borran).
extension SyncDb on LibraryDb {
  /// Colecciones con fecha por elemento.
  static const sets = [
    'favorites',
    'lists',
    'styles',
    'pods',
    'follow',
    'skins',
  ];

  /// Valores que se copian enteros (gana el más nuevo).
  static const whole = ['radios', 'searches'];

  /// Máximo de elementos borrados que se recuerdan por colección.
  static const maxTombstones = 2000;

  /// Orden total entre dos versiones de un elemento: gana la fecha más
  /// nueva y, si empatan (mismo milisegundo), la que está viva y luego la
  /// huella mayor. Así todos los equipos eligen lo mismo (plan 2 · 08.30).
  static bool newer(Map a, Map b) {
    final c = (a['t'] as num).compareTo(b['t'] as num);
    if (c != 0) return c > 0;
    String k(Map m) => m['h'] == null ? '0' : '1${m['h']}';
    return k(a).compareTo(k(b)) > 0;
  }

  static String _h(Object o) =>
      sha1.convert(utf8.encode(jsonEncode(o))).toString().substring(0, 16);

  /// Huella de cada elemento de [coll] (id → huella), leída de la base.
  Map<String, String> syncHashes(String pid, String coll) {
    switch (coll) {
      case 'favorites':
        return {
          for (final r in db.select(
            'SELECT track_id FROM favorites WHERE profile_id = ?',
            [pid],
          ))
            r['track_id'] as String: '',
        };
      case 'lists':
        final out = <String, String>{};
        for (final r in db.select(
          'SELECT * FROM playlists WHERE profile_id = ?',
          [pid],
        )) {
          final items = [
            for (final i in db.select(
              'SELECT track_id FROM playlist_items WHERE playlist_id = ? '
              'ORDER BY pos',
              [r['id']],
            ))
              i['track_id'],
          ];
          out[r['id'] as String] = _h([
            r['name'],
            r['src'],
            r['description'],
            r['pinned'],
            items,
          ]);
        }
        return out;
      case 'styles':
        return {
          for (final r in db.select(
            'SELECT track_id, style FROM track_styles WHERE profile_id = ?',
            [pid],
          ))
            r['track_id'] as String: r['style'] as String,
        };
      case 'pods':
        return {
          for (final r in db.select(
            'SELECT feed FROM podcast_subs WHERE profile_id = ?',
            [pid],
          ))
            r['feed'] as String: '',
        };
      case 'follow':
        return {
          for (final a in (getJson(pid, 'follow') as List? ?? const []))
            '$a': '',
        };
      case 'skins':
        return {
          for (final r in db.select(
            'SELECT id, name, spec FROM skins WHERE profile_id = ?',
            [pid],
          ))
            r['id'] as String: _h([r['name'], r['spec']]),
        };
    }
    return const {};
  }

  /// Fecha (t), huella (h; null = borrado) y autor (b) de cada elemento.
  /// Con [since], solo lo que cambió desde esa versión y no hizo [notBy].
  Map<String, Map<String, dynamic>> syncState(
    String pid,
    String coll, {
    int since = -1,
    String? notBy,
  }) => {
    for (final r in db.select(
      'SELECT item, t, h, updated_by b FROM sync_items '
      'WHERE profile_id = ? AND coll = ? AND rev > ?',
      [pid, coll, since],
    ))
      if (notBy == null || r['b'] != notBy)
        r['item'] as String: {
          't': r['t'],
          'h': r['h'],
          if (r['b'] != '') 'b': r['b'],
        },
  };

  /// ¿Ya se llevaba la cuenta de [coll]?
  bool _tracking(String pid, String coll) => get(pid, 'syncv:$coll') != null;

  void _saveState(
    String pid,
    String coll,
    Map<String, Map<String, dynamic>> st,
  ) {
    final dead = st.entries.where((e) => e.value['h'] == null).toList();
    if (dead.length > maxTombstones) {
      dead.sort((a, b) => (a.value['t'] as num).compareTo(b.value['t'] as num));
      for (final e in dead.take(dead.length - maxTombstones)) {
        st.remove(e.key);
      }
    }
    if (!_tracking(pid, coll)) set(pid, 'syncv:$coll', '1');
    final old = syncState(pid, coll);
    for (final e in st.entries) {
      final o = old.remove(e.key), v = e.value;
      if (o != null && o['t'] == v['t'] && o['h'] == v['h']) continue;
      db.execute(
        'INSERT INTO sync_items(profile_id, coll, item, t, h, updated_by) '
        'VALUES(?,?,?,?,?,?) ON CONFLICT(profile_id, coll, item) DO UPDATE '
        'SET t = excluded.t, h = excluded.h, updated_by = excluded.updated_by',
        [pid, coll, e.key, (v['t'] as num).toInt(), v['h'], v['b'] ?? ''],
      );
    }
    for (final id in old.keys) {
      db.execute(
        'DELETE FROM sync_items WHERE profile_id = ? AND coll = ? AND item = ?',
        [pid, coll, id],
      );
    }
  }

  /// Registra qué cambió en [coll] entre [before] y [after]. Lo que ya
  /// existía antes de la primera vez queda con fecha 1 (muy viejo), para
  /// que al vincular dos equipos se sumen sus bibliotecas.
  void syncTrack(
    String pid,
    String coll,
    Map<String, String> before,
    Map<String, String> after, {
    int? now,
  }) {
    if (pid.isEmpty) return;
    final fresh = !_tracking(pid, coll);
    final st = syncState(pid, coll);
    if (fresh) {
      for (final e in before.entries) {
        st[e.key] = {'t': 1, 'h': e.value};
      }
    }
    final ts = now ?? this.now();
    // Un cambio siempre es más nuevo que lo que reemplaza, aunque el reloj
    // de este equipo atrase.
    Map<String, dynamic> stamp(Map<String, dynamic>? old, String? h) => {
      't': math.max(ts, ((old?['t'] as num?)?.toInt() ?? 0) + 1),
      'h': h,
      'b': deviceId,
    };
    var changed = fresh;
    for (final e in after.entries) {
      final s = st[e.key];
      if (s == null || s['h'] != e.value) {
        st[e.key] = stamp(s, e.value);
        changed = true;
      }
    }
    for (final e in st.entries.toList()) {
      if (e.value['h'] != null && !after.containsKey(e.key)) {
        st[e.key] = stamp(e.value, null);
        changed = true;
      }
    }
    if (changed) {
      _saveState(pid, coll, st);
      onChange?.call();
    }
  }

  /// Guardado de un valor entero ([whole]): recuerda cuándo cambió.
  void syncTouch(String pid, String key, {int? now}) {
    if (pid.isEmpty) return;
    final old = int.tryParse(get(pid, 'sync:mod:$key') ?? '') ?? 0;
    set(pid, 'sync:mod:$key', '${math.max(now ?? this.now(), old + 1)}');
    onChange?.call();
  }

  /// Lo que se comparte, listo para enviar al otro equipo: todo o, con
  /// [since] (plan 2 · 05.36), solo lo que cambió después de esa versión.
  /// Lo que hizo el propio equipo [to] no se le devuelve.
  Map<String, dynamic> syncSnapshot({int since = -1, String? to}) => tx(() {
    // Que cada colección tenga su estado aunque nunca se haya tocado.
    for (final p in db.select('SELECT id FROM profiles')) {
      final pid = p['id'] as String;
      for (final c in sets) {
        if (!_tracking(pid, c)) {
          final h = syncHashes(pid, c);
          syncTrack(pid, c, h, h);
        }
      }
    }
    final all = since < 0;
    List<Map<String, Object?>> rows(String sql, [bool Function(Row)? keep]) => [
      for (final r in db.select(sql))
        if (keep == null || keep(r))
          {
            for (final c in r.keys)
              if (c != 'rev') c: r[c],
          },
    ];
    // Fechas de los elementos que van, con el formato de siempre: un equipo
    // con una versión anterior también las entiende.
    final state = <(String, String), Map<String, Map<String, dynamic>>>{
      for (final p in db.select('SELECT id FROM profiles'))
        for (final c in sets)
          (p['id'] as String, c): syncState(
            p['id'] as String,
            c,
            since: since,
            notBy: all ? null : to,
          ),
    };
    bool Function(Row) of(String coll, String col) =>
        (r) =>
            all ||
            (state[(r['profile_id'], coll)]?.containsKey(r[col]) ?? false);
    final lists = {
      for (final e in state.entries)
        if (e.key.$2 == 'lists') ...e.value.keys,
    };
    final plays = rows(
      'SELECT profile_id, track_id, artist, at, listened, skipped FROM plays '
      'WHERE rev > $since',
    );
    // El modo invitado no se comparte con otros equipos (plan 2 · 09.31).
    final guests = {
      for (final r in db.select(
        "SELECT profile_id FROM kv WHERE key = 'guest' AND value = '1'",
      ))
        r['profile_id'] as String,
    };
    final snap = <String, dynamic>{
      'v': 1,
      'profiles': rows('SELECT id, name, color, pos FROM profiles'),
      'tracks': rows('SELECT * FROM tracks WHERE rev > $since'),
      'favorites': rows('SELECT * FROM favorites', of('favorites', 'track_id')),
      'history': all || plays.isNotEmpty
          ? rows('SELECT * FROM history')
          : const <Map<String, Object?>>[],
      'plays': plays,
      'playlists': rows('SELECT * FROM playlists', of('lists', 'id')),
      'playlist_items': rows(
        'SELECT * FROM playlist_items',
        (r) => all || lists.contains(r['playlist_id']),
      ),
      'track_styles': rows(
        'SELECT * FROM track_styles',
        of('styles', 'track_id'),
      ),
      'podcast_subs': rows('SELECT * FROM podcast_subs', of('pods', 'feed')),
      'podcast_progress': rows(
        'SELECT * FROM podcast_progress WHERE rev > $since',
      ),
      'skins': rows(
        'SELECT * FROM skins WHERE profile_id IS NOT NULL',
        of('skins', 'id'),
      ),
      'kv': [
        ...rows(
          "SELECT * FROM kv WHERE profile_id <> '' AND "
          "(key LIKE 'sync:mod:%' OR key IN ('follow', 'radios', 'searches'))",
        ),
        for (final e in state.entries)
          if (all || e.value.isNotEmpty)
            {
              'profile_id': e.key.$1,
              'key': 'sync:${e.key.$2}',
              'value': jsonEncode(e.value),
            },
      ],
    };
    if (guests.isEmpty) return snap;
    return {
      for (final e in snap.entries)
        e.key: e.value is List
            ? [
                for (final r in e.value as List)
                  if (!guests.contains(
                    (r as Map)['profile_id'] ??
                        (e.key == 'profiles' ? r['id'] : null),
                  ))
                    r,
              ]
            : e.value,
    };
  });

  /// Junta los datos de otro equipo ([r], de [syncSnapshot]) con los de
  /// este. Los perfiles se emparejan por nombre ("Yo" con "Yo"); los que
  /// no existen aquí se crean. Devuelve cuántas cosas cambiaron.
  int syncMerge(Map<String, dynamic> r) => tx(() {
    var n = 0;
    List<Map<String, dynamic>> list(String k) => [
      for (final e in (r[k] as List? ?? const []))
        (e as Map).cast<String, dynamic>(),
    ];

    // Perfiles: remoto → local.
    final local = {
      for (final p in db.select('SELECT id, name FROM profiles'))
        p['id'] as String: (p['name'] as String).trim().toLowerCase(),
    };
    final map = <String, String>{};
    for (final p in list('profiles')) {
      final rid = p['id'] as String;
      final name = '${p['name']}'.trim().toLowerCase();
      if (local.containsKey(rid)) {
        map[rid] = rid;
        continue;
      }
      final byName = local.entries.where((e) => e.value == name);
      if (byName.isNotEmpty) {
        map[rid] = byName.first.key;
        continue;
      }
      db.execute('INSERT INTO profiles(id, name, color, pos) VALUES(?,?,?,?)', [
        rid,
        p['name'],
        p['color'],
        (p['pos'] as num?)?.toInt() ?? 99,
      ]);
      local[rid] = name;
      map[rid] = rid;
      n++;
    }

    for (final t in list('tracks')) {
      db.execute('INSERT OR IGNORE INTO tracks(id, json) VALUES(?,?)', [
        t['id'],
        t['json'],
      ]);
    }

    // Valores por perfil del otro equipo.
    final kv = <String, Map<String, String>>{};
    for (final e in list('kv')) {
      kv.putIfAbsent(e['profile_id'] as String, () => {})[e['key'] as String] =
          e['value'] as String;
    }
    List<Map<String, dynamic>> of(String table, String rpid) => [
      for (final e in list(table))
        if (rpid == '*' || e['profile_id'] == rpid) e,
    ];

    for (final MapEntry(key: rpid, value: pid) in map.entries) {
      final rkv = kv[rpid] ?? const {};

      // --- Conjuntos con fecha ---
      for (final coll in sets) {
        final mine = syncState(pid, coll);
        if (!_tracking(pid, coll)) {
          final h = syncHashes(pid, coll);
          for (final e in h.entries) {
            mine[e.key] = {'t': 1, 'h': e.value};
          }
        }
        final raw = rkv['sync:$coll'];
        final theirs = <String, Map<String, dynamic>>{
          if (raw != null)
            for (final e in (jsonDecode(raw) as Map).entries)
              '${e.key}': (e.value as Map).cast<String, dynamic>(),
        };
        final wins = <String>{}; // ids donde gana el otro equipo
        for (final e in theirs.entries) {
          final m = mine[e.key];
          if (m == null || newer(e.value, m)) {
            if (m == null || m['h'] != e.value['h']) wins.add(e.key);
            mine[e.key] = e.value;
          }
        }
        if (wins.isEmpty) {
          _saveState(pid, coll, mine);
          continue;
        }
        n += wins.length;
        _apply(coll, pid, rpid, wins, mine, of, rkv);
        _saveState(pid, coll, mine);
      }

      // --- Valores enteros: gana el más nuevo ---
      for (final key in whole) {
        final rt = int.tryParse(rkv['sync:mod:$key'] ?? '') ?? 0;
        final lt = int.tryParse(get(pid, 'sync:mod:$key') ?? '') ?? 0;
        if (rt > lt && rkv[key] != null) {
          set(pid, key, rkv[key]);
          set(pid, 'sync:mod:$key', '$rt');
          n++;
        }
      }

      // --- Reproducciones: se suman ---
      for (final p in of('plays', rpid)) {
        final ex = db.select(
          'SELECT id, listened FROM plays WHERE profile_id = ? AND '
          'track_id = ? AND at = ?',
          [pid, p['track_id'], p['at']],
        );
        if (ex.isEmpty) {
          db.execute(
            'INSERT INTO plays(profile_id, track_id, artist, at, listened, '
            'skipped) VALUES(?,?,?,?,?,?)',
            [
              pid,
              p['track_id'],
              p['artist'],
              p['at'],
              p['listened'],
              p['skipped'],
            ],
          );
          n++;
        } else if ((p['listened'] as int) > (ex.first['listened'] as int)) {
          db.execute('UPDATE plays SET listened = ? WHERE id = ?', [
            p['listened'],
            ex.first['id'],
          ]);
        }
      }

      // --- Historial reciente: lo de los dos, por última escucha ---
      final mineH = [
        for (final h in db.select(
          'SELECT track_id FROM history WHERE profile_id = ? ORDER BY pos',
          [pid],
        ))
          h['track_id'] as String,
      ];
      final theirH = [
        for (final h in of(
          'history',
          rpid,
        )..sort((a, b) => (a['pos'] as int).compareTo(b['pos'] as int)))
          h['track_id'] as String,
      ];
      final missing = theirH.where((id) => !mineH.contains(id)).toList();
      if (missing.isNotEmpty) {
        final last = {
          for (final x in db.select(
            'SELECT track_id, max(at) a FROM plays WHERE profile_id = ? '
            'GROUP BY track_id',
            [pid],
          ))
            x['track_id'] as String: x['a'] as int,
        };
        final all = [...mineH, ...missing];
        final idx = {for (final (i, id) in all.indexed) id: i};
        all.sort((a, b) {
          final c = (last[b] ?? 0).compareTo(last[a] ?? 0);
          return c != 0 ? c : idx[a]!.compareTo(idx[b]!);
        });
        final cap = mineH.length > theirH.length ? mineH.length : theirH.length;
        db.execute('DELETE FROM history WHERE profile_id = ?', [pid]);
        for (final (i, id) in all.take(cap < 50 ? 50 : cap).indexed) {
          db.execute(
            'INSERT OR IGNORE INTO history(profile_id, track_id, pos) '
            'VALUES(?,?,?)',
            [pid, id, i],
          );
        }
        n += missing.length;
      }

      // --- Progreso de podcasts: el más avanzado ---
      for (final p in of('podcast_progress', rpid)) {
        db.execute(
          'INSERT INTO podcast_progress(profile_id, episode_id, position, '
          'played) VALUES(?,?,?,?) ON CONFLICT(profile_id, episode_id) DO '
          'UPDATE SET position = max(position, excluded.position), '
          'played = max(played, excluded.played)',
          [pid, p['episode_id'], p['position'], p['played']],
        );
      }
    }
    return n;
  });

  /// Aplica en este equipo los elementos de [coll] donde ganó el otro.
  void _apply(
    String coll,
    String pid,
    String rpid,
    Set<String> wins,
    Map<String, Map<String, dynamic>> state,
    List<Map<String, dynamic>> Function(String table, String rpid) of,
    Map<String, String> rkv,
  ) {
    bool alive(String id) => state[id]?['h'] != null;
    switch (coll) {
      case 'favorites':
        final cur = [
          for (final f in db.select(
            'SELECT track_id FROM favorites WHERE profile_id = ? ORDER BY pos',
            [pid],
          ))
            f['track_id'] as String,
        ];
        final rem = of('favorites', rpid)
          ..sort((a, b) => (a['pos'] as int).compareTo(b['pos'] as int));
        final ids = [
          ...cur.where((id) => !wins.contains(id) || alive(id)),
          for (final f in rem)
            if (wins.contains(f['track_id']) &&
                alive(f['track_id'] as String) &&
                !cur.contains(f['track_id']))
              f['track_id'] as String,
        ];
        // Lo agregado más reciente va primero, como al tocar el corazón.
        final pos = {for (final (i, id) in ids.indexed) id: i};
        int t(String id) => (state[id]?['t'] as num?)?.toInt() ?? 1;
        ids.sort((a, b) {
          final c = t(b).compareTo(t(a));
          return c != 0 ? c : pos[a]!.compareTo(pos[b]!);
        });
        db.execute('DELETE FROM favorites WHERE profile_id = ?', [pid]);
        for (final (i, id) in ids.indexed) {
          db.execute(
            'INSERT OR IGNORE INTO favorites(profile_id, track_id, pos) '
            'VALUES(?,?,?)',
            [pid, id, i],
          );
        }
      case 'lists':
        final rem = {for (final l in of('playlists', rpid)) l['id']: l};
        final items = <Object?, List<Map<String, dynamic>>>{};
        for (final it in of('playlist_items', '*')) {
          items.putIfAbsent(it['playlist_id'], () => []).add(it);
        }
        final next =
            (db.select(
                  'SELECT coalesce(max(pos), -1) m FROM playlists '
                  'WHERE profile_id = ?',
                  [pid],
                ).first['m']
                as int) +
            1;
        var p = next;
        for (final id in wins) {
          final old = db.select('SELECT pos FROM playlists WHERE id = ?', [id]);
          db.execute('DELETE FROM playlist_items WHERE playlist_id = ?', [id]);
          db.execute('DELETE FROM playlists WHERE id = ?', [id]);
          final l = rem[id];
          if (l == null || !alive(id)) continue;
          db.execute(
            'INSERT INTO playlists(id, profile_id, name, src, pos, '
            'description, pinned) VALUES(?,?,?,?,?,?,?)',
            [
              id,
              pid,
              l['name'],
              l['src'],
              old.isEmpty ? p++ : old.first['pos'],
              l['description'],
              l['pinned'] ?? 0,
            ],
          );
          for (final it in items[id] ?? const <Map<String, dynamic>>[]) {
            db.execute(
              'INSERT OR IGNORE INTO playlist_items(playlist_id, pos, '
              'track_id, added) VALUES(?,?,?,?)',
              [id, it['pos'], it['track_id'], it['added'] ?? 0],
            );
          }
        }
      case 'styles':
        for (final id in wins) {
          final h = state[id]?['h'];
          if (h == null) {
            db.execute(
              'DELETE FROM track_styles WHERE profile_id = ? AND track_id = ?',
              [pid, id],
            );
          } else {
            db.execute(
              'INSERT INTO track_styles(profile_id, track_id, style) '
              'VALUES(?,?,?) ON CONFLICT(profile_id, track_id) '
              'DO UPDATE SET style = excluded.style',
              [pid, id, h],
            );
          }
        }
      case 'pods':
        final rem = {for (final s in of('podcast_subs', rpid)) s['feed']: s};
        for (final id in wins) {
          db.execute(
            'DELETE FROM podcast_subs WHERE profile_id = ? AND feed = ?',
            [pid, id],
          );
          final s = rem[id];
          if (s == null || !alive(id)) continue;
          db.execute(
            'INSERT OR IGNORE INTO podcast_subs(profile_id, feed, json, pos) '
            'VALUES(?,?,?,?)',
            [pid, id, s['json'], s['pos']],
          );
        }
      case 'follow':
        final cur = [
          for (final a in (getJson(pid, 'follow') as List? ?? const [])) '$a',
        ];
        final theirs = [
          for (final a
              in (jsonDecode(rkv['follow'] ?? '[]') as List? ?? const []))
            '$a',
        ];
        final out = [
          for (final a in theirs)
            if (wins.contains(a) && alive(a) && !cur.contains(a)) a,
          ...cur.where((a) => !wins.contains(a) || alive(a)),
        ];
        set(pid, 'follow', jsonEncode(out));
      case 'skins':
        final rem = {for (final s in of('skins', rpid)) s['id']: s};
        for (final id in wins) {
          final s = rem[id];
          if (s == null || !alive(id)) {
            db.execute('DELETE FROM skins WHERE id = ?', [id]);
            continue;
          }
          db.execute(
            'INSERT INTO skins(id, name, spec, profile_id, created) '
            'VALUES(?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET '
            'name = excluded.name, spec = excluded.spec',
            [id, s['name'], s['spec'], pid, s['created']],
          );
        }
    }
  }
}
