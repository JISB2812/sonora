import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/haptics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cada evento tiene su vibración (03.57)', () async {
    final calls = <String?>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (c) async {
          if (c.method == 'HapticFeedback.vibrate') calls.add(c.arguments);
          return null;
        });
    Haptics.enabled = true;
    Haptics.tap();
    Haptics.success();
    Haptics.warning();
    await Future<void>.delayed(Duration.zero);
    expect(calls, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.lightImpact',
      'HapticFeedbackType.heavyImpact',
    ]);
    calls.clear();
    Haptics.enabled = false;
    Haptics.warning();
    await Future<void>.delayed(Duration.zero);
    expect(calls, isEmpty);
    Haptics.enabled = true;
  });
}
