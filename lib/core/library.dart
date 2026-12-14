import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Favoritos e historial guardados localmente.
class Library extends ChangeNotifier {
  static const _kFav = 'favorites';
  static const _kHist = 'history';
  static const _maxHistory = 200;

  late SharedPreferences _prefs;
  final List<Track> favorites = [];
  final List<Track> history = [];

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    favorites.addAll(_read(_kFav));
    history.addAll(_read(_kHist));
  }

  List<Track> _read(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => Track.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  void _write(String key, List<Track> list) =>
      _prefs.setString(key, jsonEncode(list.map((t) => t.toJson()).toList()));

  bool isFavorite(Track t) => favorites.contains(t);

  void toggleFavorite(Track t) {
    isFavorite(t) ? favorites.remove(t) : favorites.insert(0, t);
    _write(_kFav, favorites);
    notifyListeners();
  }

  void addToHistory(Track t) {
    history.remove(t);
    history.insert(0, t);
    if (history.length > _maxHistory) history.removeLast();
    _write(_kHist, history);
    notifyListeners();
  }

  void clearHistory() {
    history.clear();
    _write(_kHist, history);
    notifyListeners();
  }
}
