import 'dart:convert';

import 'package:http/http.dart' as http;

import 'library.dart';
import 'models.dart';
import 'music_source.dart';
import 'player_controller.dart';

/// Resultado del asistente: un título para la lista y las canciones halladas.
class AssistantResult {
  const AssistantResult(
    this.title,
    this.message,
    this.tracks, {
    this.done = const [],
  });
  final String title;
  final String message;
  final List<Track> tracks;

  /// Acciones que el asistente ya hizo en la app ("Pausé la música").
  final List<String> done;
}

/// Llamada a una herramienta pedida por Gemini.
class AssistantCall {
  const AssistantCall(this.name, this.args);
  final String name;
  final Map<String, dynamic> args;
}

/// Lo que el asistente puede hacer en la app.
abstract class AssistantHost {
  /// favorites, history, most_played o playlist (con [playlist]).
  Future<String> playMine(String source, String? playlist);
  Future<String> playArtist(String artist);

  /// pause, resume, next, previous, shuffle_on, shuffle_off, sleep_timer.
  Future<String> control(String action, int? minutes);
  String savePlaylist(String name, List<Track> tracks);
}

/// Herramientas (function calling) que se ofrecen a Gemini.
const assistantTools = [
  {
    'functionDeclarations': [
      {
        'name': 'play_songs',
        'description': 'Arma y reproduce una lista de canciones reales que existen en YouTube Music.',
        'parameters': {
          'type': 'OBJECT',
          'properties': {
            'title': {
              'type': 'STRING',
              'description': 'Nombre corto para la lista',
            },
            'message': {
              'type': 'STRING',
              'description': 'Frase breve para el usuario',
            },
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
            'save_as_playlist': {
              'type': 'BOOLEAN',
              'description':
                  'true si el usuario pidió guardar o crear la lista',
            },
          },
          'required': ['title', 'message', 'songs'],
        },
      },
      {
        'name': 'play_my_music',
        'description': 'Reproduce música guardada del usuario: favoritos, historial, lo más escuchado o una de sus listas.',
        'parameters': {
          'type': 'OBJECT',
          'properties': {
            'source': {
              'type': 'STRING',
              'enum': ['favorites', 'history', 'most_played', 'playlist'],
            },
            'playlist': {
              'type': 'STRING',
              'description': 'Nombre de la lista si source es playlist',
            },
          },
          'required': ['source'],
        },
      },
      {
        'name': 'play_artist',
        'description': 'Reproduce las canciones más populares de un artista.',
        'parameters': {
          'type': 'OBJECT',
          'properties': {
            'artist': {'type': 'STRING'},
          },
          'required': ['artist'],
        },
      },
      {
        'name': 'control_player',
        'description': 'Controla la reproducción: pausar, seguir, siguiente, anterior, aleatorio o temporizador para dormir.',
        'parameters': {
          'type': 'OBJECT',
          'properties': {
            'action': {
              'type': 'STRING',
              'enum': [
                'pause',
                'resume',
                'next',
                'previous',
                'shuffle_on',
                'shuffle_off',
                'sleep_timer',
              ],
            },
            'minutes': {
              'type': 'INTEGER',
              'description': 'Minutos para sleep_timer',
            },
          },
          'required': ['action'],
        },
      },
      {
        'name': 'reply',
        'description': 'Responde con texto cuando no hay que reproducir ni controlar nada (preguntas sobre música).',
        'parameters': {
          'type': 'OBJECT',
          'properties': {
            'message': {'type': 'STRING'},
          },
          'required': ['message'],
        },
      },
    ],
  },
];

/// Extrae las llamadas a herramientas (o el texto) de una respuesta.
(List<AssistantCall>, String) parseAssistantResponse(
  Map<String, dynamic> body,
) {
  final parts = body['candidates']?[0]?['content']?['parts'];
  final calls = <AssistantCall>[];
  final text = StringBuffer();
  if (parts is List) {
    for (final p in parts) {
      if (p is! Map) continue;
      final fc = p['functionCall'];
      if (fc is Map && fc['name'] is String) {
        calls.add(
          AssistantCall(
            fc['name'] as String,
            ((fc['args'] as Map?) ?? const {}).cast<String, dynamic>(),
          ),
        );
      } else if (p['text'] is String) {
        text.write(p['text']);
      }
    }
  }
  return (calls, text.toString().trim());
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
            'tools': assistantTools,
            'toolConfig': {
              'functionCallingConfig': {'mode': 'ANY'},
            },
            'generationConfig': {'temperature': 0.9},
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
    if (body is! Map<String, dynamic> || body['candidates'] == null) {
      throw const AssistantException('Gemini no respondió.');
    }
    return body;
  }

  /// Pide a Gemini lo que el usuario quiera: armar una lista, poner su
  /// música, un artista o controlar la reproducción (function calling).
  Future<AssistantResult> ask(
    String request, {
    required String apiKey,
    AssistantHost? host,
    List<String> topArtists = const [],
    List<String> genres = const [],
    List<Track> recent = const [],
    List<String> playlists = const [],
    int count = 20,
    void Function(String status)? onStatus,
  }) async {
    onStatus?.call('Pensando…');
    final prompt =
        '''
Eres el asistente musical de la app Sonora. El usuario pide: "$request".
Usa SIEMPRE una herramienta. Si pide música nueva usa play_songs con $count
canciones reales de YouTube Music (orden para escuchar seguido, sin repetir).
Si pide algo suyo (favoritos, lo que más escucha, una de sus listas) usa
play_my_music. Para pausar, saltar, aleatorio o dormir usa control_player.
Responde en español, con tuteo y frases cortas.
Gustos del usuario (úsalos solo si la petición es ambigua):
- Artistas más escuchados: ${topArtists.take(8).join(', ')}
- Géneros favoritos: ${genres.join(', ')}
- Escuchó hace poco: ${recent.take(8).map((t) => '${t.title} - ${t.artist}').join('; ')}
- Sus listas: ${playlists.take(20).join(', ')}''';
    AssistantException? last;
    Map<String, dynamic>? body;
    for (final m in models) {
      try {
        body = await _generate(apiKey, m, prompt);
        break;
      } on AssistantException catch (e) {
        last = e;
        // Solo cambiamos de modelo si este no existe o está saturado.
        if (e.status != 404 && e.status != 503 && e.status != 429) rethrow;
      }
    }
    if (body == null) throw last ?? const AssistantException('Sin respuesta');
    final (calls, text) = parseAssistantResponse(body);
    if (calls.isEmpty) return AssistantResult('', text, const []);

    var title = '';
    var message = text;
    final tracks = <Track>[];
    final done = <String>[];
    for (final c in calls) {
      final a = c.args;
      switch (c.name) {
        case 'play_songs':
          title = (a['title'] as String?) ?? 'Tu lista';
          message = (a['message'] as String?) ?? message;
          tracks.addAll(
            await _find(
              (a['songs'] as List? ?? const []).whereType<Map>().take(count),
              onStatus,
            ),
          );
          if (a['save_as_playlist'] == true &&
              host != null &&
              tracks.isNotEmpty) {
            done.add(host.savePlaylist(title, tracks));
          }
        case 'play_my_music':
          if (host != null) {
            done.add(
              await host.playMine(
                (a['source'] as String?) ?? 'favorites',
                a['playlist'] as String?,
              ),
            );
          }
        case 'play_artist':
          if (host != null) {
            onStatus?.call('Buscando a ${a['artist']}…');
            done.add(await host.playArtist('${a['artist'] ?? ''}'));
          }
        case 'control_player':
          if (host != null) {
            done.add(
              await host.control(
                '${a['action'] ?? ''}',
                (a['minutes'] as num?)?.toInt(),
              ),
            );
          }
        case 'reply':
          message = (a['message'] as String?) ?? message;
      }
    }
    return AssistantResult(title, message, tracks, done: done);
  }

  /// Busca cada canción en el catálogo (en grupos de 5).
  Future<List<Track>> _find(
    Iterable<Map> songsIt,
    void Function(String status)? onStatus,
  ) async {
    final songs = songsIt.toList();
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
    return [
      for (final t in found)
        if (t != null && seen.add(t.id)) t,
    ];
  }
}

class AssistantException implements Exception {
  const AssistantException(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() => message;
}

/// Acciones reales del asistente sobre el reproductor y la biblioteca.
class AppAssistantHost implements AssistantHost {
  AppAssistantHost(this.player, this.library, this.source);
  final PlayerController player;
  final Library library;
  final MusicSource source;

  @override
  Future<String> playMine(String src, String? playlist) async {
    switch (src) {
      case 'history':
        if (library.history.isEmpty) return 'Todavía no hay historial.';
        await player.playList(List.of(library.history));
        return 'Puse lo que escuchaste hace poco.';
      case 'most_played':
        final l = library.mostPlayed;
        if (l.isEmpty) return 'Aún no sé qué es lo que más escuchas.';
        await player.playList(l);
        return 'Puse lo que más escuchas.';
      case 'playlist':
        final want = Library.fold(playlist ?? '');
        final p = library.playlists
            .where((p) => Library.fold(p.name).contains(want))
            .firstOrNull;
        if (p == null || p.tracks.isEmpty) {
          return 'No encontré la lista "${playlist ?? ''}".';
        }
        await player.playList(List.of(p.tracks));
        return 'Puse tu lista ${p.name}.';
      default:
        if (library.favorites.isEmpty) return 'Todavía no tienes favoritos.';
        await player.playList(List.of(library.favorites)..shuffle());
        return 'Puse tus favoritos en aleatorio.';
    }
  }

  @override
  Future<String> playArtist(String artist) async {
    final r = await source.shelf(artist);
    if (r.isEmpty) return 'No encontré a $artist.';
    await player.playList(r);
    return 'Puse lo más popular de $artist.';
  }

  @override
  Future<String> control(String action, int? minutes) async {
    switch (action) {
      case 'pause':
        await player.pause();
        return 'Pausé la música.';
      case 'resume':
        await player.play();
        return 'Sigue sonando.';
      case 'next':
        await player.next();
        return 'Pasé a la siguiente.';
      case 'previous':
        await player.previous();
        return 'Volví a la anterior.';
      case 'shuffle_on':
        if (!player.shuffle) player.toggleShuffle();
        return 'Aleatorio activado.';
      case 'shuffle_off':
        if (player.shuffle) player.toggleShuffle();
        return 'Aleatorio desactivado.';
      case 'sleep_timer':
        final m = (minutes ?? 30).clamp(1, 240);
        player.setSleepTimer(m);
        return 'La música se apaga en $m minutos.';
    }
    return 'No sé hacer eso todavía.';
  }

  @override
  String savePlaylist(String name, List<Track> tracks) {
    library.createPlaylist(name, tracks: List.of(tracks), source: 'IA');
    return 'Guardé la lista "$name".';
  }
}
