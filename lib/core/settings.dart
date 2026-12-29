import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'device_form.dart';

import 'haptics.dart';
import 'net_status.dart';
import 'power.dart';
import 'secrets.dart';
import 'updater.dart' show kBuild;

enum AudioQuality { high, normal, low }

extension AudioQualityLabel on AudioQuality {
  String get label => switch (this) {
    AudioQuality.high => 'Alta (máx. disponible)',
    AudioQuality.normal => 'Normal (~128 kbps)',
    AudioQuality.low => 'Ahorro de datos (~50 kbps)',
  };
}

/// Bandas del ecualizador (Hz) y presets con su ganancia en dB.
const eqBands = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
const eqPresets = <String, List<double>>{
  'Plano': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  'Hi-Fi claro': [1, 1, 0, 0, -1, 0, 1, 2, 2, 1],
  'Graves+': [6, 5, 4, 2, 0, 0, 0, 0, 0, 0],
  'Graves extremos': [8, 7, 5, 2, -1, 0, 0, 0, 0, 0],
  'Agudos+': [0, 0, 0, 0, 0, 0, 1, 3, 5, 6],
  'Voz': [-3, -2, -1, 0, 2, 3, 3, 2, 0, -1],
  'Podcast': [-6, -4, -1, 1, 2, 3, 3, 1, -1, -3],
  'Rock': [4, 3, 2, 0, -1, -1, 1, 2, 3, 4],
  'Pop': [-1, 0, 1, 3, 4, 3, 1, 0, -1, -1],
  'Reggaetón': [6, 5, 3, 0, -1, 0, 1, 2, 2, 2],
  'Electrónica': [5, 4, 2, 0, -1, 0, 1, 2, 4, 5],
  'Hip hop': [5, 5, 3, 1, -1, -1, 1, 0, 1, 2],
  'Acústico': [3, 2, 1, 1, 2, 1, 2, 2, 2, 1],
  'Jazz': [3, 2, 1, 2, -1, -1, 0, 1, 2, 3],
  'Clásica': [4, 3, 2, 1, -1, -1, 0, 2, 3, 4],
  'Auriculares': [3, 2, 0, -1, 0, 1, 2, 1, 0, -2],
  'Parlante de celular': [-6, -4, 0, 2, 3, 3, 2, 1, 0, 0],
  'Personalizado': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  'Automático': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
};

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

/// Secciones del Inicio, en su orden por defecto.
const homeSectionIds = [
  'now',
  'continue',
  'quick',
  'suggest',
  'moods',
  'mixes',
  'because',
  'artists',
  'genres',
  'more',
  'ai',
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

  /// Calidad con datos móviles (plan 2 · 05.42).
  AudioQuality mobileQuality = AudioQuality.normal;

  /// La que corresponde a la red de ahora.
  AudioQuality get playQuality =>
      NetStatus.metered && mobileQuality.index > quality.index
      ? mobileQuality
      : quality;

  /// Espacio para las canciones ya escuchadas, en MB (0 = apagado, -1 = lo
  /// que convenga al equipo).
  int audioCacheMb = -1;

  /// Fundido según la canción, saltar el silencio del final y volumen parejo
  /// por disco.
  bool smartFade = true, skipSilence = true, albumGain = true;

  /// Ahorrar cuando queda poca batería (05.40).
  bool batterySaver = true;

  /// TV: pausar si nadie toca nada en 3 horas.
  bool idleStop = true;
  AudioQuality downloadQuality = AudioQuality.high;

  /// Guardar solas las canciones más escuchadas (de este equipo).
  bool autoDownload = true;
  bool autoDownloadWifi = true;

  /// Espacio máximo para las automáticas; 0 = sin elegir (según el equipo).
  int _autoDownloadMb = 0;
  int get autoDownloadMb => _autoDownloadMb > 0
      ? _autoDownloadMb
      : (DeviceInfo.form == DeviceForm.tv ? 512 : 2048);
  ThemeMode themeMode = ThemeMode.dark;
  String eqPreset = 'Plano';
  bool normalize = false;
  bool showLyrics = true;

  /// Diseño del reproductor (plan 2 · 02.25): 'clasico' (portada),
  /// 'disco' (vinilo) o 'letra' (letra a pantalla). Independiente del estilo.
  String playerLayout = 'letra';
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

  /// App propia de Spotify (developer.spotify.com) para importar listas
  /// completas con la API oficial.
  String spotifyId = '', spotifySecret = '';
  bool enhance = false;
  bool autoEqAi = true;

  /// Salida elegida: auto (detectar), headphones, speaker o tv.
  String output = 'auto';
  // Estado del ecualizador automático (no se guarda).
  List<double> autoGains = List.filled(10, 0);
  String autoLabel = '';
  List<double> customEq = List.filled(10, 0);
  // Inicio personalizable.
  List<String> homeOrder = List.of(homeSectionIds);
  Set<String> homeHidden = {};

  /// Tamaño de tarjetas del Inicio: 0 compacto, 1 normal, 2 grande.
  int homeDensity = 1;

  /// Segundos de fundido entre canciones (0 = desactivado).
  double crossfadeSec = 0;

  /// Sin silencio entre canciones: la siguiente se prepara mientras
  /// termina la actual (un segundo reproductor toca el final).
  bool gapless = true;

  /// Motor de audio en Android: 'mpv' (por defecto) o 'exo' (ExoPlayer).
  /// Se aplica al volver a abrir Sonora.
  String audioEngine = 'mpv';

  /// Motor que rescató canciones cuando el elegido no podía con ellas en
  /// este equipo: se empieza por él hasta la próxima versión de Sonora.
  String? engineLearned;
  String get startEngine => engineLearned ?? audioEngine;

  void learnEngine(String? v) {
    engineLearned = v == audioEngine ? null : v;
    if (engineLearned == null) {
      _p.remove('engineLearned');
    } else {
      _p.setString('engineLearned', '$kBuild:$v');
    }
    notifyListeners();
  }

  /// Canal de actualizaciones: true = beta (pruebas antes que el resto).
  bool betaChannel = false;

  /// Estilo de la pantalla de reproducción ('original', 'futurista'…).
  String playerSkin = 'original';

  /// El estilo del reproductor se usa en toda la app (fondo animado,
  /// colores, letra y tarjetas), no solo en la pantalla de reproducción.
  bool appSkin = true;

  /// Cuánto se oscurece (o aclara) el fondo animado detrás de la app.
  double skinDim = 0.5;

  /// Tamaño de la letra de toda la app (1 = normal).
  double textScale = 1.0;

  /// Tipo de equipo elegido: 'auto' (detectar), 'phone', 'tablet' o 'tv'.
  /// Decide el diseño y qué versión baja la autoactualización.
  String deviceForm = 'auto';

  /// Personalización de cada estilo: {skin: {color, motion, viz, variant}}.
  Map<String, Map<String, dynamic>> skinOpts = {};

  /// Estilo propio en uso (id de la tabla skins; '' = uno de Sonora). Sus
  /// opciones van en [skinOpts] con ese id, sin tocar las del original.
  String ownSkin = '';
  String get optsKey => ownSkin.isEmpty ? playerSkin : ownSkin;

  /// Modo inmersivo: fondo animado con los colores de la portada.
  bool immersive = false;

  /// Vibración corta al dar favorito, encolar o cambiar de pista.
  bool haptics = true;

  /// Token de ListenBrainz (vacío = no se envían escuchas).
  String listenBrainzToken = '';

  /// Última compilación cuyas novedades ya se mostraron.
  int lastSeenBuild = 0;

  /// Primer uso (ms) y respuesta de la encuesta (-1 = sin responder).
  int firstRun = 0;
  int survey = -1;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    quality = AudioQuality.values[_p.getInt('quality') ?? 0];
    mobileQuality = AudioQuality.values[_p.getInt('mobileQuality') ?? 1];
    audioCacheMb = _p.getInt('audioCacheMb') ?? -1;
    smartFade = _p.getBool('smartFade') ?? true;
    skipSilence = _p.getBool('skipSilence') ?? true;
    albumGain = _p.getBool('albumGain') ?? true;
    idleStop = _p.getBool('idleStop') ?? true;
    batterySaver = _p.getBool('batterySaver') ?? true;
    Power.enabled = batterySaver;
    downloadQuality = AudioQuality.values[_p.getInt('dlQuality') ?? 0];
    autoDownload = _p.getBool('autoDl') ?? true;
    autoDownloadWifi = _p.getBool('autoDlWifi') ?? true;
    _autoDownloadMb = _p.getInt('autoDlMb') ?? 0;
    themeMode = ThemeMode.values[_p.getInt('theme') ?? ThemeMode.dark.index];
    eqPreset = _p.getString('eq') ?? 'Automático';
    if (!eqPresets.containsKey(eqPreset)) eqPreset = 'Plano';
    normalize = _p.getBool('normalize') ?? true;
    showLyrics = _p.getBool('lyrics') ?? true;
    playerLayout =
        _p.getString('playerLayout') ?? (showLyrics ? 'letra' : 'clasico');
    onboarded = _p.getBool('onboarded') ?? false;
    accent = _p.getInt('accent') ?? accent;
    pureBlack = _p.getBool('pureBlack') ?? false;
    dynamicColor = _p.getBool('dynamicColor') ?? true;
    boostDb = (_p.getDouble('boostDb') ?? 0).clamp(0, 6).toDouble();
    nightMode = _p.getBool('nightMode') ?? false;
    genres = _p.getStringList('genres') ?? [];
    geminiKey = await Secrets.load(_p, 'geminiKey');
    spotifyId = await Secrets.load(_p, 'spotifyId');
    spotifySecret = await Secrets.load(_p, 'spotifySecret');
    enhance = _p.getBool('enhance') ?? false;
    autoEqAi = _p.getBool('autoEqAi') ?? true;
    output = _p.getString('output') ?? 'auto';
    final ce = _p.getStringList('customEq');
    if (ce != null && ce.length == 10) customEq = ce.map(double.parse).toList();
    speed = _p.getDouble('speed') ?? 1.0;
    pitch = _p.getDouble('pitch') ?? 0;
    width = _p.getDouble('width') ?? 0;
    crossfeed = _p.getBool('crossfeed') ?? false;
    pureMode = _p.getBool('pureMode') ?? false;
    final ho = _p.getStringList('homeOrder') ?? const [];
    homeOrder = [
      // «Para ahora» (v1.24) va arriba aunque el orden sea anterior.
      if (!ho.contains('now')) 'now',
      ...ho.where(homeSectionIds.contains),
      ...homeSectionIds.where((e) => e != 'now' && !ho.contains(e)),
    ];
    homeHidden = (_p.getStringList('homeHidden') ?? const []).toSet();
    homeDensity = (_p.getInt('homeDensity') ?? 1).clamp(0, 2);
    haptics = _p.getBool('haptics') ?? true;
    crossfadeSec = (_p.getDouble('crossfade') ?? 0).clamp(0, 12).toDouble();
    gapless = _p.getBool('gapless') ?? true;
    audioEngine = _p.getString('audioEngine') ?? 'mpv';
    // Con cada versión se vuelve a probar el motor elegido.
    final learned = _p.getString('engineLearned')?.split(':');
    engineLearned = learned?.length == 2 && learned![0] == '$kBuild'
        ? learned[1]
        : null;
    betaChannel = _p.getBool('betaChannel') ?? false;
    playerSkin = _p.getString('playerSkin') ?? 'original';
    ownSkin = _p.getString('ownSkin') ?? '';
    deviceForm = _p.getString('deviceForm') ?? 'auto';
    appSkin = _p.getBool('appSkin') ?? true;
    skinDim = _p.getDouble('skinDim') ?? 0.5;
    textScale = _p.getDouble('textScale') ?? 1.0;
    DeviceInfo.choice = deviceForm;
    immersive = _p.getBool('immersive') ?? false;
    try {
      skinOpts = {
        for (final e
            in (jsonDecode(_p.getString('skinOpts') ?? '{}') as Map).entries)
          '${e.key}': (e.value as Map).cast<String, dynamic>(),
      };
    } catch (_) {
      skinOpts = {};
    }
    Haptics.enabled = haptics;
    listenBrainzToken = await Secrets.load(_p, 'lbToken');
    survey = _p.getInt('survey') ?? -1;
    lastSeenBuild = _p.getInt('lastSeenBuild') ?? 0;
    firstRun = _p.getInt('firstRun') ?? 0;
    if (firstRun == 0) {
      firstRun = DateTime.now().millisecondsSinceEpoch;
      _p.setInt('firstRun', firstRun);
    }
    style = AppStyle
        .values[(_p.getInt('style') ?? 0).clamp(0, AppStyle.values.length - 1)];
  }

  /// Ajustes que pertenecen a cada persona (plan 2 · 06.21): estilo,
  /// diseño del reproductor, color, ecualizador y tamaño de letra.
  static const perProfileKeys = [
    'playerSkin',
    'ownSkin',
    'skinOpts',
    'playerLayout',
    'lyrics',
    'eq',
    'customEq',
    'accent',
    'pureBlack',
    'appSkin',
    'immersive',
    'style',
    'skinDim',
    'textScale',
  ];

  /// Valores actuales de [perProfileKeys] (JSON por clave).
  Map<String, String> profileSnapshot() => {
    for (final k in perProfileKeys)
      if (_p.containsKey(k)) k: jsonEncode(_p.get(k)),
  };

  /// Aplica los ajustes guardados de una persona. Sin datos (perfil
  /// nuevo) se conservan los actuales.
  Future<void> applyProfile(Map<String, String> m) async {
    if (m.isEmpty) return;
    for (final e in m.entries) {
      if (!perProfileKeys.contains(e.key)) continue;
      final v = jsonDecode(e.value);
      switch (v) {
        case final bool b:
          await _p.setBool(e.key, b);
        case final int i:
          await _p.setInt(e.key, i);
        case final double d:
          await _p.setDouble(e.key, d);
        case final String t:
          await _p.setString(e.key, t);
        case final List l:
          await _p.setStringList(e.key, l.map((x) => '$x').toList());
      }
    }
    await load();
    notifyListeners();
  }

  void setAutoEqAi(bool v) => _set(() {
    autoEqAi = v;
    _p.setBool('autoEqAi', v);
  });
  void setOutput(String v) => _set(() {
    output = v;
    _p.setString('output', v);
  });
  void setAutoGains(String label, List<double> g) => _set(() {
    autoLabel = label;
    autoGains = g;
  });
  void setEnhance(bool v) => _set(() {
    enhance = v;
    _p.setBool('enhance', v);
  });
  void setCustomBand(int i, double g) => _set(() {
    if (eqPreset != 'Personalizado') customEq = List.of(eqGains);
    customEq[i] = g;
    eqPreset = 'Personalizado';
    _p.setString('eq', eqPreset);
    _p.setStringList('customEq', customEq.map((e) => '$e').toList());
  });

  /// Ganancias activas del ecualizador.
  List<double> get eqGains => eqPreset == 'Personalizado'
      ? customEq
      : eqPreset == 'Automático'
      ? autoGains
      : eqPresets[eqPreset]!;

  void setSpotifyApp(String id, String secret) => _set(() {
    spotifyId = id.trim();
    spotifySecret = secret.trim();
    Secrets.save(_p, 'spotifyId', spotifyId);
    Secrets.save(_p, 'spotifySecret', spotifySecret);
  });
  void setGeminiKey(String v) => _set(() {
    geminiKey = v.trim();
    Secrets.save(_p, 'geminiKey', geminiKey);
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

  void setHomeOrder(List<String> v) => _set(() {
    homeOrder = v;
    _p.setStringList('homeOrder', v);
  });
  void toggleHomeSection(String id, bool visible) => _set(() {
    visible ? homeHidden.remove(id) : homeHidden.add(id);
    _p.setStringList('homeHidden', homeHidden.toList());
  });
  void setHomeDensity(int v) => _set(() {
    homeDensity = v;
    _p.setInt('homeDensity', v);
  });
  void setCrossfade(double v) => _set(() {
    crossfadeSec = v;
    _p.setDouble('crossfade', v);
  });
  void setPlayerSkin(String v) => _set(() {
    playerSkin = v;
    ownSkin = '';
    _p.setString('playerSkin', v);
    _p.setString('ownSkin', '');
  });

  /// Pone un estilo guardado por el usuario.
  void useOwnSkin(String id, String base, Map<String, dynamic> opts) =>
      _set(() {
        playerSkin = base;
        ownSkin = id;
        skinOpts[id] = {...opts};
        _p.setString('playerSkin', base);
        _p.setString('ownSkin', id);
        _p.setString('skinOpts', jsonEncode(skinOpts));
      });

  /// Olvida las opciones de un estilo propio borrado.
  void forgetOwnSkin(String id) => _set(() {
    skinOpts.remove(id);
    if (ownSkin == id) ownSkin = '';
    _p.setString('ownSkin', ownSkin);
    _p.setString('skinOpts', jsonEncode(skinOpts));
  });

  void setSkinDim(double v) => _set(() {
    skinDim = v;
    _p.setDouble('skinDim', v);
  });
  void setTextScale(double v) => _set(() {
    textScale = v;
    _p.setDouble('textScale', v);
  });

  void setAppSkin(bool v) => _set(() {
    appSkin = v;
    _p.setBool('appSkin', v);
  });

  void setDeviceForm(String v) => _set(() {
    deviceForm = v;
    DeviceInfo.choice = v;
    _p.setString('deviceForm', v);
  });

  void setImmersive(bool v) => _set(() {
    immersive = v;
    _p.setBool('immersive', v);
  });

  /// Cambia una opción ([key]: color, motion, viz, variant) de un estilo.
  void setSkinOpt(String skin, String key, Object? value) => _set(() {
    final m = skinOpts.putIfAbsent(skin, () => {});
    value == null ? m.remove(key) : m[key] = value;
    _p.setString('skinOpts', jsonEncode(skinOpts));
  });

  void setBetaChannel(bool v) => _set(() {
    betaChannel = v;
    _p.setBool('betaChannel', v);
  });
  void setGapless(bool v) => _set(() {
    gapless = v;
    _p.setBool('gapless', v);
  });
  void setHaptics(bool v) => _set(() {
    haptics = v;
    Haptics.enabled = v;
    _p.setBool('haptics', v);
  });
  void setListenBrainzToken(String v) => _set(() {
    listenBrainzToken = v.trim();
    Secrets.save(_p, 'lbToken', listenBrainzToken);
  });
  void markBuildSeen(int b) {
    lastSeenBuild = b;
    _p.setInt('lastSeenBuild', b);
  }

  void setPlayerLayout(String v) {
    playerLayout = v;
    showLyrics = v == 'letra';
    _p.setString('playerLayout', v);
    _p.setBool('lyrics', showLyrics);
    notifyListeners();
  }

  void setAudioEngine(String v) {
    audioEngine = v;
    engineLearned = null;
    _p.remove('engineLearned');
    _p.setString('audioEngine', v);
    notifyListeners();
  }

  void answerSurvey(int v) => _set(() {
    survey = v;
    _p.setInt('survey', v);
  });

  /// La encuesta aparece una sola vez, tras 7 días de uso.
  bool get showSurvey =>
      survey < 0 &&
      DateTime.now().millisecondsSinceEpoch - firstRun >
          const Duration(days: 7).inMilliseconds;

  void resetHome() => _set(() {
    homeOrder = List.of(homeSectionIds);
    homeHidden = {};
    homeDensity = 1;
    _p.remove('homeOrder');
    _p.remove('homeHidden');
    _p.remove('homeDensity');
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

  void setMobileQuality(AudioQuality q) => _set(() {
    mobileQuality = q;
    _p.setInt('mobileQuality', q.index);
  });
  void setAudioCacheMb(int mb) => _set(() {
    audioCacheMb = mb;
    _p.setInt('audioCacheMb', mb);
  });
  void setSmartFade(bool v) => _set(() {
    smartFade = v;
    _p.setBool('smartFade', v);
  });
  void setSkipSilence(bool v) => _set(() {
    skipSilence = v;
    _p.setBool('skipSilence', v);
  });
  void setAlbumGain(bool v) => _set(() {
    albumGain = v;
    _p.setBool('albumGain', v);
  });
  void setBatterySaver(bool v) => _set(() {
    batterySaver = v;
    Power.enabled = v;
    _p.setBool('batterySaver', v);
    unawaited(Power.check());
  });
  void setIdleStop(bool v) => _set(() {
    idleStop = v;
    _p.setBool('idleStop', v);
  });

  void setDownloadQuality(AudioQuality q) {
    downloadQuality = q;
    _p.setInt('dlQuality', q.index);
    notifyListeners();
  }

  void setAutoDownload(bool v) {
    autoDownload = v;
    _p.setBool('autoDl', v);
    notifyListeners();
  }

  void setAutoDownloadWifi(bool v) {
    autoDownloadWifi = v;
    _p.setBool('autoDlWifi', v);
    notifyListeners();
  }

  void setAutoDownloadMb(int mb) {
    _autoDownloadMb = mb;
    _p.setInt('autoDlMb', mb);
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

  void setShowLyrics(bool v) => setPlayerLayout(
    v ? 'letra' : (playerLayout == 'letra' ? 'clasico' : playerLayout),
  );

  /// Cadena de filtros de audio para mpv (propiedad `af`).
  /// Las builds de libmpv de media_kit (Android y Windows) solo incluyen el
  /// filtro `equalizer` de FFmpeg; cualquier otro rompe la reproducción.
  /// Por eso todo el procesamiento se arma con ecualizadores paramétricos.
  String get audioFilters {
    if (pureMode) return '';
    final gains = eqGains;
    final bands = <(int, double, double)>[]; // (Hz, ancho en octavas, dB)
    for (var i = 0; i < eqBands.length; i++) {
      bands.add((eqBands[i], 1.0, gains[i]));
    }
    // Realce: curva "loudness" suave (más cuerpo y brillo a volumen bajo).
    if (enhance) {
      bands.addAll([(45, 1.2, 3), (11000, 1.5, 2.5), (3000, 1.0, -0.5)]);
    }
    // Modo noche: menos graves profundos y agudos punzantes, voces al frente.
    if (nightMode) {
      bands.addAll([(50, 1.0, -5), (2500, 1.5, 3), (9000, 1.5, -3)]);
    }
    return [
      for (final (f, w, g) in bands)
        if (g != 0)
          'lavfi=[equalizer=f=$f:width_type=o:w=$w:g=${g.toStringAsFixed(1)}]',
    ].join(',');
  }

  /// Volumen de mpv (100 = normal). El preamplificador sube hasta +6 dB.
  double get mpvVolume =>
      pureMode ? 100 : 100 * math.pow(10, boostDb.clamp(0, 6) / 20).toDouble();
}
