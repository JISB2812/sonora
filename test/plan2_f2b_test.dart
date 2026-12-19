import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/audio_focus.dart';

void main() {
  test('interrupciones: pausa y retoma solo lo pasajero', () {
    expect(AudioFocus.decide(AudioInterruptionType.pause, true), (true, true));
    expect(AudioFocus.decide(AudioInterruptionType.pause, false), (
      false,
      false,
    ));
    expect(AudioFocus.decide(AudioInterruptionType.unknown, true), (
      true,
      false,
    ));
    expect(AudioFocus.decide(AudioInterruptionType.duck, true), (false, false));
  });
}
