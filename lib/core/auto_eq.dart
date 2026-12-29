import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'settings.dart';

/// Ecualizador automático: elige una curva según el estilo de la canción
/// y la compensa según dónde se escucha (auriculares, parlante, TV).
/// Con la IA activada, Gemini propone la curva para cada canción (con caché).
class AutoEq {
  /// Palabras clave → preset. Se revisan título y artista.
  static const _rules = <(List<String>, String)>[
    (
      [
        'reggaeton',
        'reggaetón',
        'perreo',
        'dembow',
        'bad bunny',
        'karol g',
        'feid',
        'daddy yankee',
        'j balvin',
        'ozuna',
        'anuel',
        'rauw',
      ],
      'Reggaetón',
    ),
    (
      [
        'trap',
        'hip hop',
        'hip-hop',
        'rap ',
        'freestyle',
        'bzrp',
        'duki',
        'drake',
        'eminem',
        'kendrick',
      ],
      'Hip hop',
    ),
    (
      [
        'remix',
        'edm',
        'house',
        'techno',
        'electro',
        'dj ',
        'avicii',
        'david guetta',
        'calvin harris',
        'martin garrix',
        'tiësto',
      ],
      'Electrónica',
    ),
    (
      [
        'rock',
        'metal',
        'punk',
        'soda stereo',
        'queen',
        'ac/dc',
        'nirvana',
        'guns n',
        'metallica',
        'foo fighters',
        'maná',
        'heroes del silencio',
      ],
      'Rock',
    ),
    (
      [
        'acoustic',
        'acústic',
        'unplugged',
        'en vivo',
        'live',
        'sesión',
        'session',
        'guitarra',
      ],
      'Acústico',
    ),
    (['jazz', 'swing', 'bossa', 'blues', 'saxo'], 'Jazz'),
    (
      [
        'piano',
        'sinfon',
        'orquesta',
        'mozart',
        'beethoven',
        'bach',
        'chopin',
        'vivaldi',
        'clásica',
        'classical',
      ],
      'Clásica',
    ),
    (['podcast', 'entrevista', 'charla', 'audiolibro', 'episodio'], 'Podcast'),
    (
      [
        'balada',
        'bolero',
        'romántic',
        'pablo alborán',
        'alboran',
        'luis miguel',
        'camilo sesto',
        'sin bandera',
        'ricardo arjona',
        'reik',
      ],
      'Voz',
    ),
    (
      [
        'lofi',
        'lo-fi',
        'chill',
        'relax',
        'estudiar',
        'sleep',
        'dormir',
        'ambient',
      ],
      'Hi-Fi claro',
    ),
    (['cumbia', 'salsa', 'bachata', 'merengue', 'vallenato'], 'Pop'),
  ];

  static const _genreToPreset = {
    'Reggaetón': 'Reggaetón',
    'Trap': 'Hip hop',
    'Hip hop': 'Hip hop',
    'Electrónica': 'Electrónica',
    'Rock': 'Rock',
    'Metal': 'Rock',
    'Jazz': 'Jazz',
    'Clásica': 'Clásica',
    'Baladas': 'Voz',
    'Lo-fi': 'Hi-Fi claro',
    'Pop': 'Pop',
    'Pop latino': 'Pop',
    'K-pop': 'Pop',
    'Indie': 'Acústico',
  };

  /// Compensación por salida (se suma a la curva del estilo).
  static const _output = <String, List<double>>{
    // Parlante de celular: sin sub-graves (distorsionan), más medios.
    'speaker': [-6, -4, -1, 1, 2, 2, 1, 0, 0, 0],
    // Auriculares: curva suave tipo "Harman".
    'headphones': [2, 2, 1, 0, -1, 0, 1, 1, 0, -1],
    // TV: algo de presencia en la voz.
    'tv': [1, 1, 0, 0, 1, 2, 2, 1, 0, 0],
  };

  static String outputLabel(String o) => switch (o) {
    'speaker' => 'parlante',
    'headphones' => 'auriculares',
    'tv' => 'TV',
    _ => 'salida general',
  };

  /// Estilo que se deduce del título y el artista, o null.
  static String? styleOf(Track t) {
    final text = ' ${t.title} ${t.artist} '.toLowerCase();
    for (final (words, p) in _rules) {
      if (words.any(text.contains)) return p;
    }
    return null;
  }

  /// Curva por reglas (instantánea, sin internet).
  static (String, List<double>) byRules(Track t, Settings s, String output) {
    String? preset = styleOf(t);
    preset ??= s.genres
        .map((g) => _genreToPreset[g])
        .whereType<String>()
        .firstOrNull;
    preset ??= 'Hi-Fi claro';
    return (preset, _withOutput(eqPresets[preset]!, output));
  }

  static (String, List<double>) preset(String name, String output) =>
      (name, _withOutput(eqPresets[name]!, output));

  static List<double> _withOutput(List<double> base, String output) {
    final comp = _output[output];
    return [
      for (var i = 0; i < base.length; i++)
        (base[i] + (comp?[i] ?? 0)).clamp(-10, 10).toDouble(),
    ];
  }

  /// Curva propuesta por Gemini para esta canción (o null si no hay IA).
  static Future<(String, List<double>)?> byAi(
    Track t,
    String apiKey,
    String output,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'aieq:${t.id}';
    final cached = prefs.getString(key);
    Map<String, dynamic>? data;
    if (cached != null) {
      data = jsonDecode(cached) as Map<String, dynamic>;
    } else {
      final prompt =
          'Eres ingeniero de mastering. Para la canción "${t.title}" de "${t.artist}", '
          'deduce su género y propone una ecualización sutil que mejore su calidad percibida '
          '(claridad, cuerpo, sin estridencia). Bandas: 31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000 Hz. '
          'Ganancias entre -6 y +6 dB. Responde "genre" (en español, 1-2 palabras) y "gains" (10 números).';
      for (final model in ['gemini-flash-lite-latest', 'gemini-flash-latest']) {
        try {
          final res = await http
              .post(
                Uri.parse(
                  'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
                ),
                headers: {
                  'Content-Type': 'application/json',
                  'x-goog-api-key': apiKey,
                },
                body: jsonEncode({
                  'contents': [
                    {
                      'role': 'user',
                      'parts': [
                        {'text': prompt},
                      ],
                    },
                  ],
                  'generationConfig': {
                    'temperature': 0.2,
                    'responseMimeType': 'application/json',
                    'responseSchema': {
                      'type': 'OBJECT',
                      'properties': {
                        'genre': {'type': 'STRING'},
                        'gains': {
                          'type': 'ARRAY',
                          'items': {'type': 'NUMBER'},
                        },
                      },
                      'required': ['genre', 'gains'],
                    },
                  },
                }),
              )
              .timeout(const Duration(seconds: 15));
          if (res.statusCode != 200) continue;
          final body = jsonDecode(utf8.decode(res.bodyBytes));
          final text =
              body['candidates']?[0]?['content']?['parts']?[0]?['text'];
          if (text is! String) continue;
          data = jsonDecode(text) as Map<String, dynamic>;
          await prefs.setString(key, text);
          break;
        } catch (_) {}
      }
    }
    if (data == null) return null;
    final gains = (data['gains'] as List? ?? const [])
        .whereType<num>()
        .map((e) => e.toDouble().clamp(-6, 6).toDouble())
        .toList();
    if (gains.length != 10) return null;
    return ('${data['genre'] ?? 'IA'} (IA)', _withOutput(gains, output));
  }
}
