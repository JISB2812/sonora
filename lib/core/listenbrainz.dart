import 'dart:convert';

import 'package:http/http.dart' as http;

import 'diag.dart';
import 'models.dart';
import 'outbox.dart';

/// Envío opcional de escuchas a ListenBrainz (gratis, abierto, solo token).
class ListenBrainz {
  /// Cola para lo que no se pudo enviar (se pone en main).
  static Outbox? outbox;

  /// Anota la escucha; si no hay red, queda pendiente y sale después con la
  /// hora en que sonó de verdad.
  static Future<void> submit(String token, Track t, DateTime startedAt) async {
    if (token.isEmpty || !t.isSong) return;
    if (await _send(token, t, startedAt) == Sent.retry) {
      outbox?.failed(
        'escucha',
        jsonEncode({'t': t.toJson(), 'at': startedAt.millisecondsSinceEpoch}),
      );
    }
  }

  /// Envía una escucha guardada en la cola.
  static Future<Sent> resend(String token, String payload) async {
    if (token.isEmpty) return Sent.drop; // desconectó la cuenta
    final j = jsonDecode(payload) as Map;
    return _send(
      token,
      Track.fromJson((j['t'] as Map).cast<String, dynamic>()),
      DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
    );
  }

  static Future<Sent> _send(String token, Track t, DateTime startedAt) async {
    try {
      final res = await http
          .post(
            Uri.https('api.listenbrainz.org', '/1/submit-listens'),
            headers: {
              'Authorization': 'Token $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'listen_type': 'single',
              'payload': [
                {
                  'listened_at': startedAt.millisecondsSinceEpoch ~/ 1000,
                  'track_metadata': {
                    'artist_name': t.artist,
                    'track_name': t.title,
                    'additional_info': {
                      'media_player': 'Sonora',
                      'origin_url': 'https://music.youtube.com/watch?v=${t.id}',
                      if (t.durationSec > 0) 'duration': t.durationSec,
                    },
                  },
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) return Sent.done;
      Diag.log('ListenBrainz: HTTP ${res.statusCode}');
      return res.statusCode >= 500 || res.statusCode == 429
          ? Sent.retry
          : Sent.drop;
    } catch (e) {
      Diag.log('ListenBrainz: $e');
      return Sent.retry;
    }
  }

  /// Verifica un token; devuelve el nombre de usuario o null.
  static Future<String?> validate(String token) async {
    try {
      final res = await http
          .get(
            Uri.https('api.listenbrainz.org', '/1/validate-token'),
            headers: {'Authorization': 'Token $token'},
          )
          .timeout(const Duration(seconds: 15));
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      return j['valid'] == true ? j['user_name'] as String? : null;
    } catch (_) {
      return null;
    }
  }
}
