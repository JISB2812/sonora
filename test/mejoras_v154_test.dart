// v1.54: nombres de equipo amigables y revisión del manifiesto de Android.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/device_form.dart';

void main() {
  group('nombre del equipo en la red (11.50)', () {
    test('tipo y marca', () {
      expect(friendlyDeviceName(DeviceForm.tv, 'TCL', 'ab12cd'), 'TV TCL');
      expect(
        friendlyDeviceName(DeviceForm.phone, 'samsung', 'ab12cd'),
        'Celular Samsung',
      );
      expect(
        friendlyDeviceName(DeviceForm.tablet, ' Lenovo ', 'x'),
        'Tablet Lenovo',
      );
    });

    test('sin marca: tipo y un código corto', () {
      expect(friendlyDeviceName(DeviceForm.tv, '', 'ab12cd'), 'TV AB12');
      expect(
        friendlyDeviceName(DeviceForm.phone, 'unknown', 'ff00aa'),
        'Celular FF00',
      );
      expect(friendlyDeviceName(DeviceForm.phone, '', 'ab'), 'Celular ab');
    });
  });

  group('manifiesto de Android (08.46)', () {
    final m = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    test('la TV lo acepta: sin táctil obligatorio, con banner y lanzador', () {
      expect(
        m,
        contains(
          '<uses-feature android:name="android.hardware.touchscreen" '
          'android:required="false"/>',
        ),
      );
      expect(
        m,
        contains(
          '<uses-feature android:name="android.software.leanback" '
          'android:required="false"/>',
        ),
      );
      expect(m, contains('android.intent.category.LEANBACK_LAUNCHER'));
      expect(m, contains('android:banner="@drawable/banner"'));
      expect(
        File('android/app/src/main/res/drawable-xhdpi/banner.png').existsSync(),
        isTrue,
      );
    });

    test('la música sigue en segundo plano', () {
      expect(
        m,
        contains('android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK'),
      );
      expect(m, contains('android:foregroundServiceType="mediaPlayback"'));
      expect(m, contains('android.permission.WAKE_LOCK'));
    });

    test('no pide permisos que no usa', () {
      for (final p in const [
        'RECORD_AUDIO',
        'ACCESS_FINE_LOCATION',
        'ACCESS_COARSE_LOCATION',
        'READ_CONTACTS',
        'CAMERA',
        'READ_EXTERNAL_STORAGE',
        'WRITE_EXTERNAL_STORAGE',
        'READ_PHONE_STATE',
      ]) {
        expect(m, isNot(contains('android.permission.$p')), reason: p);
      }
    });

    test('cada componente dice si se abre desde afuera (Android 12+)', () {
      final tags = RegExp(
        r'<(activity|service|receiver|provider)\b[^>]*>',
        dotAll: true,
      ).allMatches(m).map((e) => e[0]!).toList();
      expect(tags, isNotEmpty);
      for (final t in tags) {
        expect(t, contains('android:exported='), reason: t);
      }
    });
  });
}
