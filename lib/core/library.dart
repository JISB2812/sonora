import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class Profile {
  Profile(this.id, this.name, this.color);
  final String id;
  String name;
  int color;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color};
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    j['id'] as String,
    j['name'] as String,
    (j['color'] as num).toInt(),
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
    _loadPlays(p);
  }

  void selectProfile(Profile p) {
    _select(p);
    notifyListeners();
  }

  /// Vuelve a la pantalla de selección.
  void signOut() {
    current = null;
    favorites.clear();
    history.clear();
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
  }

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

  bool isFavorite(Track t) => favorites.contains(t);

  void toggleFavorite(Track t) {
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
    _prefs.setString('plays:${current!.id}', jsonEncode(artistPlays));
    _prefs.setInt('total:${current!.id}', totalPlays);
    notifyListeners();
  }

  void clearHistory() {
    history.clear();
    _write('history', history);
    notifyListeners();
  }
}
