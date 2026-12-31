import 'dart:convert';
import 'dart:math' as math;

import 'package:sqlite3/common.dart';

import 'db_open_stub.dart'
    if (dart.library.io) 'db_open_native.dart'
    if (dart.library.js_interop) 'db_open_web.dart'
    as platform;
import 'diag.dart';
import 'sync_merge.dart';
import 'library.dart' show Profile;
import 'models.dart';

/// Base de datos local (SQLite) de la biblioteca: perfiles, canciones,
/// favoritos, historial, listas, reproducciones, podcasts y descargas.
///
/// La API es síncrona (sqlite3 corre en el mismo hilo y cada operación
/// tarda microsegundos), así la UI sigue trabajando con listas en memoria
/// y cada cambio queda guardado al instante dentro de una transacción.
class LibraryDb {
  /// [upTo]: solo para pruebas de migración (esquemas viejos).
  LibraryDb(this.db, {int upTo = schemaVersion}) {
    db.execute('PRAGMA foreign_keys = ON');
    // Plan 2 · 06.38: WAL = leer mientras se escribe y menos esperas a disco.
    // En memoria o en la web (IndexedDB) SQLite lo ignora y sigue igual.
    try {
      db.execute('PRAGMA journal_mode = WAL');
      db.execute('PRAGMA synchronous = NORMAL');
    } catch (_) {}
    _migrate(upTo);
  }

  /// Base en memoria (pruebas o cuando el equipo no permite archivo).
  factory LibraryDb.memory() => LibraryDb(platform.openMemory());

  final CommonDatabase db;

  /// Versión del esquema. Cada cambio suma un paso en [_steps].
  static const schemaVersion = 7;

  /// Abre la base del equipo. Si el archivo está dañado lo aparta y crea
  /// uno nuevo (los datos se vuelven a importar de la copia anterior).
  static Future<LibraryDb> open() async {
    try {
      return LibraryDb(await platform.openFile('sonora.db'));
    } catch (e) {
      Diag.log('base: no se pudo abrir el archivo ($e); se usa memoria');
      return LibraryDb.memory();
    }
  }

  /// Perfil que escuchó música por última vez en este equipo.
  String? lastListener() {
    final r = db.select(
      'SELECT profile_id FROM plays ORDER BY at DESC, id DESC LIMIT 1',
    );
    return r.isEmpty ? null : r.first['profile_id'] as String;
  }

  static final List<List<String>> _steps = [
    // v1: esquema inicial.
    [
      '''CREATE TABLE IF NOT EXISTS tracks(
        id TEXT PRIMARY KEY, json TEXT NOT NULL)''',
      '''CREATE TABLE IF NOT EXISTS profiles(
        id TEXT PRIMARY KEY, name TEXT NOT NULL, color INTEGER NOT NULL,
        pin TEXT, pos INTEGER NOT NULL DEFAULT 0)''',
      '''CREATE TABLE IF NOT EXISTS favorites(
        profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        track_id TEXT NOT NULL REFERENCES tracks(id),
        pos INTEGER NOT NULL,
        PRIMARY KEY(profile_id, track_id))''',
      '''CREATE TABLE IF NOT EXISTS history(
        profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        track_id TEXT NOT NULL REFERENCES tracks(id),
        pos INTEGER NOT NULL,
        PRIMARY KEY(profile_id, track_id))''',
      '''CREATE TABLE IF NOT EXISTS plays(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        track_id TEXT NOT NULL REFERENCES tracks(id),
        artist TEXT NOT NULL,
        at INTEGER NOT NULL,
        listened INTEGER NOT NULL DEFAULT 0,
        skipped INTEGER NOT NULL DEFAULT 0)''',
      'CREATE INDEX IF NOT EXISTS plays_profile_at ON plays(profile_id, at)',
      '''CREATE INDEX IF NOT EXISTS plays_profile_artist
        ON plays(profile_id, artist)''',
      '''CREATE TABLE IF NOT EXISTS playlists(
        id TEXT PRIMARY KEY,
        profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        name TEXT NOT NULL, src TEXT, pos INTEGER NOT NULL)''',
      '''CREATE TABLE IF NOT EXISTS playlist_items(
        playlist_id TEXT NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
        pos INTEGER NOT NULL,
        track_id TEXT NOT NULL REFERENCES tracks(id),
        PRIMARY KEY(playlist_id, pos))''',
      '''CREATE TABLE IF NOT EXISTS kv(
        profile_id TEXT NOT NULL, key TEXT NOT NULL, value TEXT NOT NULL,
        PRIMARY KEY(profile_id, key))''',
      '''CREATE TABLE IF NOT EXISTS podcast_subs(
        profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        feed TEXT NOT NULL, json TEXT NOT NULL, pos INTEGER NOT NULL,
        PRIMARY KEY(profile_id, feed))''',
      '''CREATE TABLE IF NOT EXISTS podcast_progress(
        profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        episode_id TEXT NOT NULL, position INTEGER NOT NULL DEFAULT 0,
        played INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY(profile_id, episode_id))''',
      '''CREATE TABLE IF NOT EXISTS source_stats(
        source TEXT PRIMARY KEY, ok INTEGER NOT NULL DEFAULT 0,
        fail INTEGER NOT NULL DEFAULT 0, ms INTEGER NOT NULL DEFAULT 0,
        updated INTEGER NOT NULL DEFAULT 0)''',
    ],
    // v2: metadatos de descargas.
    [
      '''CREATE TABLE IF NOT EXISTS downloads(
        track_id TEXT PRIMARY KEY REFERENCES tracks(id),
        path TEXT NOT NULL, size INTEGER NOT NULL DEFAULT 0,
        quality TEXT, at INTEGER NOT NULL)''',
    ],
    // v3: listas con descripción, fijadas y fecha de agregado; estilos.
    [
      'ALTER TABLE playlists ADD COLUMN description TEXT',
      'ALTER TABLE playlists ADD COLUMN pinned INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE playlist_items ADD COLUMN added INTEGER NOT NULL DEFAULT 0',
      '''CREATE TABLE IF NOT EXISTS track_styles(
        profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        track_id TEXT NOT NULL, style TEXT NOT NULL,
        PRIMARY KEY(profile_id, track_id))''',
    ],
    // v4 (plan 2 · 06.21–06.24): ajustes por perfil, estilos propios y
    // caché de páginas con vencimiento.
    [
      '''CREATE TABLE IF NOT EXISTS profile_settings(
        profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        key TEXT NOT NULL, value TEXT NOT NULL,
        PRIMARY KEY(profile_id, key))''',
      '''CREATE TABLE IF NOT EXISTS skins(
        id TEXT PRIMARY KEY, name TEXT NOT NULL, spec TEXT NOT NULL,
        profile_id TEXT REFERENCES profiles(id) ON DELETE CASCADE,
        created INTEGER NOT NULL)''',
      '''CREATE TABLE IF NOT EXISTS cache(
        key TEXT PRIMARY KEY, json TEXT NOT NULL,
        fetched INTEGER NOT NULL, ttl INTEGER NOT NULL)''',
    ],
    // v5 (plan 2 · 01.53, 01.55, 06.27, 06.28, 06.34): calificaciones,
    // ocultos y vista de escuchas por día.
    [
      '''CREATE TABLE IF NOT EXISTS ratings(
        profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        track_id TEXT NOT NULL, rating INTEGER NOT NULL, at INTEGER NOT NULL,
        PRIMARY KEY(profile_id, track_id))''',
      '''CREATE TABLE IF NOT EXISTS blocked(
        profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        kind TEXT NOT NULL, value TEXT NOT NULL, label TEXT,
        at INTEGER NOT NULL,
        PRIMARY KEY(profile_id, kind, value))''',
      '''CREATE VIEW IF NOT EXISTS plays_by_day AS
        SELECT profile_id, date(at / 1000, 'unixepoch', 'localtime') AS day,
          COUNT(*) AS plays, SUM(listened) AS seconds, SUM(skipped) AS skips
        FROM plays GROUP BY profile_id, day''',
    ],
    // v6 (plan 2 · 05.26, 06.26): grafo de co-escucha, qué canción suele
    // seguir a cuál, con peso que se desvanece en ~30 días.
    [
      '''CREATE TABLE IF NOT EXISTS co_plays(
        profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        a TEXT NOT NULL, b TEXT NOT NULL, w REAL NOT NULL,
        updated INTEGER NOT NULL,
        PRIMARY KEY(profile_id, a, b))''',
      'CREATE INDEX IF NOT EXISTS co_plays_a ON co_plays(profile_id, a)',
    ],
    // v7 (plan 2 · 05.36, 05.48, 06.31, 06.32): versión por elemento para
    // enviar solo lo que cambió, y cola de envíos pendientes. Los números
    // de versión los ponen los disparadores: ningún guardado los olvida.
    [
      'ALTER TABLE plays ADD COLUMN rev INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE tracks ADD COLUMN rev INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE podcast_progress ADD COLUMN rev INTEGER NOT NULL DEFAULT 0',
      '''CREATE TABLE IF NOT EXISTS sync_meta(
        id INTEGER PRIMARY KEY CHECK(id = 1),
        rev INTEGER NOT NULL, epoch TEXT NOT NULL)''',
      'INSERT OR IGNORE INTO sync_meta VALUES(1, 0, hex(randomblob(8)))',
      '''CREATE TABLE IF NOT EXISTS sync_items(
        profile_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        coll TEXT NOT NULL, item TEXT NOT NULL,
        t INTEGER NOT NULL, h TEXT,
        updated_by TEXT NOT NULL DEFAULT '', rev INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY(profile_id, coll, item))''',
      ..._kvToItems,
      '''CREATE TABLE IF NOT EXISTS outbox(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        coll TEXT NOT NULL, payload TEXT NOT NULL,
        tries INTEGER NOT NULL DEFAULT 0, next INTEGER NOT NULL DEFAULT 0,
        created INTEGER NOT NULL, UNIQUE(coll, payload))''',
      'CREATE INDEX IF NOT EXISTS plays_rev ON plays(rev)',
      'CREATE INDEX IF NOT EXISTS tracks_rev ON tracks(rev)',
      'CREATE INDEX IF NOT EXISTS sync_items_rev ON sync_items(rev)',
      for (final (table, cols) in const [
        ('plays', ['listened', 'skipped']),
        ('tracks', ['json']),
        ('podcast_progress', ['position', 'played']),
        ('sync_items', ['t', 'h', 'updated_by']),
      ]) ...[
        'CREATE TRIGGER IF NOT EXISTS ${table}_new AFTER INSERT ON $table '
            'BEGIN $_bump UPDATE $table SET rev = (SELECT rev FROM sync_meta) '
            'WHERE rowid = NEW.rowid; END',
        'CREATE TRIGGER IF NOT EXISTS ${table}_mod AFTER UPDATE OF '
            '${cols.join(', ')} ON $table WHEN '
            '${[for (final c in cols) 'OLD.$c IS NOT NEW.$c'].join(' OR ')} '
            'BEGIN $_bump UPDATE $table SET rev = (SELECT rev FROM sync_meta) '
            'WHERE rowid = NEW.rowid; END',
      ],
    ],
  ];

  static const _bump = 'UPDATE sync_meta SET rev = rev + 1;';

  /// Hasta v1.52 las fechas de sincronización eran un JSON por colección en
  /// kv. También sirve para restaurar un respaldo viejo.
  static const _kvToItems = [
    '''INSERT OR REPLACE INTO sync_items(profile_id, coll, item, t, h)
      SELECT k.profile_id, substr(k.key, 6), e.key,
        json_extract(e.value, '\$.t'), json_extract(e.value, '\$.h')
      FROM kv k, json_each(k.value) e
      WHERE k.key IN ('sync:favorites', 'sync:lists', 'sync:styles',
        'sync:pods', 'sync:follow') AND json_valid(k.value)
        AND k.profile_id IN (SELECT id FROM profiles)''',
    '''INSERT OR REPLACE INTO kv(profile_id, key, value)
      SELECT profile_id, 'syncv:' || substr(key, 6), '1' FROM kv
      WHERE key IN ('sync:favorites', 'sync:lists', 'sync:styles',
        'sync:pods', 'sync:follow')''',
    '''DELETE FROM kv WHERE key IN ('sync:favorites', 'sync:lists',
      'sync:styles', 'sync:pods', 'sync:follow')''',
  ];

  /// Identificador de este equipo (quién hizo cada cambio).
  String deviceId = '';

  /// Diferencia con el reloj de los otros equipos vinculados, en ms
  /// (plan 2 · 05.57). Una TV con la hora corrida guarda bien las fechas.
  int clockOffset = 0;
  int now() => DateTime.now().millisecondsSinceEpoch + clockOffset;

  /// Número del último cambio y seña de esta base: si se restaura un
  /// respaldo la seña cambia y los otros equipos vuelven a pedir todo.
  ({int rev, String epoch}) get syncMeta {
    final r = db.select('SELECT rev, epoch FROM sync_meta').first;
    return (rev: r['rev'] as int, epoch: r['epoch'] as String);
  }

  int get userVersion =>
      db.select('PRAGMA user_version').first.values.first as int;

  void _migrate(int to) {
    final from = userVersion;
    if (from >= to) return;
    tx(() {
      for (var v = from; v < to; v++) {
        for (final sql in _steps[v]) {
          db.execute(sql);
        }
      }
      db.execute('PRAGMA user_version = $to');
    });
    Diag.log('base: esquema $from → $to');
  }

  /// Aviso de que cambió algo que se sincroniza con otros equipos.
  void Function()? onChange;

  /// Guarda con [write] y registra qué cambió en [coll] (sincronización).
  void _tracked(String pid, String coll, void Function() write) => tx(() {
    final before = syncHashes(pid, coll);
    write();
    syncTrack(pid, coll, before, syncHashes(pid, coll));
  });

  /// Ejecuta [f] en una transacción: todo o nada.
  T tx<T>(T Function() f) {
    if (!db.autocommit) return f();
    db.execute('BEGIN IMMEDIATE');
    try {
      final r = f();
      db.execute('COMMIT');
      return r;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// "ok" si la base está sana.
  String integrity() =>
      db.select('PRAGMA quick_check').first.values.first as String;

  // --- Canciones (una fila por canción, compartida por todas las tablas) ---

  void putTrack(Track t) => db.execute(
    'INSERT INTO tracks(id, json) VALUES(?, ?) '
    'ON CONFLICT(id) DO UPDATE SET json = excluded.json '
    'WHERE json <> excluded.json',
    [t.id, jsonEncode(t.toJson())],
  );

  static Track _track(Row r) =>
      Track.fromJson(jsonDecode(r['json'] as String) as Map<String, dynamic>);

  List<Track> _trackList(String table, String pid) => [
    for (final r in db.select(
      'SELECT t.json FROM $table x JOIN tracks t ON t.id = x.track_id '
      'WHERE x.profile_id = ? ORDER BY x.pos',
      [pid],
    ))
      _track(r),
  ];

  void _setTrackList(String table, String pid, List<Track> list) => tx(() {
    db.execute('DELETE FROM $table WHERE profile_id = ?', [pid]);
    final st = db.prepare(
      'INSERT OR IGNORE INTO $table(profile_id, track_id, pos) VALUES(?,?,?)',
    );
    try {
      for (var i = 0; i < list.length; i++) {
        putTrack(list[i]);
        st.execute([pid, list[i].id, i]);
      }
    } finally {
      st.close();
    }
  });

  // --- Perfiles ---

  List<Profile> profiles() => [
    for (final r in db.select('SELECT * FROM profiles ORDER BY pos'))
      Profile(
        r['id'] as String,
        r['name'] as String,
        r['color'] as int,
        r['pin'] as String?,
      ),
  ];

  void saveProfiles(List<Profile> list) => tx(() {
    for (var i = 0; i < list.length; i++) {
      final p = list[i];
      db.execute(
        'INSERT INTO profiles(id, name, color, pin, pos) VALUES(?,?,?,?,?) '
        'ON CONFLICT(id) DO UPDATE SET name = excluded.name, '
        'color = excluded.color, pin = excluded.pin, pos = excluded.pos',
        [p.id, p.name, p.color, p.pinHash, i],
      );
    }
  });

  /// Borra el perfil y, en cascada, todo lo suyo.
  void deleteProfile(String pid) => tx(() {
    db.execute('DELETE FROM profiles WHERE id = ?', [pid]);
    db.execute('DELETE FROM kv WHERE profile_id = ?', [pid]);
  });

  /// Borra lo del perfil (favoritos, historial, listas, estadísticas,
  /// podcasts y radios) sin borrar el perfil.
  void clearProfile(String pid) => tx(() {
    for (final t in [
      'favorites',
      'history',
      'plays',
      'playlists',
      'kv',
      'podcast_subs',
      'podcast_progress',
      'track_styles',
      'sync_items',
    ]) {
      db.execute('DELETE FROM $t WHERE profile_id = ?', [pid]);
    }
  });

  // --- Favoritos e historial ---

  List<Track> favorites(String pid) => _trackList('favorites', pid);
  void setFavorites(String pid, List<Track> l) =>
      _tracked(pid, 'favorites', () => _setTrackList('favorites', pid, l));

  List<Track> history(String pid) => _trackList('history', pid);
  void setHistory(String pid, List<Track> l) {
    _setTrackList('history', pid, l);
    onChange?.call();
  }

  // --- Reproducciones (historial ilimitado) ---

  /// Registra una reproducción y devuelve su id.
  int addPlay(String pid, Track t, {DateTime? at}) {
    return tx(() {
      putTrack(t);
      db.execute(
        'INSERT INTO plays(profile_id, track_id, artist, at) VALUES(?,?,?,?)',
        [pid, t.id, t.artist, at?.millisecondsSinceEpoch ?? now()],
      );
      final id = db.lastInsertRowId;
      onChange?.call();
      return id;
    });
  }

  void addListened(int playId, int sec) => db.execute(
    'UPDATE plays SET listened = listened + ? WHERE id = ?',
    [sec, playId],
  );

  void markSkipped(int playId) =>
      db.execute('UPDATE plays SET skipped = 1 WHERE id = ?', [playId]);

  int playCount(String pid) =>
      db.select('SELECT count(*) n FROM plays WHERE profile_id = ?', [
            pid,
          ]).first['n']
          as int;

  Map<String, int> _group(String sql, List<Object?> args) => {
    for (final r in db.select(sql, args)) '${r['k']}': (r['n'] as num).toInt(),
  };

  /// Reproducciones por artista.
  Map<String, int> playsByArtist(String pid) => _group(
    'SELECT artist k, count(*) n FROM plays WHERE profile_id = ? '
    'GROUP BY artist',
    [pid],
  );

  static const _local = "datetime(at / 1000, 'unixepoch', 'localtime')";

  /// Reproducciones por mes ("2026-12").
  Map<String, int> playsByMonth(String pid) => _group(
    "SELECT strftime('%Y-%m', $_local) k, count(*) n FROM plays "
    'WHERE profile_id = ? GROUP BY k',
    [pid],
  );

  /// Segundos escuchados por año.
  Map<String, int> listenedByYear(String pid) => _group(
    "SELECT strftime('%Y', $_local) k, sum(listened) n FROM plays "
    'WHERE profile_id = ? GROUP BY k',
    [pid],
  );

  /// Reproducciones por artista de cada año.
  Map<String, Map<String, int>> artistsByYear(String pid) {
    final out = <String, Map<String, int>>{};
    for (final r in db.select(
      "SELECT strftime('%Y', $_local) y, artist, count(*) n FROM plays "
      'WHERE profile_id = ? GROUP BY y, artist',
      [pid],
    )) {
      out.putIfAbsent(r['y'] as String, () => {})[r['artist'] as String] =
          r['n'] as int;
    }
    return out;
  }

  int skipCount(String pid) =>
      db.select(
            'SELECT count(*) n FROM plays WHERE profile_id = ? AND skipped = 1',
            [pid],
          ).first['n']
          as int;

  /// Canciones más reproducidas (para listas inteligentes).
  List<(Track, int)> topTracks(String pid, {int limit = 50, int? sinceMs}) => [
    for (final r in db.select(
      'SELECT t.json, count(*) n FROM plays p JOIN tracks t ON t.id = p.track_id '
      'WHERE p.profile_id = ? AND p.at >= ? GROUP BY p.track_id '
      'ORDER BY n DESC LIMIT ?',
      [pid, sinceMs ?? 0, limit],
    ))
      (_track(r), r['n'] as int),
  ];

  /// Más escuchadas en una franja horaria (hora local) y tipo de día
  /// (fin de semana o no), para «Para ahora» (plan 2 · 01.21).
  List<(Track, int)> topTracksAt(
    String pid, {
    required int fromHour,
    required int toHour,
    required bool weekend,
    int? sinceMs,
    int limit = 10,
  }) => [
    for (final r in db.select(
      'SELECT t.json, count(*) n FROM plays p JOIN tracks t ON t.id = p.track_id '
      'WHERE p.profile_id = ? AND p.at >= ? AND p.skipped = 0 '
      "AND CAST(strftime('%H', p.at / 1000, 'unixepoch', 'localtime') AS INTEGER) "
      'BETWEEN ? AND ? '
      "AND (strftime('%w', p.at / 1000, 'unixepoch', 'localtime') IN ('0','6')) = ? "
      'GROUP BY p.track_id ORDER BY n DESC LIMIT ?',
      [pid, sinceMs ?? 0, fromHour, toHour, weekend ? 1 : 0, limit],
    ))
      (_track(r), r['n'] as int),
  ];

  /// Veces que se escuchó cada canción.
  Map<String, int> playsByTrack(String pid) => _group(
    'SELECT track_id k, count(*) n FROM plays WHERE profile_id = ? '
    'GROUP BY track_id',
    [pid],
  );

  /// Veces que se saltó cada canción.
  Map<String, int> skipsByTrack(String pid) => _group(
    'SELECT track_id k, count(*) n FROM plays '
    'WHERE profile_id = ? AND skipped = 1 GROUP BY track_id',
    [pid],
  );

  // --- Listas ---

  List<Playlist> playlists(String pid) {
    final out = <Playlist>[];
    for (final r in db.select(
      'SELECT * FROM playlists WHERE profile_id = ? ORDER BY pos',
      [pid],
    )) {
      final l =
          Playlist(
              r['id'] as String,
              r['name'] as String,
              [],
              r['src'] as String?,
            )
            ..description = r['description'] as String?
            ..pinned = r['pinned'] == 1;
      for (final t in db.select(
        'SELECT t.json, i.added FROM playlist_items i JOIN tracks t '
        'ON t.id = i.track_id WHERE i.playlist_id = ? ORDER BY i.pos',
        [r['id']],
      )) {
        final tr = _track(t);
        l.tracks.add(tr);
        if (t['added'] as int > 0) l.added[tr.id] = t['added'] as int;
      }
      out.add(l);
    }
    return out;
  }

  /// Guarda todas las listas del perfil en una sola transacción.
  void setPlaylists(String pid, List<Playlist> lists) =>
      _tracked(pid, 'lists', () => _setPlaylists(pid, lists));

  void _setPlaylists(String pid, List<Playlist> lists) => tx(() {
    db.execute('DELETE FROM playlists WHERE profile_id = ?', [pid]);
    final item = db.prepare(
      'INSERT INTO playlist_items(playlist_id, pos, track_id, added) '
      'VALUES(?,?,?,?)',
    );
    try {
      for (var i = 0; i < lists.length; i++) {
        final l = lists[i];
        db.execute(
          'INSERT INTO playlists(id, profile_id, name, src, pos, description, '
          'pinned) VALUES(?,?,?,?,?,?,?)',
          [l.id, pid, l.name, l.source, i, l.description, l.pinned ? 1 : 0],
        );
        for (var j = 0; j < l.tracks.length; j++) {
          putTrack(l.tracks[j]);
          item.execute([l.id, j, l.tracks[j].id, l.added[l.tracks[j].id] ?? 0]);
        }
      }
    } finally {
      item.close();
    }
  });

  // --- Clave/valor por perfil ('' = global) ---

  String? get(String pid, String key) {
    final r = db.select(
      'SELECT value FROM kv WHERE profile_id = ? AND key = ?',
      [pid, key],
    );
    return r.isEmpty ? null : r.first['value'] as String;
  }

  void set(String pid, String key, String? value) => value == null
      ? db.execute('DELETE FROM kv WHERE profile_id = ? AND key = ?', [
          pid,
          key,
        ])
      : db.execute(
          'INSERT INTO kv(profile_id, key, value) VALUES(?,?,?) '
          'ON CONFLICT(profile_id, key) DO UPDATE SET value = excluded.value',
          [pid, key, value],
        );

  /// Todas las claves de [pid] que empiezan con [prefix] (sin el prefijo).
  Map<String, String> getPrefixed(String pid, String prefix) => {
    for (final r in db.select(
      'SELECT key, value FROM kv WHERE profile_id = ? AND substr(key, 1, ?) = ?',
      [pid, prefix.length, prefix],
    ))
      (r['key'] as String).substring(prefix.length): r['value'] as String,
  };

  Object? getJson(String pid, String key) {
    final v = get(pid, key);
    return v == null ? null : jsonDecode(v);
  }

  void setJson(String pid, String key, Object? v) {
    if (key == 'follow') {
      _tracked(
        pid,
        'follow',
        () => set(pid, key, v == null ? null : jsonEncode(v)),
      );
      return;
    }
    set(pid, key, v == null ? null : jsonEncode(v));
    if (SyncDb.whole.contains(key)) syncTouch(pid, key);
  }

  // --- Podcasts ---

  List<Map<String, dynamic>> podcastSubs(String pid) => [
    for (final r in db.select(
      'SELECT json FROM podcast_subs WHERE profile_id = ? ORDER BY pos',
      [pid],
    ))
      jsonDecode(r['json'] as String) as Map<String, dynamic>,
  ];

  void setPodcastSubs(String pid, List<Map<String, dynamic>> subs) =>
      _tracked(pid, 'pods', () => _setPodcastSubs(pid, subs));

  void _setPodcastSubs(String pid, List<Map<String, dynamic>> subs) => tx(() {
    db.execute('DELETE FROM podcast_subs WHERE profile_id = ?', [pid]);
    for (var i = 0; i < subs.length; i++) {
      db.execute(
        'INSERT OR IGNORE INTO podcast_subs(profile_id, feed, json, pos) '
        'VALUES(?,?,?,?)',
        [pid, '${subs[i]['feed']}', jsonEncode(subs[i]), i],
      );
    }
  });

  (int, bool) podcastProgress(String pid, String episode) {
    final r = db.select(
      'SELECT position, played FROM podcast_progress '
      'WHERE profile_id = ? AND episode_id = ?',
      [pid, episode],
    );
    if (r.isEmpty) return (0, false);
    return (r.first['position'] as int, r.first['played'] == 1);
  }

  void setPodcastProgress(
    String pid,
    String episode,
    int sec, {
    bool? played,
  }) => db.execute(
    'INSERT INTO podcast_progress(profile_id, episode_id, position, played) '
    'VALUES(?,?,?,?) ON CONFLICT(profile_id, episode_id) DO UPDATE SET '
    'position = excluded.position, '
    'played = max(played, excluded.played)',
    [pid, episode, sec, played == true ? 1 : 0],
  );

  // --- Ajustes por perfil (06.21) ---

  /// Ajustes propios de [pid] (clave → valor JSON).
  /// Últimas escuchas con fecha (historial por día, plan 2 · 01.31).
  List<(DateTime, Track)> recentPlays(String pid, {int limit = 400}) => [
    for (final r in db.select(
      'SELECT p.at, t.json FROM plays p JOIN tracks t ON t.id = p.track_id '
      'WHERE p.profile_id = ? ORDER BY p.at DESC LIMIT ?',
      [pid, limit],
    ))
      (DateTime.fromMillisecondsSinceEpoch(r['at'] as int), _track(r)),
  ];

  // --- Grafo de co-escucha (v6) ---

  /// Vida media del peso de una transición.
  static const coHalfLifeDays = 30.0;

  static double decayed(double w, int fromMs, int toMs) {
    final days = (toMs - fromMs) / Duration.millisecondsPerDay;
    return days <= 0 ? w : w * math.pow(0.5, days / coHalfLifeDays);
  }

  /// Suma una transición a → b (escuchadas seguidas), en ambos sentidos.
  void addCoPlay(String pid, String a, String b, {DateTime? at}) {
    if (a == b) return;
    final now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    tx(() {
      for (final (x, y) in [(a, b), (b, a)]) {
        final r = db.select(
          'SELECT w, updated FROM co_plays WHERE profile_id = ? AND a = ? AND b = ?',
          [pid, x, y],
        );
        final w = r.isEmpty
            ? 0.0
            : decayed(
                (r.first['w'] as num).toDouble(),
                r.first['updated'] as int,
                now,
              );
        db.execute(
          'INSERT OR REPLACE INTO co_plays(profile_id, a, b, w, updated) '
          'VALUES(?, ?, ?, ?, ?)',
          [pid, x, y, w + 1, now],
        );
      }
    });
  }

  /// Vecinas de [ids] con su peso actual (sin las propias [ids]).
  Map<String, double> coNeighbors(
    String pid,
    List<String> ids, {
    DateTime? now,
    int limit = 60,
  }) {
    if (ids.isEmpty) return const {};
    final t = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final marks = List.filled(ids.length, '?').join(',');
    final out = <String, double>{};
    for (final r in db.select(
      'SELECT b, w, updated FROM co_plays WHERE profile_id = ? AND a IN ($marks)',
      [pid, ...ids],
    )) {
      final b = r['b'] as String;
      if (ids.contains(b)) continue;
      out[b] =
          (out[b] ?? 0) +
          decayed((r['w'] as num).toDouble(), r['updated'] as int, t);
    }
    final sorted = out.entries.toList()
      ..sort((x, y) => y.value.compareTo(x.value));
    return {for (final e in sorted.take(limit)) e.key: e.value};
  }

  // --- Calificaciones y ocultos (v5) ---

  Map<String, int> ratings(String pid) => {
    for (final r in db.select(
      'SELECT track_id, rating FROM ratings WHERE profile_id = ?',
      [pid],
    ))
      r['track_id'] as String: r['rating'] as int,
  };

  void setRating(String pid, String trackId, int rating) => rating == 0
      ? db.execute(
          'DELETE FROM ratings WHERE profile_id = ? AND track_id = ?',
          [pid, trackId],
        )
      : db.execute(
          'INSERT OR REPLACE INTO ratings(profile_id, track_id, rating, at) '
          'VALUES(?, ?, ?, ?)',
          [pid, trackId, rating, DateTime.now().millisecondsSinceEpoch],
        );

  /// Ocultos: (tipo 'track'|'artist', valor, etiqueta para mostrar).
  List<(String, String, String)> blocked(String pid) => [
    for (final r in db.select(
      'SELECT kind, value, label FROM blocked WHERE profile_id = ? '
      'ORDER BY at DESC',
      [pid],
    ))
      (
        r['kind'] as String,
        r['value'] as String,
        (r['label'] as String?) ?? r['value'] as String,
      ),
  ];

  void setBlocked(
    String pid,
    String kind,
    String value, {
    String? label,
    bool on = true,
  }) => on
      ? db.execute(
          'INSERT OR REPLACE INTO blocked(profile_id, kind, value, label, at) '
          'VALUES(?, ?, ?, ?, ?)',
          [pid, kind, value, label, DateTime.now().millisecondsSinceEpoch],
        )
      : db.execute(
          'DELETE FROM blocked WHERE profile_id = ? AND kind = ? AND value = ?',
          [pid, kind, value],
        );

  /// Escuchas por día (vista plays_by_day), más reciente primero.
  List<(String, int, int)> playsByDay(String pid, {int days = 30}) => [
    for (final r in db.select(
      'SELECT day, plays, seconds FROM plays_by_day WHERE profile_id = ? '
      'ORDER BY day DESC LIMIT ?',
      [pid, days],
    ))
      (r['day'] as String, r['plays'] as int, (r['seconds'] as int?) ?? 0),
  ];

  Map<String, String> profileSettings(String pid) => {
    for (final r in db.select(
      'SELECT key, value FROM profile_settings WHERE profile_id = ?',
      [pid],
    ))
      r['key'] as String: r['value'] as String,
  };

  void saveProfileSettings(String pid, Map<String, String> values) => tx(() {
    for (final e in values.entries) {
      db.execute(
        'INSERT OR REPLACE INTO profile_settings(profile_id, key, value) '
        'VALUES(?, ?, ?)',
        [pid, e.key, e.value],
      );
    }
  });

  // --- Caché de páginas con vencimiento (06.24) ---

  /// JSON guardado para [key] y si ya venció (se muestra igual y se
  /// refresca detrás).
  (String, bool)? cacheGet(String key) {
    final r = db.select('SELECT json, fetched, ttl FROM cache WHERE key = ?', [
      key,
    ]).firstOrNull;
    if (r == null) return null;
    final age = DateTime.now().millisecondsSinceEpoch - (r['fetched'] as int);
    return (r['json'] as String, age > (r['ttl'] as int));
  }

  void cachePut(String key, String json, Duration ttl) => db.execute(
    'INSERT OR REPLACE INTO cache(key, json, fetched, ttl) VALUES(?, ?, ?, ?)',
    [key, json, DateTime.now().millisecondsSinceEpoch, ttl.inMilliseconds],
  );

  /// Compactación periódica (plan 2 · 06.36): `PRAGMA optimize` y `VACUUM`
  /// una vez cada [every]. Devuelve true si la hizo.
  bool maintain({DateTime? now, Duration every = const Duration(days: 30)}) {
    final t = now ?? DateTime.now();
    final last = int.tryParse(get('', 'maintained') ?? '');
    if (last != null &&
        t.millisecondsSinceEpoch - last < every.inMilliseconds) {
      return false;
    }
    db.execute('PRAGMA optimize');
    db.execute('VACUUM');
    set('', 'maintained', '${t.millisecondsSinceEpoch}');
    return true;
  }

  /// Copia completa y compacta de la base en [path] (plan 2 · 06.57), para
  /// revisarla con otra herramienta si algo falla. No incluye las claves,
  /// que no viven acá.
  Future<List<int>?> exportCopy() => platform.exportBytes(db);

  /// Páginas guardadas (panel de privacidad).
  int cacheCount() =>
      db.select('SELECT count(*) n FROM cache').first['n'] as int;

  /// Borra todas las páginas guardadas.
  void cacheClear() => db.execute('DELETE FROM cache');

  /// Páginas guardadas como mucho (plan 2 · 06.39): las más viejas se van.
  static const cacheMaxRows = 3000;

  /// Borra lo vencido hace más de una semana y, si quedan demasiadas, las
  /// pedidas hace más tiempo.
  int cachePrune({int maxRows = cacheMaxRows}) {
    db.execute('DELETE FROM cache WHERE fetched + ttl < ?', [
      DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch,
    ]);
    var n = db.updatedRows;
    db.execute(
      'DELETE FROM cache WHERE key IN (SELECT key FROM cache '
      'ORDER BY fetched DESC LIMIT -1 OFFSET ?)',
      [maxRows],
    );
    n += db.updatedRows;
    return n;
  }

  // --- Fuentes de audio (para ordenar la escalera por fiabilidad) ---

  Map<String, (int, int, int)> sourceStats() => {
    for (final r in db.select('SELECT * FROM source_stats'))
      r['source'] as String: (r['ok'] as int, r['fail'] as int, r['ms'] as int),
  };

  void recordSource(String source, bool ok, int ms) => db.execute(
    'INSERT INTO source_stats(source, ok, fail, ms, updated) '
    'VALUES(?, ?, ?, ?, ?) ON CONFLICT(source) DO UPDATE SET '
    'ok = ok + excluded.ok, fail = fail + excluded.fail, '
    'ms = CASE WHEN excluded.ok = 1 THEN (ms * 3 + excluded.ms) / 4 ELSE ms END, '
    'updated = excluded.updated',
    [source, ok ? 1 : 0, ok ? 0 : 1, ms, DateTime.now().millisecondsSinceEpoch],
  );

  // --- Descargas ---

  List<(Track, String, int, String?)> downloads() => [
    for (final r in db.select(
      'SELECT t.json, d.path, d.size, d.quality FROM downloads d '
      'JOIN tracks t ON t.id = d.track_id ORDER BY d.at DESC',
    ))
      (
        _track(r),
        r['path'] as String,
        r['size'] as int,
        r['quality'] as String?,
      ),
  ];

  void putDownload(Track t, String path, int size, String? quality) => tx(() {
    putTrack(t);
    db.execute(
      'INSERT OR REPLACE INTO downloads(track_id, path, size, quality, at) '
      'VALUES(?,?,?,?,?)',
      [t.id, path, size, quality, DateTime.now().millisecondsSinceEpoch],
    );
  });

  void removeDownload(String id) =>
      db.execute('DELETE FROM downloads WHERE track_id = ?', [id]);

  // --- Estilos (género que el usuario o la app le pone a cada canción) ---

  Map<String, String> styles(String pid) => {
    for (final r in db.select(
      'SELECT track_id, style FROM track_styles WHERE profile_id = ?',
      [pid],
    ))
      r['track_id'] as String: r['style'] as String,
  };

  void setStyles(String pid, Iterable<String> trackIds, String? style) =>
      _tracked(pid, 'styles', () => _setStyles(pid, trackIds, style));

  void _setStyles(String pid, Iterable<String> trackIds, String? style) =>
      tx(() {
        for (final id in trackIds) {
          if (style == null || style.trim().isEmpty) {
            db.execute(
              'DELETE FROM track_styles WHERE profile_id = ? AND track_id = ?',
              [pid, id],
            );
          } else {
            db.execute(
              'INSERT INTO track_styles(profile_id, track_id, style) '
              'VALUES(?,?,?) ON CONFLICT(profile_id, track_id) '
              'DO UPDATE SET style = excluded.style',
              [pid, id, style.trim()],
            );
          }
        }
      });

  // --- Copia de seguridad ---

  static const _dumpTables = [
    'tracks',
    'profiles',
    'favorites',
    'history',
    'plays',
    'playlists',
    'playlist_items',
    'kv',
    'podcast_subs',
    'podcast_progress',
    'track_styles',
    'ratings',
    'blocked',
    'skins',
    'sync_items',
  ];

  /// Todas las filas, tabla por tabla (para exportar).
  Map<String, List<Map<String, Object?>>> dump() => {
    for (final t in _dumpTables)
      t: [
        for (final r in db.select('SELECT * FROM $t'))
          {for (final c in r.keys) c: r[c]},
      ],
  };

  /// Reemplaza todo por el contenido de [data] (de [dump]).
  int restore(Map<String, dynamic> data) => tx(() {
    var n = 0;
    for (final t in _dumpTables.reversed) {
      db.execute('DELETE FROM $t');
    }
    for (final t in _dumpTables) {
      for (final row in (data[t] as List? ?? const [])) {
        final m = (row as Map).cast<String, Object?>();
        final cols = m.keys.toList();
        db.execute(
          'INSERT OR REPLACE INTO $t(${cols.join(',')}) '
          'VALUES(${List.filled(cols.length, '?').join(',')})',
          [for (final c in cols) m[c]],
        );
        n++;
      }
    }
    // Respaldos de antes de v1.53, y que los otros equipos manden todo.
    for (final sql in _kvToItems) {
      db.execute(sql);
    }
    db.execute(
      "DELETE FROM kv WHERE profile_id = '' AND key LIKE 'sync:peer:%'",
    );
    db.execute(
      'UPDATE sync_meta SET rev = rev + 1, epoch = hex(randomblob(8))',
    );
    return n;
  });

  // --- Estilos propios (plan 2 · 06.22) ---

  List<OwnSkin> ownSkins(String pid) => [
    for (final r in db.select(
      'SELECT * FROM skins WHERE profile_id = ? ORDER BY created',
      [pid],
    ))
      OwnSkin.fromRow(r),
  ];

  void putOwnSkin(String pid, OwnSkin s) => _tracked(
    pid,
    'skins',
    () => db.execute(
      'INSERT INTO skins(id, name, spec, profile_id, created) '
      'VALUES(?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET '
      'name = excluded.name, spec = excluded.spec',
      [s.id, s.name, s.spec, pid, s.created],
    ),
  );

  void deleteOwnSkin(String pid, String id) => _tracked(
    pid,
    'skins',
    () => db.execute('DELETE FROM skins WHERE id = ? AND profile_id = ?', [
      id,
      pid,
    ]),
  );

  void close() => db.dispose();
}

/// Estilo guardado por el usuario: uno de los de Sonora con sus opciones.
class OwnSkin {
  const OwnSkin(this.id, this.name, this.base, this.opts, this.created);
  final String id, name;

  /// Estilo del que parte.
  final String base;
  final Map<String, dynamic> opts;
  final int created;

  String get spec => jsonEncode({'v': 1, 'base': base, 'opts': opts});

  factory OwnSkin.fromRow(Row r) {
    var m = const <String, dynamic>{};
    try {
      m = jsonDecode(r['spec'] as String) as Map<String, dynamic>;
    } catch (_) {}
    return OwnSkin(
      r['id'] as String,
      r['name'] as String,
      m['base'] as String? ?? 'original',
      (m['opts'] as Map?)?.cast<String, dynamic>() ?? {},
      r['created'] as int,
    );
  }

  OwnSkin copyWith({String? name, Map<String, dynamic>? opts}) =>
      OwnSkin(id, name ?? this.name, base, opts ?? this.opts, created);
}

/// Lista de reproducción del usuario.
class Playlist {
  Playlist(this.id, this.name, [List<Track>? tracks, this.source])
    : tracks = tracks ?? [];
  final String id;
  String name;
  final List<Track> tracks;

  /// Origen (por ejemplo "Spotify"), solo informativo.
  final String? source;

  /// Descripción opcional.
  String? description;

  /// Fijada arriba en "Tus listas".
  bool pinned = false;

  /// Cuándo se agregó cada canción (id → ms desde 1970).
  final Map<String, int> added = {};

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'src': source,
    if (description != null) 'desc': description,
    if (pinned) 'pin': true,
    'tracks': tracks.map((t) => t.toJson()).toList(),
  };
  factory Playlist.fromJson(Map<String, dynamic> j) =>
      Playlist(j['id'] as String, j['name'] as String, [
          for (final t in (j['tracks'] as List? ?? const []))
            Track.fromJson(t as Map<String, dynamic>),
        ], j['src'] as String?)
        ..description = j['desc'] as String?
        ..pinned = j['pin'] == true;
}
