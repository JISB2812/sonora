import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/settings.dart';
import 'package:sonora/ui/kit/tokens.dart';

void main() {
  test('acentos curados: contraste ≥ 3:1 sobre fondo oscuro (02.39)', () {
    const dark = Color(0xFF121214);
    for (final a in accentChoices) {
      expect(
        contrastRatio(Color(a), dark),
        greaterThanOrEqualTo(3),
        reason: a.toRadixString(16),
      );
    }
  });
}
