import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/ui/kit/undo.dart';

void main() {
  test('Deshacer universal: LIFO y tope de 10', () {
    final log = <int>[];
    Undo.clear();
    for (var i = 0; i < 12; i++) {
      Undo.push('acción $i', () => log.add(i), notify: false);
    }
    expect(Undo.labels.length, Undo.max);
    expect(Undo.undoLast(), 'acción 11');
    expect(Undo.undoLast(), 'acción 10');
    expect(log, [11, 10]);
    Undo.clear();
    expect(Undo.undoLast(), isNull);
  });

  test('Endpoints LAN: solo red local y sin Origin de navegador', () {
    final lan = InternetAddress('192.168.0.10');
    expect(ConnectService.allowRequest(lan, null), isTrue);
    expect(ConnectService.allowRequest(lan, 'http://evil.example'), isFalse);
    expect(
      ConnectService.allowRequest(InternetAddress('8.8.8.8'), null),
      isFalse,
    );
    expect(ConnectService.allowRequest(null, null), isFalse);
  });
}
