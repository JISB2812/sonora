import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AudioQuality { high, normal, low }

extension AudioQualityLabel on AudioQuality {
  String get label => switch (this) {
    AudioQuality.high => 'Alta (máx. disponible)',
    AudioQuality.normal => 'Normal (~128 kbps)',
    AudioQuality.low => 'Ahorro de datos (~50 kbps)',
  };
}

/// Presets del ecualizador: ganancia (dB) para 60, 230, 910, 3600 y 14000 Hz.
const eqPresets = <String, List<double>>{
  'Plano': [0, 0, 0, 0, 0],
  'Graves+': [6, 3, 0, 0, 0],
  'Agudos+': [0, 0, 0, 3, 6],
  'Voz': [-2, 0, 3, 3, 0],
  'Rock': [4, 1, -1, 2, 4],
  'Pop': [-1, 2, 4, 2, -1],
  'Electrónica': [5, 2, 0, 2, 4],
};
const eqBands = [60, 230, 910, 3600, 14000];

/// Preferencias del dispositivo (compartidas por todos los perfiles).
class Settings extends ChangeNotifier {
  late SharedPreferences _p;

  AudioQuality quality = AudioQuality.high;
  AudioQuality downloadQuality = AudioQuality.high;
  ThemeMode themeMode = ThemeMode.dark;
  String eqPreset = 'Plano';
  bool normalize = false;
  bool showLyrics = true;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    quality = AudioQuality.values[_p.getInt('quality') ?? 0];
    downloadQuality = AudioQuality.values[_p.getInt('dlQuality') ?? 0];
    themeMode = ThemeMode.values[_p.getInt('theme') ?? ThemeMode.dark.index];
    eqPreset = _p.getString('eq') ?? 'Plano';
    if (!eqPresets.containsKey(eqPreset)) eqPreset = 'Plano';
    normalize = _p.getBool('normalize') ?? false;
    showLyrics = _p.getBool('lyrics') ?? true;
  }

  void setQuality(AudioQuality q) {
    quality = q;
    _p.setInt('quality', q.index);
    notifyListeners();
  }

  void setDownloadQuality(AudioQuality q) {
    downloadQuality = q;
    _p.setInt('dlQuality', q.index);
    notifyListeners();
  }

  void setTheme(ThemeMode m) {
    themeMode = m;
    _p.setInt('theme', m.index);
    notifyListeners();
  }

  void setEq(String preset) {
    eqPreset = preset;
    _p.setString('eq', preset);
    notifyListeners();
  }

  void setNormalize(bool v) {
    normalize = v;
    _p.setBool('normalize', v);
    notifyListeners();
  }

  void setShowLyrics(bool v) {
    showLyrics = v;
    _p.setBool('lyrics', v);
    notifyListeners();
  }

  /// Cadena de filtros de audio para mpv (propiedad `af`).
  String get audioFilters {
    final parts = <String>[];
    final gains = eqPresets[eqPreset]!;
    for (var i = 0; i < eqBands.length; i++) {
      if (gains[i] != 0) {
        parts.add(
          'lavfi=[equalizer=f=${eqBands[i]}:width_type=o:w=1.5:g=${gains[i]}]',
        );
      }
    }
    if (normalize) parts.add('lavfi=[dynaudnorm=f=250:g=15:p=0.9]');
    return parts.join(',');
  }
}
