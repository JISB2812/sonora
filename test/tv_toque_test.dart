import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/device_form.dart';
import 'package:sonora/ui/theme.dart';

void main() {
  tearDown(() => DeviceInfo.choice = 'auto');

  test('en la TV las filas miden al menos 56 dp (04.54)', () {
    DeviceInfo.choice = 'tv';
    expect(buildTheme(Brightness.dark).listTileTheme.minTileHeight, 56);
    DeviceInfo.choice = 'phone';
    expect(buildTheme(Brightness.dark).listTileTheme.minTileHeight, isNull);
  });
}
