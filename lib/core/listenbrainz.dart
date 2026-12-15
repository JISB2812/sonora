import 'dart:convert';

import 'package:http/http.dart' as http;

import 'diag.dart';
import 'models.dart';

/// Envío opcional de escuchas a ListenBrainz (gratis, abierto, solo token).
class ListenBrainz {
  static Future<void> submit(String token, Track t, DateTime startedAt) async {
    if (token.isEmpty || !t.isSong) return;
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
      if (res.statusCode != 200) {
        Diag.log('ListenBrainz: HTTP ${res.statusCode}');
      }
    } catch (e) {
      Diag.log('ListenBrainz: $e');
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
