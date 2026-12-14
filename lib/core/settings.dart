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

const accentChoices = [
  0xFFFF5A5F,
  0xFF1DB954,
  0xFF3D8BFF,
  0xFFB388FF,
  0xFFFFB300,
  0xFFFF6E40,
  0xFF00BFA5,
  0xFFF06292,
  0xFFE0E0E0,
];

const genreChoices = [
  'Pop',
  'Reggaetón',
  'Rock',
  'Pop latino',
  'Baladas',
  'Salsa',
  'Cumbia',
  'Hip hop',
  'Electrónica',
  'Indie',
  'Clásicos 80s',
  'Clásicos 90s',
  'Jazz',
  'Clásica',
  'Lo-fi',
  'K-pop',
  'Metal',
  'Bachata',
  'Regional mexicano',
  'Trap',
];

/// Estilos visuales de la app.
enum AppStyle { clasico, neon, minimal }

extension AppStyleLabel on AppStyle {
  String get label => switch (this) {
    AppStyle.clasico => 'Oscuro clásico',
    AppStyle.neon => 'Neón morado',
    AppStyle.minimal => 'Minimal claro',
  };
}

/// Preferencias del dispositivo (compartidas por todos los perfiles).
class Settings extends ChangeNotifier {
  late SharedPreferences _p;

  AudioQuality quality = AudioQuality.high;
  AudioQuality downloadQuality = AudioQuality.high;
  ThemeMode themeMode = ThemeMode.dark;
  String eqPreset = 'Plano';
  bool normalize = false;
  bool showLyrics = true;
  bool onboarded = false;
  int accent = 0xFFFF5A5F;
  bool pureBlack = false;
  bool dynamicColor = true;
  double boostDb = 0;
  bool nightMode = false;
  List<String> genres = [];
  // DSP avanzado.
  double speed = 1.0;
  double pitch = 0; // semitonos
  double width = 0; // amplitud estéreo 0..1
  bool crossfeed = false;
  bool pureMode = false;
  AppStyle style = AppStyle.clasico;
  String geminiKey = '';

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    quality = AudioQuality.values[_p.getInt('quality') ?? 0];
    downloadQuality = AudioQuality.values[_p.getInt('dlQuality') ?? 0];
    themeMode = ThemeMode.values[_p.getInt('theme') ?? ThemeMode.dark.index];
    eqPreset = _p.getString('eq') ?? 'Plano';
    if (!eqPresets.containsKey(eqPreset)) eqPreset = 'Plano';
    normalize = _p.getBool('normalize') ?? false;
    showLyrics = _p.getBool('lyrics') ?? true;
    onboarded = _p.getBool('onboarded') ?? false;
    accent = _p.getInt('accent') ?? accent;
    pureBlack = _p.getBool('pureBlack') ?? false;
    dynamicColor = _p.getBool('dynamicColor') ?? true;
    boostDb = _p.getDouble('boostDb') ?? 0;
    nightMode = _p.getBool('nightMode') ?? false;
    genres = _p.getStringList('genres') ?? [];
    geminiKey = _p.getString('geminiKey') ?? '';
    speed = _p.getDouble('speed') ?? 1.0;
    pitch = _p.getDouble('pitch') ?? 0;
    width = _p.getDouble('width') ?? 0;
    crossfeed = _p.getBool('crossfeed') ?? false;
    pureMode = _p.getBool('pureMode') ?? false;
    style = AppStyle.values[(_p.getInt('style') ?? 0).clamp(0, AppStyle.values.length - 1)];
  }

  void setGeminiKey(String v) => _set(() {
    geminiKey = v.trim();
    _p.setString('geminiKey', geminiKey);
  });
  void setSpeed(double v) => _set(() {
    speed = v;
    _p.setDouble('speed', v);
  });
  void setPitch(double v) => _set(() {
    pitch = v;
    _p.setDouble('pitch', v);
  });
  void setWidth(double v) => _set(() {
    width = v;
    _p.setDouble('width', v);
  });
  void setCrossfeed(bool v) => _set(() {
    crossfeed = v;
    _p.setBool('crossfeed', v);
  });
  void setPureMode(bool v) => _set(() {
    pureMode = v;
    _p.setBool('pureMode', v);
  });
  void setStyle(AppStyle v) => _set(() {
    style = v;
    _p.setInt('style', v.index);
    if (v == AppStyle.neon) {
      accent = 0xFFB388FF;
      _p.setInt('accent', accent);
    }
    if (v == AppStyle.minimal) {
      themeMode = ThemeMode.light;
    } else if (themeMode == ThemeMode.light) {
      themeMode = ThemeMode.dark;
    }
    _p.setInt('theme', themeMode.index);
  });

  void _set(void Function() f) {
    f();
    notifyListeners();
  }

  void finishOnboarding() => _set(() {
    onboarded = true;
    _p.setBool('onboarded', true);
  });
  void setAccent(int c) => _set(() {
    accent = c;
    _p.setInt('accent', c);
  });
  void setPureBlack(bool v) => _set(() {
    pureBlack = v;
    _p.setBool('pureBlack', v);
  });
  void setDynamicColor(bool v) => _set(() {
    dynamicColor = v;
    _p.setBool('dynamicColor', v);
  });
  void setBoost(double v) => _set(() {
    boostDb = v;
    _p.setDouble('boostDb', v);
  });
  void setNightMode(bool v) => _set(() {
    nightMode = v;
    _p.setBool('nightMode', v);
  });
  void setGenres(List<String> g) => _set(() {
    genres = g;
    _p.setStringList('genres', g);
  });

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
    // Modo puro: señal original, sin ningún procesamiento.
    if (pureMode) return '';
    final parts = <String>[];
    final gains = eqPresets[eqPreset]!;
    for (var i = 0; i < eqBands.length; i++) {
      if (gains[i] != 0) {
        parts.add(
          'lavfi=[equalizer=f=${eqBands[i]}:width_type=o:w=1.5:g=${gains[i]}]',
        );
      }
    }
    // Escenario estéreo más amplio y crossfeed para auriculares.
    if (width > 0) {
      parts.add('lavfi=[extrastereo=m=${(1 + width * 1.5).toStringAsFixed(2)}]');
    }
    if (crossfeed) parts.add('lavfi=[crossfeed=strength=0.3:range=0.5]');
    if (normalize) parts.add('lavfi=[dynaudnorm=f=250:g=15:p=0.9]');
    // Modo noche: comprime la dinámica (voces claras, golpes suaves).
    if (nightMode) {
      parts.add(
        'lavfi=[acompressor=threshold=-24dB:ratio=4:attack=20:release=250:makeup=8dB]',
      );
    }
    // Preamplificador + limitador: más volumen sin recortes (clipping).
    if (boostDb > 0)
      parts.add('lavfi=[volume=${boostDb.toStringAsFixed(1)}dB]');
    final eqBoost = gains.any((g) => g > 0);
    if (boostDb > 0 || nightMode || eqBoost || width > 0) {
      parts.add(
        'lavfi=[alimiter=limit=0.97:attack=5:release=50:level=disabled]',
      );
    }
    return parts.join(',');
  }
}
