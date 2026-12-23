// 01.27: tocar una canción que ya se estaba preparando no la pide de nuevo.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/music_source.dart';
import 'package:sonora/core/settings.dart';

class _Slow extends MusicSource {
  final asked = <String>[];
  var gate = Completer<void>();
  bool fail = false;

  @override
  Future<AudioSource> resolveUrl(String id, AudioQuality quality) async {
    asked.add(id);
    await gate.future;
    if (fail) throw Exception('sin red');
    final exp = DateTime.now()
        .add(const Duration(hours: 5))
        .millisecondsSinceEpoch;
    return AudioSource(
      Uri.parse('http://audio.test/$id?expire=${exp ~/ 1000}'),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('el toque espera el pedido adelantado', () async {
    final s = _Slow()..prefetch('a', AudioQuality.high);
    final tap = s.audioUrl('a');
    s.gate.complete();
    expect((await tap).url.path, '/a');
    expect(s.asked, ['a']);
  });

  test('si el adelantado falla, el próximo toque vuelve a pedir', () async {
    final s = _Slow()
      ..fail = true
      ..prefetch('a', AudioQuality.high);
    final tap = s.audioUrl('a');
    s.gate.complete();
    await expectLater(tap, throwsException);
    s.fail = false;
    expect((await s.audioUrl('a')).url.path, '/a');
    expect(s.asked, ['a', 'a']);
  });
}
