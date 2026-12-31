import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('valores rotos o fuera de rango no cierran la app (05.53)', () async {
    SharedPreferences.setMockInitialValues({
      'quality': 99,
      'theme': -3,
      'speed': 40.0,
      'pitch': 'alto',
      'textScale': 9.0,
      'customEq': ['1', 'x', '2', '3', '4', '5', '6', '7', '8', '9'],
      'haptics': 'sí',
      'homeDensity': 7,
    });
    final s = Settings();
    await s.load();
    expect(s.quality, AudioQuality.values[0]);
    expect(s.themeMode, ThemeMode.dark);
    expect(s.speed, 2);
    expect(s.pitch, 0);
    expect(s.textScale, 1.4);
    expect(s.customEq.length, 10);
    expect(s.haptics, isTrue);
    expect(s.homeDensity, 2);
    expect(s.fixed, isNotEmpty);
  });

  test('valores buenos se leen igual que antes', () async {
    SharedPreferences.setMockInitialValues({
      'quality': 1,
      'speed': 1.25,
      'pitch': 2,
      'customEq': List.filled(10, '1.5'),
    });
    final s = Settings();
    await s.load();
    expect(s.quality, AudioQuality.values[1]);
    expect(s.speed, 1.25);
    expect(s.pitch, 2);
    expect(s.customEq.first, 1.5);
    expect(s.fixed, isEmpty);
  });
}
