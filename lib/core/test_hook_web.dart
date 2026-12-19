import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'models.dart';
import 'player_controller.dart';

/// Gancho de pruebas automáticas (solo web con --dart-define=SONORA_TEST=true):
/// window.sonoraTest('play:[urls]'), 'history:[…]' y 'state'.
void installTestHook(PlayerController p) {
  String run(String cmd) {
    if (cmd.startsWith('play:')) {
      final urls = (jsonDecode(cmd.substring(5)) as List).cast<String>();
      p.playList([
        for (var i = 0; i < urls.length; i++)
          Track(
            id: 't$i',
            title: 'Prueba $i',
            artist: 'Test',
            url: urls[i],
            durationSec: 35,
          ),
      ]);
      return 'ok';
    }
    if (cmd.startsWith('history:')) {
      // Historial de ejemplo para capturas: [{id,title,artist}, …].
      for (final m in (jsonDecode(cmd.substring(8)) as List).reversed) {
        p.library.addToHistory(
          Track(
            id: m['id'] as String,
            title: m['title'] as String,
            artist: m['artist'] as String,
          ),
        );
      }
      return 'ok';
    }
    if (cmd.startsWith('seek:')) {
      p.seek(Duration(milliseconds: int.parse(cmd.substring(5))));
      return 'ok';
    }
    return jsonEncode({
      'index': p.index,
      'pos': p.position.inMilliseconds,
      'dur': p.duration.inMilliseconds,
      'playing': p.playing,
      'tail': p.tailPlaying,
    });
  }

  globalContext.setProperty(
    'sonoraTest'.toJS,
    ((JSString c) => run(c.toDart).toJS).toJS,
  );
}
