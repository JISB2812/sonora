import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db.dart';
import 'ytmusic.dart';
import 'haptics.dart';
import 'models.dart';
import 'playlist_tools.dart';

export 'db.dart' show LibraryDb, OwnSkin, Playlist;

class Profile {
  Profile(this.id, this.name, this.color, [this.pinHash]);
  final String id;
  String name;
  int color;

  /// Huella del PIN (SHA-256 con el id como sal). Null = sin PIN.
  String? pinHash;

  bool get hasPin => pinHash != null;

  static String hashPin(String id, String pin) =>
      sha256.convert(utf8.encode('sonora:$id:$pin')).toString();

  bool checkPin(String pin) => pinHash == null || hashPin(id, pin) == pinHash;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'color': color,
    if (pinHash != null) 'pin': pinHash,
  };
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    j['id'] as String,
    j['name'] as String,
    (j['color'] as num).toInt(),
    j['pin'] as String?,
  );
}

const profileColors = [
  0xFFFF5A5F,
  0xFF4FC3F7,
  0xFF81C784,
  0xFFFFB74D,
  0xFFBA68C8,
  0xFFF06292,
];

/// Perfiles locales (sin cuentas ni servidor): cada uno con sus
/// favoritos, historial, listas y estadísticas guardados solo en este
/// equipo, en una base SQLite ([LibraryDb]).
class Library extends ChangeNotifier {
  static const _maxHistory = 300;

  late LibraryDb _db;

  /// Base de datos (para estadísticas y copias de seguridad).
  LibraryDb get db => _db;

  final List<Profile> profiles = [];
  Profile? current;
  final List<Track> favorites = [];
  final List<Track> history = [];
  final List<Playlist> playlists = [];

  /// true si al abrir hay que preguntar "¿Quién escucha?".
  bool get needsPick => current == null;

  /// Abre la base (o usa [db]) e importa, una sola vez, lo que versiones
  /// anteriores guardaban en SharedPreferences.
  Future<void> load({LibraryDb? db}) async {
    _db = db ?? await LibraryDb.open();
    if (_db.get('', 'migrated') == null) {
      await importLegacy(await SharedPreferences.getInstance());
    }
    profiles.addAll(_db.profiles());
    // Un invitado que quedó abierto (la app se cerró) se borra al volver.
    for (final g in [
      for (final p in profiles)
        if (_db.get(p.id, 'guest') == '1') p,
    ]) {
      if (profiles.length > 1) {
        profiles.remove(g);
        _db.deleteProfile(g.id);
      }
    }
    YtMusic.cacheGet = _db.cacheGet;
    YtMusic.cachePut = _db.cachePut;
    try {
      _db.cachePrune();
    } catch (_) {}
    if (profiles.isEmpty) {
      profiles.add(Profile(_newId(), 'Yo', profileColors[0]));
      _saveProfiles();
    }
    // Con un solo perfil se entra directo; con varios se pregunta.
    if (profiles.length == 1) _select(profiles.first);
  }

  /// Migración desde SharedPreferences (v1.0–v1.14). Se hace en una sola
  /// transacción: si algo falla no queda nada a medias y se reintenta al
  /// próximo arranque. Las claves viejas se conservan como respaldo.
  Future<void> importLegacy(SharedPreferences prefs) async {
    List<dynamic> list(String k) {
      final raw = prefs.getString(k);
      return raw == null ? const [] : jsonDecode(raw) as List;
    }

    Map<String, dynamic> map(String k) {
      final raw = prefs.getString(k);
      return raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
    }

    List<Track> tracks(String k) => [
      for (final e in list(k)) Track.fromJson(e as Map<String, dynamic>),
    ];

    final ps = [
      for (final e in list('profiles'))
        Profile.fromJson(e as Map<String, dynamic>),
    ];
    var legacyKey = (String kind, Profile p) => '$kind:${p.id}';
    if (ps.isEmpty &&
        (prefs.containsKey('favorites') || prefs.containsKey('history'))) {
      // Versión sin perfiles: todo va a un perfil "Yo".
      ps.add(Profile(_newId(), 'Yo', profileColors[0]));
      legacyKey = (kind, _) => kind;
    }
    _db.tx(() {
      _db.saveProfiles(ps);
      for (final p in ps) {
        final id = p.id;
        _db.setFavorites(id, tracks(legacyKey('favorites', p)));
        _db.setHistory(id, tracks(legacyKey('history', p)));
        _db.setPlaylists(id, [
          for (final e in list('playlists:$id'))
            Playlist.fromJson(e as Map<String, dynamic>),
        ]);
        final follow = prefs.getStringList('follow:$id');
        if (follow != null) _db.setJson(id, 'follow', follow);
        final searches = prefs.getStringList('searches:$id');
        if (searches != null) _db.setJson(id, 'searches', searches);
        final session = prefs.getString('session:$id');
        if (session != null) _db.set(id, 'session', session);
        final radios = prefs.getString('radios:$id');
        if (radios != null) _db.set(id, 'radios', radios);
        _db.setPodcastSubs(id, [
          for (final e in list('podsubs:$id')) e as Map<String, dynamic>,
        ]);
        final played = prefs.getStringList('podplayed:$id') ?? const [];
        for (final k in prefs.getKeys()) {
          if (k.startsWith('podpos:$id:')) {
            final ep = k.substring('podpos:$id:'.length);
            _db.setPodcastProgress(id, ep, prefs.getInt(k) ?? 0);
          }
        }
        for (final ep in played) {
          _db.setPodcastProgress(id, ep, 0, played: true);
        }
        // Las estadísticas viejas no tienen cada reproducción: quedan como
        // base y se suman a lo que se registre en la tabla plays.
        final m = map('metrics:$id');
        _db.setJson(id, 'base', {
          'artists': map('plays:$id'),
          'months': map('months:$id'),
          'total': prefs.getInt('total:$id') ?? 0,
          'sec': m['sec'] ?? 0,
          'skips': m['skips'] ?? 0,
          'yearSec': m['yearSec'] ?? const {},
          'yearArtists': m['yearArtists'] ?? const {},
        });
        _db.set(id, 'errors', '${m['errors'] ?? 0}');
      }
      _db.set('', 'migrated', DateTime.now().toIso8601String());
    });
  }

  String _newId() =>
      List.generate(8, (_) => Random().nextInt(16).toRadixString(16)).join();

  void _saveProfiles() => _db.saveProfiles(profiles);

  // --- Calificar y ocultar (plan 2 · 01.53 y 01.55) ---

  Map<String, int> _ratings = {};
  List<(String, String, String)> _blocked = [];

  /// 1 = me gusta, -1 = no me gusta, 0 = sin calificar.
  int ratingOf(String trackId) => _ratings[trackId] ?? 0;
  Map<String, int> get ratings => Map.unmodifiable(_ratings);

  void rate(Track t, int rating) {
    final p = current;
    if (p == null) return;
    _db.setRating(p.id, t.id, rating);
    if (rating == 0) {
      _ratings.remove(t.id);
    } else {
      _ratings[t.id] = rating;
    }
    notifyListeners();
  }

  List<(String, String, String)> get blockedItems =>
      List.unmodifiable(_blocked);

  bool isBlocked(Track t) => _blocked.any(
    (b) =>
        (b.$1 == 'track' && b.$2 == t.id) ||
        (b.$1 == 'artist' && b.$2.toLowerCase() == t.artist.toLowerCase()),
  );

  /// Oculta una canción o un artista de radios y sugerencias.
  void block(String kind, String value, {String? label, bool on = true}) {
    final p = current;
    if (p == null) return;
    _db.setBlocked(p.id, kind, value, label: label, on: on);
    _blocked = _db.blocked(p.id);
    notifyListeners();
  }

  /// Historial con fecha, agrupado por día (más reciente primero).
  List<(DateTime, List<(DateTime, Track)>)> historyByDay({int limit = 400}) {
    final p = current;
    if (p == null) return const [];
    final out = <(DateTime, List<(DateTime, Track)>)>[];
    for (final e in _db.recentPlays(p.id, limit: limit)) {
      final day = DateTime(e.$1.year, e.$1.month, e.$1.day);
      if (out.isEmpty || out.last.$1 != day) out.add((day, []));
      out.last.$2.add(e);
    }
    return out;
  }

  /// Preferencia de vista por pantalla y perfil (plan 2 · 01.36), p. ej.
  /// el orden elegido en Favoritas o en una lista.
  String? viewPref(String screen) {
    final p = current;
    return p == null ? null : _db.get(p.id, 'view:$screen');
  }

  void setViewPref(String screen, String? value) {
    final p = current;
    if (p != null) _db.set(p.id, 'view:$screen', value);
  }

  List<Track> withoutBlocked(Iterable<Track> ts) => [
    for (final t in ts)
      if (!isBlocked(t)) t,
  ];

  // --- Modo invitado (plan 2 · 09.31) ---

  bool isGuest(Profile? p) => p != null && _db.get(p.id, 'guest') == '1';
  bool get guestActive => isGuest(current);

  /// Entra como invitado: perfil temporal que se borra al cambiar de perfil
  /// (nada de lo que escuche toca el historial de la familia).
  Profile startGuest() {
    final g = addProfile('Invitado');
    _db.set(g.id, 'guest', '1');
    selectProfile(g);
    return g;
  }

  void _select(Profile p) {
    final prev = current;
    if (prev != null && prev != p && isGuest(prev)) {
      profiles.remove(prev);
      _db.deleteProfile(prev.id);
      _saveProfiles();
    }
    _flushListen();
    _playId = null;
    current = p;
    if (!isGuest(p)) _db.set('', _lastKey, p.id);
    favorites
      ..clear()
      ..addAll(_db.favorites(p.id));
    history
      ..clear()
      ..addAll(withoutRepeated(_db.history(p.id)));
    playlists
      ..clear()
      ..addAll(_db.playlists(p.id));
    _loadStats(p);
    _styles
      ..clear()
      ..addAll(_db.styles(p.id));
    _byArtist = null;
    _ratings = _db.ratings(p.id);
    _blocked = _db.blocked(p.id);
    followed
      ..clear()
      ..addAll([
        for (final e in (_db.getJson(p.id, 'follow') as List? ?? const []))
          '$e',
      ]);
  }

  /// Artistas que el perfil sigue (aparecen primero en "Tus artistas").
  final List<String> followed = [];

  bool isFollowing(String artist) => followed.contains(artist);

  void toggleFollow(String artist) {
    final p = current;
    if (p == null) return;
    Haptics.tap();
    isFollowing(artist) ? followed.remove(artist) : followed.insert(0, artist);
    _db.setJson(p.id, 'follow', followed);
    notifyListeners();
  }

  /// Vuelve a leer lo que trajo la sincronización con otro equipo, sin
  /// cortar lo que se está escuchando.
  void reloadAfterSync() {
    final id = current?.id;
    profiles
      ..clear()
      ..addAll(_db.profiles());
    final p = profiles.where((x) => x.id == id).firstOrNull;
    if (p != null) {
      current = p;
      favorites
        ..clear()
        ..addAll(_db.favorites(p.id));
      history
        ..clear()
        ..addAll(withoutRepeated(_db.history(p.id)));
      playlists
        ..clear()
        ..addAll(_db.playlists(p.id));
      _styles
        ..clear()
        ..addAll(_db.styles(p.id));
      _byArtist = null;
      followed
        ..clear()
        ..addAll([
          for (final e in (_db.getJson(p.id, 'follow') as List? ?? const []))
            '$e',
        ]);
      _loadStats(p);
    }
    notifyListeners();
  }

  /// Nombres genéricos de perfil: no identifican a una persona.
  static bool genericName(String n) =>
      const {'yo', 'perfil', 'usuario'}.contains(n.trim().toLowerCase());

  /// Perfil de este equipo que se llama [name], si existe.
  Profile? personNamed(String name) {
    final key = name.trim().toLowerCase();
    return profiles
        .where((x) => x.name.trim().toLowerCase() == key)
        .firstOrNull;
  }

  /// Perfil de la persona [name] (por nombre, sin importar mayúsculas):
  /// lo elige, o lo crea si en este equipo no existe. Así la TV pasa sola
  /// al perfil de quien la usa desde su celular. Un nombre genérico ("Yo")
  /// no cambia nada.
  void switchToPerson(String name) {
    if (genericName(name)) return;
    final key = name.trim().toLowerCase();
    if (current?.name.trim().toLowerCase() == key) return;
    selectProfile(personNamed(name) ?? addProfile(name));
  }

  static const _lastKey = 'lastProfile';

  /// Entra con el último perfil usado (celular, tablet y PC). Si tiene PIN
  /// no se saltea: queda la pantalla de selección, que lo pide.
  void resumeLast() {
    if (current != null) return;
    if (quickResume case final p?) selectProfile(p);
  }

  /// Con quién se puede entrar sin preguntar: la última persona, si no tiene
  /// PIN y nadie pidió cambiar de perfil.
  Profile? get quickResume {
    if (_leaving) return null;
    final id = _db.get('', _lastKey) ?? _db.lastListener();
    final p = profiles.where((x) => x.id == id).firstOrNull;
    return p == null || p.hasPin ? null : p;
  }

  bool _leaving = false;

  void selectProfile(Profile p) {
    _select(p);
    notifyListeners();
  }

  /// Vuelve a la pantalla de selección.
  void signOut() {
    _leaving = true;
    _flushListen();
    _playId = null;
    current = null;
    followed.clear();
    favorites.clear();
    history.clear();
    playlists.clear();
    notifyListeners();
  }

  Profile addProfile(String name) {
    final p = Profile(
      _newId(),
      name.trim().isEmpty ? 'Perfil' : name.trim(),
      profileColors[profiles.length % profileColors.length],
    );
    profiles.add(p);
    _saveProfiles();
    notifyListeners();
    return p;
  }

  void renameProfile(Profile p, String name) {
    if (name.trim().isEmpty) return;
    p.name = name.trim();
    _saveProfiles();
    notifyListeners();
  }

  /// Pone ([pin] de 4 dígitos) o quita (null) el PIN de un perfil.
  void setProfilePin(Profile p, String? pin) {
    p.pinHash = pin == null ? null : Profile.hashPin(p.id, pin);
    _saveProfiles();
    notifyListeners();
  }

  void setProfileColor(Profile p, int color) {
    p.color = color;
    _saveProfiles();
    notifyListeners();
  }

  // --- Estadísticas: base importada + tabla de reproducciones ---

  /// Reproducciones por artista (perfil actual), para "Tus artistas" y estadísticas.
  final Map<String, int> artistPlays = {};
  int totalPlays = 0;

  /// Métricas locales del perfil (nunca salen del equipo).
  int listenSec = 0, skips = 0, loadErrors = 0;
  final Map<String, int> yearSec = {};
  final Map<String, Map<String, int>> yearArtists = {};

  /// Reproducciones por mes ("2026-12" → 42), para el resumen anual.
  final Map<String, int> monthPlays = {};

  /// Fila de plays de la canción que suena y segundos aún sin guardar.
  int? _playId;
  int _unsavedSec = 0;

  static void _addAll(Map<String, int> to, Map<String, int> from) {
    from.forEach((k, v) => to[k] = (to[k] ?? 0) + v);
  }

  static Map<String, int> _ints(Object? m) => {
    for (final e in ((m as Map?) ?? const {}).entries)
      '${e.key}': (e.value as num).toInt(),
  };

  void _loadStats(Profile p) {
    final base = (_db.getJson(p.id, 'base') as Map?) ?? const {};
    artistPlays
      ..clear()
      ..addAll(_ints(base['artists']));
    _addAll(artistPlays, _db.playsByArtist(p.id));
    monthPlays
      ..clear()
      ..addAll(_ints(base['months']));
    _addAll(monthPlays, _db.playsByMonth(p.id));
    totalPlays = ((base['total'] as num?)?.toInt() ?? 0) + _db.playCount(p.id);
    yearSec
      ..clear()
      ..addAll(_ints(base['yearSec']));
    final dbSec = _db.listenedByYear(p.id);
    _addAll(yearSec, dbSec);
    listenSec = ((base['sec'] as num?)?.toInt() ?? 0);
    for (final v in dbSec.values) {
      listenSec += v;
    }
    skips = ((base['skips'] as num?)?.toInt() ?? 0) + _db.skipCount(p.id);
    loadErrors = int.tryParse(_db.get(p.id, 'errors') ?? '') ?? 0;
    yearArtists.clear();
    for (final e in ((base['yearArtists'] as Map?) ?? const {}).entries) {
      yearArtists['${e.key}'] = _ints(e.value);
    }
    _db
        .artistsByYear(p.id)
        .forEach((y, m) => _addAll(yearArtists.putIfAbsent(y, () => {}), m));
  }

  void _flushListen() {
    final id = _playId;
    if (id != null && _unsavedSec > 0) _db.addListened(id, _unsavedSec);
    _unsavedSec = 0;
  }

  /// Suma segundos escuchados (se guardan cada ~30 s).
  void addListen(int sec) {
    if (current == null || sec <= 0) return;
    listenSec += sec;
    final y = '${DateTime.now().year}';
    yearSec[y] = (yearSec[y] ?? 0) + sec;
    _unsavedSec += sec;
    if (_unsavedSec >= 30) _flushListen();
  }

  /// La canción actual se saltó antes de los 30 s.
  void addSkip() {
    if (current == null) return;
    skips++;
    _flushListen();
    final id = _playId;
    if (id != null) _db.markSkipped(id);
  }

  void addLoadError() {
    final p = current;
    if (p == null) return;
    loadErrors++;
    _db.set(p.id, 'errors', '$loadErrors');
  }

  /// Artista más escuchado del año (null si no hay datos).
  String? topArtistOf(int year) {
    final m = yearArtists['$year'];
    if (m == null || m.isEmpty) return null;
    return (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
        .first
        .key;
  }

  static String monthKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  /// Reproducciones de cada mes del año [year] (12 valores).
  List<int> playsByMonth(int year) => [
    for (var m = 1; m <= 12; m++) monthPlays[monthKey(DateTime(year, m))] ?? 0,
  ];

  List<String> get topArtists {
    final e = artistPlays.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return e.map((x) => x.key).toList();
  }

  /// Canciones más escuchadas desde [since] (todas si es null).
  List<(Track, int)> topTracks({DateTime? since, int limit = 50}) {
    final p = current;
    if (p == null) return const [];
    // La misma canción con otro id suma en una sola (05.50).
    final out = <(Track, int)>[];
    final at = <String, List<int>>{};
    for (final (t, n) in _db.topTracks(
      p.id,
      limit: limit * 2,
      sinceMs: since?.millisecondsSinceEpoch,
    )) {
      final same = at.putIfAbsent(recordingKey(t), () => []);
      final i = same.where((i) => sameRecording(out[i].$1, t)).firstOrNull;
      if (i == null) {
        same.add(out.length);
        out.add((t, n));
      } else {
        out[i] = (out[i].$1, out[i].$2 + n);
      }
    }
    final order = [for (var i = 0; i < out.length; i++) i]
      ..sort((a, b) {
        final c = out[b].$2.compareTo(out[a].$2);
        return c != 0 ? c : a.compareTo(b);
      });
    return [for (final i in order.take(limit)) out[i]];
  }

  /// Más escuchadas a esta hora en días parecidos (últimos 30 días).
  List<(Track, int)> topTracksNow(DateTime now, {int limit = 10}) {
    final p = current;
    if (p == null) return const [];
    return _db.topTracksAt(
      p.id,
      fromHour: (now.hour - 2).clamp(0, 23),
      toHour: (now.hour + 2).clamp(0, 23),
      weekend: now.weekday >= DateTime.saturday,
      sinceMs: now.subtract(const Duration(days: 30)).millisecondsSinceEpoch,
      limit: limit,
    );
  }

  /// Veces que se saltó cada canción (id → veces).
  Map<String, int> skipsByTrack() {
    final p = current;
    return p == null ? const {} : _db.skipsByTrack(p.id);
  }

  void deleteProfile(Profile p) {
    if (profiles.length <= 1) return;
    profiles.remove(p);
    _db.deleteProfile(p.id);
    _saveProfiles();
    if (current == p) signOut();
    notifyListeners();
  }

  /// Quita tildes y pasa a minúsculas (para buscar sin importar acentos).
  static String fold(String s) {
    const from = 'áàäâãéèëêíìïîóòöôõúùüûñç';
    const to = 'aaaaaeeeeiiiiooooouuuunc';
    final b = StringBuffer();
    for (final c in s.toLowerCase().split('')) {
      final i = from.indexOf(c);
      b.write(i < 0 ? c : to[i]);
    }
    return b.toString();
  }

  /// Búsqueda en lo guardado del perfil (favoritos, listas e historial).
  /// Funciona sin conexión. Cada palabra debe estar en título o artista.
  List<Track> searchLocal(String query, {int limit = 8}) {
    final words = fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    if (words.isEmpty) return const [];
    final seen = <String>{};
    final out = <Track>[];
    // También por tus etiquetas y notas (plan 2 · 06.41 y 06.42): «correr»
    // encuentra lo que etiquetaste «para correr».
    final p = current;
    final notes = p == null
        ? const <String, String>{}
        : _db.getPrefixed(p.id, 'note:');
    final tagMap = _tagMap();
    final tagsById = <String, String>{};
    for (final e in tagMap.entries) {
      for (final t in e.value) {
        tagsById[t.id] = '${tagsById[t.id] ?? ''} ${e.key}';
      }
    }
    for (final t in [
      ...favorites,
      for (final p in playlists) ...p.tracks,
      for (final l in tagMap.values) ...l,
      ...history,
    ]) {
      if (out.length >= limit) break;
      final hay = fold(
        '${t.title} ${t.artist} ${tagsById[t.id] ?? ''} ${notes[t.id] ?? ''}',
      );
      if (words.every(hay.contains) && seen.add(t.id)) out.add(t);
    }
    return out;
  }

  Map<String, List<Track>>? _favIndex;

  @override
  void notifyListeners() {
    _favIndex = null;
    super.notifyListeners();
  }

  /// La favorita que corresponde a [t], aunque se haya guardado con otro id.
  Track? _favoriteOf(Track t) {
    if (favorites.isEmpty) return null;
    var index = _favIndex;
    if (index == null) {
      index = _favIndex = {};
      for (final f in favorites) {
        index.putIfAbsent(f.id, () => []).add(f);
        final k = recordingKey(f);
        if (k.isNotEmpty) index.putIfAbsent('k:$k', () => []).add(f);
      }
    }
    return index[t.id]?.first ??
        index['k:${recordingKey(t)}']
            ?.where((f) => sameRecording(f, t))
            .firstOrNull;
  }

  bool isFavorite(Track t) => _favoriteOf(t) != null;

  // --- Etiquetas propias (plan 2 · 06.42) ---

  static const tagMax = 30;

  Map<String, List<Track>> _tagMap() {
    final p = current;
    if (p == null) return {};
    try {
      final j = _db.getJson(p.id, 'tags') as Map? ?? const {};
      return {
        for (final e in j.entries)
          '${e.key}': [
            for (final t in e.value as List)
              Track.fromJson((t as Map).cast<String, dynamic>()),
          ],
      };
    } catch (_) {
      return {};
    }
  }

  void _saveTags(Map<String, List<Track>> m) {
    final p = current;
    if (p == null) return;
    m.removeWhere((_, v) => v.isEmpty);
    _db.setJson(p.id, 'tags', {
      for (final e in m.entries) e.key: [for (final t in e.value) t.toJson()],
    });
    notifyListeners();
  }

  /// Etiquetas de la persona actual, ordenadas, con cuántas canciones tiene.
  Map<String, int> get tags {
    final m = _tagMap();
    final keys = m.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return {for (final k in keys) k: m[k]!.length};
  }

  /// Etiquetas de cada canción (id → etiquetas), leídas una vez.
  Map<String, Set<String>> get tagsById {
    final out = <String, Set<String>>{};
    for (final e in _tagMap().entries) {
      for (final t in e.value) {
        (out[t.id] ??= {}).add(e.key);
      }
    }
    return out;
  }

  /// Notas de la persona actual (id → nota), leídas una vez.
  Map<String, String> get notesById {
    final p = current;
    return p == null ? const {} : _db.getPrefixed(p.id, 'note:');
  }

  Set<String> tagsOf(Track t) => {
    for (final e in _tagMap().entries)
      if (e.value.any((x) => x.id == t.id)) e.key,
  };

  List<Track> tagged(String tag) => _tagMap()[tag] ?? const [];

  /// Deja a [t] con exactamente estas etiquetas.
  void setTags(Track t, Iterable<String> wanted) {
    final want = {
      for (final w in wanted)
        if (w.trim().isNotEmpty)
          w.trim().length > tagMax ? w.trim().substring(0, tagMax) : w.trim(),
    };
    final m = _tagMap();
    for (final e in m.entries) {
      e.value.removeWhere((x) => x.id == t.id);
    }
    for (final w in want) {
      // Misma etiqueta aunque cambien mayúsculas.
      final key = m.keys.firstWhere(
        (k) => k.toLowerCase() == w.toLowerCase(),
        orElse: () => w,
      );
      (m[key] ??= []).add(t);
    }
    _saveTags(m);
  }

  void deleteTag(String tag) {
    final m = _tagMap()..remove(tag);
    _saveTags(m);
  }

  // --- Notas por canción (plan 2 · 06.41) ---

  /// Largo máximo de una nota.
  static const noteMax = 500;

  /// Nota personal de la persona actual sobre [t], si tiene.
  String? noteOf(Track t) {
    final p = current;
    return p == null ? null : _db.get(p.id, 'note:${t.id}');
  }

  /// Guarda (o borra, si queda vacía) la nota de [t] para la persona actual.
  void setNote(Track t, String? text) {
    final p = current;
    if (p == null) return;
    var v = text?.trim() ?? '';
    if (v.length > noteMax) v = v.substring(0, noteMax);
    _db.set(p.id, 'note:${t.id}', v.isEmpty ? null : v);
    notifyListeners();
  }

  /// Favoritas que están dos veces con distinto id.
  List<Track> get repeatedFavorites {
    final keep = {for (final t in withoutRepeated(favorites)) t.id};
    return [
      for (final t in favorites)
        if (!keep.contains(t.id)) t,
    ];
  }

  void toggleFavorite(Track t) {
    final p = current;
    if (p == null) return;
    Haptics.success();
    isFavorite(t)
        ? favorites.removeWhere((f) => sameRecording(f, t))
        : favorites.insert(0, t);
    _db.setFavorites(p.id, favorites);
    notifyListeners();
  }

  void addToHistory(Track t) {
    final p = current;
    if (p == null) return;
    _flushListen();
    // Grafo de co-escucha: la anterior y esta, si se escucharon seguidas.
    final prev = history.isEmpty ? null : history.first;
    if (prev != null && prev.id != t.id && t.isSong && prev.isSong) {
      _db.addCoPlay(p.id, prev.id, t.id);
    }
    history.removeWhere((h) => sameRecording(h, t));
    history.insert(0, t);
    if (history.length > _maxHistory) history.removeLast();
    _db.tx(() {
      _db.setHistory(p.id, history);
      _playId = _db.addPlay(p.id, t);
    });
    artistPlays[t.artist] = (artistPlays[t.artist] ?? 0) + 1;
    totalPlays++;
    final y = '${DateTime.now().year}';
    final ya = yearArtists.putIfAbsent(y, () => {});
    ya[t.artist] = (ya[t.artist] ?? 0) + 1;
    final mk = monthKey(DateTime.now());
    monthPlays[mk] = (monthPlays[mk] ?? 0) + 1;
    notifyListeners();
  }

  /// Borra todo lo del perfil actual (historial, favoritos, listas,
  /// estadísticas, podcasts y radios) sin borrar el perfil.
  void clearProfileData() {
    final p = current;
    if (p == null) return;
    _db.clearProfile(p.id);
    _playId = null;
    _unsavedSec = 0;
    favorites.clear();
    history.clear();
    playlists.clear();
    followed.clear();
    _loadStats(p);
    notifyListeners();
  }

  void clearHistory() {
    final p = current;
    if (p == null) return;
    history.clear();
    _db.setHistory(p.id, history);
    notifyListeners();
  }

  // --- Listas de reproducción ---
  void _savePlaylists() {
    final p = current;
    if (p == null) return;
    _db.setPlaylists(p.id, playlists);
    notifyListeners();
  }

  Playlist createPlaylist(String name, {List<Track>? tracks, String? source}) {
    final l = Playlist(
      _newId(),
      name.trim().isEmpty ? 'Mi lista' : name.trim(),
      tracks,
      source,
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final t in l.tracks) {
      l.added[t.id] = now;
    }
    playlists.insert(0, l);
    _savePlaylists();
    return l;
  }

  void renamePlaylist(Playlist l, String name) {
    if (name.trim().isEmpty) return;
    l.name = name.trim();
    _savePlaylists();
  }

  void deletePlaylist(Playlist l) {
    playlists.remove(l);
    _toTrash(l);
    _savePlaylists();
  }

  // --- Papelera de listas (plan 2 · 06.44) ---

  /// Días que una lista borrada se puede recuperar.
  static const trashDays = 30;
  static const _trashKey = 'trash:playlists';

  /// Listas borradas de este perfil, la última primero. Quedan solo en este
  /// equipo: los demás equipos ven la lista borrada.
  List<(DateTime, Playlist)> trashedPlaylists({DateTime? now}) {
    final p = current;
    if (p == null) return const [];
    final limit = (now ?? DateTime.now()).subtract(
      const Duration(days: trashDays),
    );
    final out = <(DateTime, Playlist)>[];
    try {
      final raw = _db.get(p.id, _trashKey);
      for (final e in (raw == null ? const [] : jsonDecode(raw) as List)) {
        final m = (e as Map).cast<String, dynamic>();
        final at = DateTime.fromMillisecondsSinceEpoch(
          (m['at'] as num).toInt(),
        );
        if (at.isBefore(limit)) continue;
        out.add((at, Playlist.fromJson((m['list'] as Map).cast())));
      }
    } catch (_) {
      // Papelera ilegible: se empieza de nuevo, no frena nada.
    }
    out.sort((a, b) => b.$1.compareTo(a.$1));
    return out;
  }

  void _saveTrash(List<(DateTime, Playlist)> items) {
    final p = current;
    if (p == null) return;
    _db.set(
      p.id,
      _trashKey,
      items.isEmpty
          ? null
          : jsonEncode([
              for (final (at, l) in items)
                {'at': at.millisecondsSinceEpoch, 'list': l.toJson()},
            ]),
    );
  }

  void _toTrash(Playlist l, {DateTime? now}) {
    final items = trashedPlaylists(now: now)
      ..removeWhere((e) => e.$2.id == l.id)
      ..insert(0, (now ?? DateTime.now(), l));
    // Tope por si alguien borra cientos.
    _saveTrash(items.take(100).toList());
  }

  /// Vuelve a poner una lista borrada. Devuelve la lista recuperada.
  Playlist? restorePlaylist(String id) {
    final items = trashedPlaylists();
    final i = items.indexWhere((e) => e.$2.id == id);
    if (i < 0) return null;
    var l = items.removeAt(i).$2;
    // Si mientras tanto llegó otra con el mismo id (de otro equipo), entra
    // como una copia.
    if (playlists.any((x) => x.id == l.id)) {
      l = Playlist(_newId(), l.name, l.tracks, l.source)
        ..description = l.description
        ..pinned = l.pinned;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final t in l.tracks) {
      l.added[t.id] ??= now;
    }
    playlists.add(l);
    _saveTrash(items);
    _savePlaylists();
    return l;
  }

  /// Vacía la papelera ([id]: solo esa lista).
  void emptyTrash([String? id]) {
    final items = id == null
        ? <(DateTime, Playlist)>[]
        : (trashedPlaylists()..removeWhere((e) => e.$2.id == id));
    _saveTrash(items);
    notifyListeners();
  }

  void addToPlaylist(Playlist l, Track t) {
    if (l.tracks.contains(t)) return;
    Haptics.success();
    l.tracks.add(t);
    l.added[t.id] = DateTime.now().millisecondsSinceEpoch;
    _savePlaylists();
  }

  void removeFromPlaylist(Playlist l, Track t) {
    l.tracks.remove(t);
    _savePlaylists();
  }

  /// Vuelve a poner una canción quitada de la lista (Deshacer).
  void insertIntoPlaylist(Playlist l, int i, Track t) {
    if (l.tracks.contains(t)) return;
    l.tracks.insert(i.clamp(0, l.tracks.length), t);
    _savePlaylists();
  }

  void reorderPlaylist(Playlist l, int from, int to) {
    if (to > from) to--;
    l.tracks.insert(to, l.tracks.removeAt(from));
    _savePlaylists();
  }

  /// Listas con las fijadas primero.
  List<Playlist> get sortedPlaylists => [
    ...playlists.where((l) => l.pinned),
    ...playlists.where((l) => !l.pinned),
  ];

  void updatePlaylist(Playlist l, {String? name, String? description}) {
    if (name != null && name.trim().isNotEmpty) l.name = name.trim();
    if (description != null) {
      l.description = description.trim().isEmpty ? null : description.trim();
    }
    _savePlaylists();
  }

  void togglePin(Playlist l) {
    l.pinned = !l.pinned;
    _savePlaylists();
  }

  /// Copia de la lista con otro nombre.
  Playlist duplicatePlaylist(Playlist l) {
    final c = Playlist(
      _newId(),
      '${l.name} (copia)',
      List.of(l.tracks),
      l.source,
    )..description = l.description;
    c.added.addAll(l.added);
    playlists.insert(playlists.indexOf(l) + 1, c);
    _savePlaylists();
    return c;
  }

  /// Agrega a [l] las canciones que no tiene. Devuelve cuántas entraron.
  int addManyToPlaylist(Playlist l, Iterable<Track> tracks) {
    final now = DateTime.now().millisecondsSinceEpoch;
    var n = 0;
    for (final t in tracks) {
      if (l.tracks.contains(t)) continue;
      l.tracks.add(t);
      l.added[t.id] = now;
      n++;
    }
    _savePlaylists();
    return n;
  }

  /// Une [sources] dentro de [target] (sin repetir). Con [deleteSources]
  /// borra las listas unidas. Devuelve cuántas canciones se sumaron.
  int mergePlaylists(
    Playlist target,
    List<Playlist> sources, {
    bool deleteSources = false,
  }) {
    var n = 0;
    for (final s in sources) {
      if (identical(s, target)) continue;
      for (final t in s.tracks) {
        if (target.tracks.contains(t)) continue;
        target.tracks.add(t);
        target.added[t.id] =
            s.added[t.id] ?? DateTime.now().millisecondsSinceEpoch;
        n++;
      }
      if (deleteSources) playlists.remove(s);
    }
    _savePlaylists();
    return n;
  }

  /// Quita canciones repetidas (la misma grabación, aunque el id sea otro).
  int removeDuplicates(Playlist l) {
    final keep = withoutRepeated(l.tracks);
    final n = l.tracks.length - keep.length;
    if (n > 0) {
      l.tracks
        ..clear()
        ..addAll(keep);
      _savePlaylists();
    }
    return n;
  }

  // --- Estilos propios (plan 2 · 06.22) ---

  List<OwnSkin> get ownSkins {
    final p = current;
    return p == null ? const [] : _db.ownSkins(p.id);
  }

  /// Guarda un estilo propio (nuevo o con cambios) para este perfil.
  void saveOwnSkin(OwnSkin s) {
    final p = current;
    if (p == null) return;
    _db.putOwnSkin(p.id, s);
    notifyListeners();
  }

  OwnSkin newOwnSkin(String name, String base, Map<String, dynamic> opts) {
    final s = OwnSkin('mio-${_newId()}', name, base, {
      ...opts,
    }, DateTime.now().millisecondsSinceEpoch);
    saveOwnSkin(s);
    return s;
  }

  void deleteOwnSkin(String id) {
    final p = current;
    if (p == null) return;
    _db.deleteOwnSkin(p.id, id);
    notifyListeners();
  }

  /// Quita varias canciones; devuelve lo quitado (posición, canción) para
  /// poder deshacer con [restoreTracks].
  List<(int, Track)> removeTracksFrom(Playlist l, Set<String> ids) {
    final removed = <(int, Track)>[
      for (var i = 0; i < l.tracks.length; i++)
        if (ids.contains(l.tracks[i].id)) (i, l.tracks[i]),
    ];
    l.tracks.removeWhere((t) => ids.contains(t.id));
    _savePlaylists();
    return removed;
  }

  void restoreTracks(Playlist l, List<(int, Track)> removed) {
    for (final (i, t) in removed) {
      if (!l.tracks.contains(t)) {
        l.tracks.insert(i.clamp(0, l.tracks.length), t);
      }
    }
    _savePlaylists();
  }

  /// Mueve (o copia con [copy]) canciones de [from] a [to].
  /// Devuelve cuántas quedaron nuevas en [to].
  int moveTracks(
    Playlist from,
    Playlist to,
    List<Track> tracks, {
    bool copy = false,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    var n = 0;
    for (final t in tracks) {
      if (!to.tracks.contains(t)) {
        to.tracks.add(t);
        to.added[t.id] = now;
        n++;
      }
      if (!copy && !identical(from, to)) from.tracks.remove(t);
    }
    _savePlaylists();
    return n;
  }

  /// Quita varias favoritas (devuelve lo quitado para deshacer).
  List<(int, Track)> removeFavorites(Set<String> ids) {
    final p = current;
    if (p == null) return const [];
    final removed = <(int, Track)>[
      for (var i = 0; i < favorites.length; i++)
        if (ids.contains(favorites[i].id)) (i, favorites[i]),
    ];
    favorites.removeWhere((t) => ids.contains(t.id));
    _db.setFavorites(p.id, favorites);
    notifyListeners();
    return removed;
  }

  void restoreFavorites(List<(int, Track)> removed) {
    final p = current;
    if (p == null) return;
    for (final (i, t) in removed) {
      if (!favorites.contains(t)) {
        favorites.insert(i.clamp(0, favorites.length), t);
      }
    }
    _db.setFavorites(p.id, favorites);
    notifyListeners();
  }

  // --- Estilos ---
  final Map<String, String> _styles = {};

  /// Estilo de la canción: el que le pusiste, el de otras canciones del
  /// mismo artista que marcaste, o uno adivinado por el título.
  String? styleOf(Track t) =>
      _styles[t.id] ?? _artistStyle(t.artist) ?? guessStyle(t);

  /// true si el estilo lo puso el usuario (no adivinado).
  bool styleIsManual(Track t) => _styles.containsKey(t.id);

  Map<String, String>? _byArtist;

  /// Estilo más usado por artista según lo que marcaste (se recalcula
  /// solo cuando cambian tus estilos o el perfil).
  String? _artistStyle(String artist) {
    final m = _byArtist ??= () {
      final ids = <String, Track>{
        for (final l in [
          favorites,
          history,
          for (final p in playlists) p.tracks,
        ])
          for (final t in l) t.id: t,
      };
      final counts = <String, Map<String, int>>{};
      for (final e in _styles.entries) {
        final a = ids[e.key]?.artist;
        if (a == null) continue;
        final c = counts.putIfAbsent(a, () => {});
        c[e.value] = (c[e.value] ?? 0) + 1;
      }
      return {
        for (final e in counts.entries)
          e.key:
              (e.value.entries.toList()
                    ..sort((a, b) => b.value.compareTo(a.value)))
                  .first
                  .key,
      };
    }();
    return m[artist];
  }

  /// Pone (o quita con null) el estilo de varias canciones.
  void setStyle(Iterable<Track> tracks, String? style) {
    final p = current;
    if (p == null) return;
    final ids = [for (final t in tracks) t.id];
    _db.setStyles(p.id, ids, style);
    _byArtist = null;
    for (final id in ids) {
      style == null || style.trim().isEmpty
          ? _styles.remove(id)
          : _styles[id] = style.trim();
    }
    notifyListeners();
  }

  /// Estilos para elegir: los de siempre más los que creaste.
  List<String> get knownStyles =>
      {...defaultStyles, ..._styles.values}.toList();

  /// Veces que se escuchó cada canción (id → veces).
  Map<String, int> playsByTrack() {
    final p = current;
    return p == null ? const {} : _db.playsByTrack(p.id);
  }

  // --- Búsquedas recientes (por perfil) ---
  List<String> get recentSearches {
    final p = current;
    if (p == null) return const [];
    return [
      for (final e in (_db.getJson(p.id, 'searches') as List? ?? const []))
        '$e',
    ];
  }

  void addSearch(String q) {
    q = q.trim();
    final p = current;
    if (q.isEmpty || p == null) return;
    final l = [
      q,
      ...recentSearches.where((e) => e.toLowerCase() != q.toLowerCase()),
    ];
    _db.setJson(p.id, 'searches', l.take(12).toList());
    notifyListeners();
  }

  void removeSearch(String q) {
    final p = current;
    if (p == null) return;
    _db.setJson(p.id, 'searches', recentSearches.where((e) => e != q).toList());
    notifyListeners();
  }

  // --- Sesión: cola, canción y posición para reanudar al abrir ---
  void saveSession(List<Track> queue, int index, int positionSec) {
    final p = current;
    if (p == null || queue.isEmpty) return;
    // Solo se guarda una ventana de la cola alrededor de la actual.
    final from = (index - 20).clamp(0, queue.length);
    final to = (index + 80).clamp(0, queue.length);
    _db.setJson(p.id, 'session', {
      'q': [for (final t in queue.sublist(from, to)) t.toJson()],
      'i': index - from,
      'pos': positionSec,
    });
  }

  (List<Track>, int, int)? loadSession() {
    final p = current;
    if (p == null) return null;
    try {
      final j = _db.getJson(p.id, 'session') as Map<String, dynamic>?;
      if (j == null) return null;
      final q = [
        for (final t in j['q'] as List)
          Track.fromJson(t as Map<String, dynamic>),
      ];
      final i = (j['i'] as num).toInt();
      if (q.isEmpty || i < 0 || i >= q.length) return null;
      return (q, i, (j['pos'] as num?)?.toInt() ?? 0);
    } catch (_) {
      return null;
    }
  }

  // --- Listas inteligentes (se arman solas con tu historial) ---

  /// Lo que más escuchas: primero las canciones más repetidas (tabla de
  /// reproducciones); si aún hay pocas, se completa con tus artistas top.
  List<Track> get mostPlayed {
    final out = <Track>[
      for (final (t, n) in topTracks(limit: 50))
        if (n >= 2) t,
    ];
    if (out.length < 20) {
      final rank = {
        for (final a in topArtists.take(10)) a: artistPlays[a] ?? 0,
      };
      final extra = history.where((t) => rank.containsKey(t.artist)).toList()
        ..sort((a, b) => (rank[b.artist] ?? 0).compareTo(rank[a.artist] ?? 0));
      for (final t in extra) {
        if (out.length >= 50) break;
        if (!out.contains(t)) out.add(t);
      }
    }
    return out;
  }

  List<Track> get recentDiscoveries {
    final seen = <String>{};
    final out = <Track>[];
    for (final t in history) {
      if ((artistPlays[t.artist] ?? 0) <= 2 && seen.add(t.artist)) out.add(t);
      if (out.length >= 30) break;
    }
    return out;
  }

  // --- Podcasts y radios (por perfil) ---
  int podcastPosition(String id) {
    final p = current;
    return p == null ? 0 : _db.podcastProgress(p.id, id).$1;
  }

  void savePodcastPosition(String id, int sec, int total) {
    final p = current;
    if (p == null) return;
    // Si terminó (o casi), se marca como escuchado y vuelve al inicio.
    final done = total > 0 && sec > total - 30;
    _db.setPodcastProgress(p.id, id, done ? 0 : sec, played: done);
  }

  bool podcastPlayed(String id) {
    final p = current;
    return p != null && _db.podcastProgress(p.id, id).$2;
  }

  /// Suscripciones: JSON {title, author, feed, art}.
  List<Map<String, dynamic>> get podcastSubs {
    final p = current;
    return p == null ? [] : _db.podcastSubs(p.id);
  }

  bool isSubscribed(String feed) => podcastSubs.any((e) => e['feed'] == feed);

  void toggleSubscription(Map<String, dynamic> pod) {
    final p = current;
    if (p == null) return;
    final l = podcastSubs;
    final i = l.indexWhere((e) => e['feed'] == pod['feed']);
    i >= 0 ? l.removeAt(i) : l.insert(0, pod);
    _db.setPodcastSubs(p.id, l);
    notifyListeners();
  }

  /// Radios favoritas (Track serializados).
  List<Track> get favoriteRadios {
    final p = current;
    if (p == null) return [];
    return [
      for (final e in (_db.getJson(p.id, 'radios') as List? ?? const []))
        Track.fromJson(e as Map<String, dynamic>),
    ];
  }

  bool isFavoriteRadio(Track t) => favoriteRadios.contains(t);

  void toggleFavoriteRadio(Track t) {
    final p = current;
    if (p == null) return;
    final l = favoriteRadios;
    l.contains(t) ? l.remove(t) : l.insert(0, t);
    _db.setJson(p.id, 'radios', l.map((e) => e.toJson()).toList());
    notifyListeners();
  }
}
