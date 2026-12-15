import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'music_source.dart';

/// Resultado del asistente: un título para la lista y las canciones halladas.
class AssistantResult {
  const AssistantResult(this.title, this.message, this.tracks);
  final String title;
  final String message;
  final List<Track> tracks;
}

/// Asistente musical con la API de Gemini (Google AI Studio).
/// La clave es del usuario y se guarda solo en este dispositivo.
class MusicAssistant {
  MusicAssistant(this.source);
  final MusicSource source;

  static const models = [
    'gemini-flash-latest',
    'gemini-flash-lite-latest',
    'gemini-2.5-flash',
  ];

  static const _schema = {
    'type': 'OBJECT',
    'properties': {
      'title': {'type': 'STRING'},
      'message': {'type': 'STRING'},
      'songs': {
        'type': 'ARRAY',
        'items': {
          'type': 'OBJECT',
          'properties': {
            'title': {'type': 'STRING'},
            'artist': {'type': 'STRING'},
          },
          'required': ['title', 'artist'],
        },
      },
    },
    'required': ['title', 'message', 'songs'],
  };

  Future<Map<String, dynamic>> _generate(
    String key,
    String model,
    String prompt,
  ) async {
    final res = await http
        .post(
          Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
          ),
          headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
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
              'temperature': 0.9,
              'responseMimeType': 'application/json',
              'responseSchema': _schema,
            },
          }),
        )
        .timeout(const Duration(seconds: 25));
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode != 200) {
      final err = body is Map ? body['error'] : null;
      final msg = err is Map ? err['message'] : null;
      throw AssistantException(
        res.statusCode == 400 || res.statusCode == 403
            ? 'Clave de Gemini inválida o sin permiso. Revísala en Ajustes.'
            : res.statusCode == 429
            ? 'Límite gratuito de Gemini alcanzado. Prueba en un rato.'
            : 'Gemini: ${msg ?? 'HTTP ${res.statusCode}'}',
        status: res.statusCode,
      );
    }
    final text =
        body['candidates']?[0]?['content']?['parts']?[0]?['text'] as String?;
    if (text == null) throw const AssistantException('Gemini no respondió.');
    return jsonDecode(text) as Map<String, dynamic>;
  }

  /// Pide a Gemini una lista según [request] y la busca en el catálogo.
  Future<AssistantResult> ask(
    String request, {
    required String apiKey,
    List<String> topArtists = const [],
    List<String> genres = const [],
    List<Track> recent = const [],
    int count = 20,
    void Function(String status)? onStatus,
  }) async {
    onStatus?.call('Pensando tu lista…');
    final prompt =
        '''
Eres el asistente musical de la app Sonora. El usuario pide: "$request".
Gustos del usuario (úsalos solo si la petición es ambigua):
- Artistas más escuchados: ${topArtists.take(8).join(', ')}
- Géneros favoritos: ${genres.join(', ')}
- Escuchó hace poco: ${recent.take(8).map((t) => '${t.title} - ${t.artist}').join('; ')}
Elige $count canciones reales que existan en YouTube Music y encajen con la petición
(orden pensado para escuchar seguido, sin repetir canciones). Responde en español:
"title" = nombre corto para la lista, "message" = una frase breve para el usuario,
"songs" = lista de {title, artist}.''';
    AssistantException? last;
    Map<String, dynamic>? data;
    for (final m in models) {
      try {
        data = await _generate(apiKey, m, prompt);
        break;
      } on AssistantException catch (e) {
        last = e;
        // Solo cambiamos de modelo si este no existe o está saturado.
        if (e.status != 404 && e.status != 503 && e.status != 429) rethrow;
      }
    }
    if (data == null) throw last ?? const AssistantException('Sin respuesta');

    final songs = (data['songs'] as List? ?? const [])
        .whereType<Map>()
        .take(count)
        .toList();
    // Buscamos en paralelo, en grupos de 5 para no saturar.
    final found = List<Track?>.filled(songs.length, null);
    var done = 0;
    for (var i = 0; i < songs.length; i += 5) {
      onStatus?.call('Buscando canciones $done/${songs.length}…');
      await Future.wait([
        for (var j = i; j < songs.length && j < i + 5; j++)
          () async {
            final s = songs[j];
            try {
              final r = await source
                  .shelf('${s['title']} ${s['artist']}')
                  .timeout(const Duration(seconds: 12));
              if (r.isNotEmpty) found[j] = r.first;
            } catch (_) {}
            done++;
          }(),
      ]);
    }
    final seen = <String>{};
    final tracks = [
      for (final t in found)
        if (t != null && seen.add(t.id)) t,
    ];
    return AssistantResult(
      (data['title'] as String?) ?? 'Tu lista',
      (data['message'] as String?) ?? '',
      tracks,
    );
  }
}

class AssistantException implements Exception {
  const AssistantException(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() => message;
}
