import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'haptics.dart';
import 'models.dart';

/// Lista de reproducción del usuario.
class Playlist {
  Playlist(this.id, this.name, [List<Track>? tracks, this.source])
    : tracks = tracks ?? [];
  final String id;
  String name;
  final List<Track> tracks;

  /// Origen (por ejemplo "Spotify"), solo informativo.
  final String? source;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'src': source,
    'tracks': tracks.map((t) => t.toJson()).toList(),
  };
  factory Playlist.fromJson(Map<String, dynamic> j) =>
      Playlist(j['id'] as String, j['name'] as String, [
        for (final t in (j['tracks'] as List? ?? const []))
          Track.fromJson(t as Map<String, dynamic>),
      ], j['src'] as String?);
}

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
/// favoritos e historial guardados solo en este dispositivo.
class Library extends ChangeNotifier {
  static const _maxHistory = 300;

  late SharedPreferences _prefs;
  final List<Profile> profiles = [];
  Profile? current;
  final List<Track> favorites = [];
  final List<Track> history = [];
  final List<Playlist> playlists = [];

  /// true si al abrir hay que preguntar "¿Quién escucha?".
  bool get needsPick => current == null;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs.getString('profiles');
    if (raw != null) {
      profiles.addAll(
        (jsonDecode(raw) as List).map(
          (e) => Profile.fromJson(e as Map<String, dynamic>),
        ),
      );
    } else {
      // Migración desde la versión sin perfiles.
      final p = Profile(_newId(), 'Yo', profileColors[0]);
      profiles.add(p);
      for (final k in ['favorites', 'history']) {
        final old = _prefs.getString(k);
        if (old != null) {
          await _prefs.setString('$k:${p.id}', old);
          await _prefs.remove(k);
        }
      }
      _saveProfiles();
    }
    // Con un solo perfil se entra directo; con varios se pregunta.
    if (profiles.length == 1) _select(profiles.first);
  }

  String _newId() =>
      List.generate(8, (_) => Random().nextInt(16).toRadixString(16)).join();

  void _saveProfiles() => _prefs.setString(
    'profiles',
    jsonEncode(profiles.map((p) => p.toJson()).toList()),
  );

  void _select(Profile p) {
    current = p;
    favorites
      ..clear()
      ..addAll(_read('favorites:${p.id}'));
    history
      ..clear()
      ..addAll(_read('history:${p.id}'));
    playlists
      ..clear()
      ..addAll([
        for (final e in (jsonDecode(
          _prefs.getString('playlists:${p.id}') ?? '[]',
        ) as List))
          Playlist.fromJson(e as Map<String, dynamic>),
      ]);
    _loadPlays(p);
    _loadMetrics(p);
    followed
      ..clear()
      ..addAll(_prefs.getStringList('follow:${p.id}') ?? const []);
  }

  /// Artistas que el perfil sigue (aparecen primero en "Tus artistas").
  final List<String> followed = [];

  bool isFollowing(String artist) => followed.contains(artist);

  void toggleFollow(String artist) {
    final p = current;
    if (p == null) return;
    Haptics.tap();
    isFollowing(artist) ? followed.remove(artist) : followed.insert(0, artist);
    _prefs.setStringList('follow:${p.id}', followed);
    notifyListeners();
  }

  void selectProfile(Profile p) {
    _select(p);
    notifyListeners();
  }

  /// Vuelve a la pantalla de selección.
  void signOut() {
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

  /// Reproducciones por artista (perfil actual), para "Tus artistas" y estadísticas.
  final Map<String, int> artistPlays = {};
  int totalPlays = 0;

  void _loadPlays(Profile p) {
    artistPlays
      ..clear()
      ..addAll(
        ((jsonDecode(_prefs.getString('plays:${p.id}') ?? '{}') as Map).map(
          (k, v) => MapEntry(k as String, (v as num).toInt()),
        )),
      );
    totalPlays = _prefs.getInt('total:${p.id}') ?? 0;
    monthPlays
      ..clear()
      ..addAll(
        ((jsonDecode(_prefs.getString('months:${p.id}') ?? '{}') as Map).map(
          (k, v) => MapEntry(k as String, (v as num).toInt()),
        )),
      );
  }

  /// Métricas locales del perfil (nunca salen del equipo).
  int listenSec = 0, skips = 0, loadErrors = 0;
  final Map<String, int> yearSec = {};
  final Map<String, Map<String, int>> yearArtists = {};
  int _unsavedSec = 0;

  void _loadMetrics(Profile p) {
    final m = jsonDecode(
      _prefs.getString('metrics:${p.id}') ?? '{}',
    ) as Map<String, dynamic>;
    listenSec = (m['sec'] as num?)?.toInt() ?? 0;
    skips = (m['skips'] as num?)?.toInt() ?? 0;
    loadErrors = (m['errors'] as num?)?.toInt() ?? 0;
    yearSec
      ..clear()
      ..addAll(
        ((m['yearSec'] as Map?) ?? const {}).map(
          (k, v) => MapEntry('$k', (v as num).toInt()),
        ),
      );
    yearArtists
      ..clear()
      ..addAll(
        ((m['yearArtists'] as Map?) ?? const {}).map(
          (y, v) => MapEntry(
            '$y',
            (v as Map).map((a, n) => MapEntry('$a', (n as num).toInt())),
          ),
        ),
      );
  }

  void _saveMetrics() {
    final p = current;
    if (p == null) return;
    _unsavedSec = 0;
    _prefs.setString(
      'metrics:${p.id}',
      jsonEncode({
        'sec': listenSec,
        'skips': skips,
        'errors': loadErrors,
        'yearSec': yearSec,
        'yearArtists': yearArtists,
      }),
    );
  }

  /// Suma segundos escuchados (se guarda cada ~30 s).
  void addListen(int sec) {
    if (current == null || sec <= 0) return;
    listenSec += sec;
    final y = '${DateTime.now().year}';
    yearSec[y] = (yearSec[y] ?? 0) + sec;
    _unsavedSec += sec;
    if (_unsavedSec >= 30) _saveMetrics();
  }

  void addSkip() {
    if (current == null) return;
    skips++;
    _saveMetrics();
  }

  void addLoadError() {
    if (current == null) return;
    loadErrors++;
    _saveMetrics();
  }

  /// Artista más escuchado del año (null si no hay datos).
  String? topArtistOf(int year) {
    final m = yearArtists['$year'];
    if (m == null || m.isEmpty) return null;
    return (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
        .first
        .key;
  }

  /// Reproducciones por mes ("2026-12" → 42), para el resumen anual.
  final Map<String, int> monthPlays = {};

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

  void deleteProfile(Profile p) {
    if (profiles.length <= 1) return;
    profiles.remove(p);
    _prefs.remove('favorites:${p.id}');
    _prefs.remove('history:${p.id}');
    _prefs.remove('playlists:${p.id}');
    _saveProfiles();
    if (current == p) signOut();
    notifyListeners();
  }

  List<Track> _read(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => Track.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  void _write(String kind, List<Track> list) {
    final p = current;
    if (p == null) return;
    _prefs.setString(
      '$kind:${p.id}',
      jsonEncode(list.map((t) => t.toJson()).toList()),
    );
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
    for (final t in [
      ...favorites,
      for (final p in playlists) ...p.tracks,
      ...history,
    ]) {
      if (out.length >= limit) break;
      final hay = fold('${t.title} ${t.artist}');
      if (words.every(hay.contains) && seen.add(t.id)) out.add(t);
    }
    return out;
  }

  bool isFavorite(Track t) => favorites.contains(t);

  void toggleFavorite(Track t) {
    Haptics.success();
    isFavorite(t) ? favorites.remove(t) : favorites.insert(0, t);
    _write('favorites', favorites);
    notifyListeners();
  }

  void addToHistory(Track t) {
    if (current == null) return;
    history.remove(t);
    history.insert(0, t);
    if (history.length > _maxHistory) history.removeLast();
    _write('history', history);
    artistPlays[t.artist] = (artistPlays[t.artist] ?? 0) + 1;
    totalPlays++;
    final y = '${DateTime.now().year}';
    final ya = yearArtists.putIfAbsent(y, () => {});
    ya[t.artist] = (ya[t.artist] ?? 0) + 1;
    _saveMetrics();
    final mk = monthKey(DateTime.now());
    monthPlays[mk] = (monthPlays[mk] ?? 0) + 1;
    _prefs.setString('months:${current!.id}', jsonEncode(monthPlays));
    _prefs.setString('plays:${current!.id}', jsonEncode(artistPlays));
    _prefs.setInt('total:${current!.id}', totalPlays);
    notifyListeners();
  }

  /// Borra todo lo del perfil actual (historial, favoritos, listas,
  /// estadísticas, podcasts y radios) sin borrar el perfil.
  void clearProfileData() {
    final p = current;
    if (p == null) return;
    for (final k in _prefs.getKeys().toList()) {
      if (k.endsWith(':${p.id}') || k.contains(':${p.id}:')) _prefs.remove(k);
    }
    favorites.clear();
    history.clear();
    playlists.clear();
    artistPlays.clear();
    totalPlays = 0;
    notifyListeners();
  }

  void clearHistory() {
    history.clear();
    _write('history', history);
    notifyListeners();
  }

  // --- Listas de reproducción ---
  void _savePlaylists() {
    final p = current;
    if (p == null) return;
    _prefs.setString(
      'playlists:${p.id}',
      jsonEncode(playlists.map((l) => l.toJson()).toList()),
    );
    notifyListeners();
  }

  Playlist createPlaylist(String name, {List<Track>? tracks, String? source}) {
    final l = Playlist(
      _newId(),
      name.trim().isEmpty ? 'Mi lista' : name.trim(),
      tracks,
      source,
    );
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
    _savePlaylists();
  }

  void addToPlaylist(Playlist l, Track t) {
    if (l.tracks.contains(t)) return;
    l.tracks.add(t);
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

  // --- Búsquedas recientes (por perfil) ---
  List<String> get recentSearches =>
      _prefs.getStringList('searches:${current?.id}') ?? const [];

  void addSearch(String q) {
    q = q.trim();
    if (q.isEmpty || current == null) return;
    final l = [
      q,
      ...recentSearches.where((e) => e.toLowerCase() != q.toLowerCase()),
    ];
    _prefs.setStringList('searches:${current!.id}', l.take(12).toList());
    notifyListeners();
  }

  void removeSearch(String q) {
    _prefs.setStringList(
      'searches:${current?.id}',
      recentSearches.where((e) => e != q).toList(),
    );
    notifyListeners();
  }

  // --- Sesión: cola, canción y posición para reanudar al abrir ---
  void saveSession(List<Track> queue, int index, int positionSec) {
    final p = current;
    if (p == null || queue.isEmpty) return;
    // Solo se guarda una ventana de la cola alrededor de la actual.
    final from = (index - 20).clamp(0, queue.length);
    final to = (index + 80).clamp(0, queue.length);
    _prefs.setString(
      'session:${p.id}',
      jsonEncode({
        'q': [for (final t in queue.sublist(from, to)) t.toJson()],
        'i': index - from,
        'pos': positionSec,
      }),
    );
  }

  (List<Track>, int, int)? loadSession() {
    final p = current;
    final raw = p == null ? null : _prefs.getString('session:${p.id}');
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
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
  List<Track> get mostPlayed {
    final rank = {for (final a in topArtists.take(10)) a: artistPlays[a] ?? 0};
    final list = history.where((t) => rank.containsKey(t.artist)).toList()
      ..sort((a, b) => (rank[b.artist] ?? 0).compareTo(rank[a.artist] ?? 0));
    return list.take(50).toList();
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
  int podcastPosition(String id) =>
      _prefs.getInt('podpos:${current?.id}:$id') ?? 0;

  void savePodcastPosition(String id, int sec, int total) {
    // Si terminó (o casi), se marca como escuchado y vuelve al inicio.
    final done = total > 0 && sec > total - 30;
    _prefs.setInt('podpos:${current?.id}:$id', done ? 0 : sec);
    if (done) {
      final l = _prefs.getStringList('podplayed:${current?.id}') ?? [];
      if (!l.contains(id)) {
        _prefs.setStringList('podplayed:${current?.id}', [...l, id]);
      }
    }
  }

  bool podcastPlayed(String id) =>
      (_prefs.getStringList('podplayed:${current?.id}') ?? const []).contains(
        id,
      );

  /// Suscripciones: JSON {title, author, feed, art}.
  List<Map<String, dynamic>> get podcastSubs => [
    for (final e in (jsonDecode(
      _prefs.getString('podsubs:${current?.id}') ?? '[]',
    ) as List))
      e as Map<String, dynamic>,
  ];

  bool isSubscribed(String feed) => podcastSubs.any((e) => e['feed'] == feed);

  void toggleSubscription(Map<String, dynamic> pod) {
    final l = podcastSubs;
    final i = l.indexWhere((e) => e['feed'] == pod['feed']);
    i >= 0 ? l.removeAt(i) : l.insert(0, pod);
    _prefs.setString('podsubs:${current?.id}', jsonEncode(l));
    notifyListeners();
  }

  /// Radios favoritas (Track serializados).
  List<Track> get favoriteRadios => _read('radios:${current?.id}');

  bool isFavoriteRadio(Track t) => favoriteRadios.contains(t);

  void toggleFavoriteRadio(Track t) {
    final l = favoriteRadios;
    l.contains(t) ? l.remove(t) : l.insert(0, t);
    _prefs.setString(
      'radios:${current?.id}',
      jsonEncode(l.map((e) => e.toJson()).toList()),
    );
    notifyListeners();
  }
}
