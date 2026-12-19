import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/core/audio_math.dart';
import 'package:sonora/core/backup.dart';
import 'package:sonora/core/connect_service.dart';
import 'package:sonora/core/diag.dart';
import 'package:sonora/core/image_cache.dart';
import 'package:sonora/core/library.dart';
import 'package:sonora/core/updater.dart';

void main() {
  group('Normalización', () {
    test('baja canciones fuertes y sube poco las suaves', () {
      expect(AudioMath.normalizeFactor(null), 1);
      expect(AudioMath.normalizeFactor(6), closeTo(0.501, 0.01)); // -6 dB
      expect(
        AudioMath.normalizeFactor(-10),
        closeTo(1.585, 0.01),
      ); // tope +4 dB
      expect(AudioMath.normalizeFactor(0), 1);
    });
  });

  group('Caducidad de URLs', () {
    final now = DateTime(2026, 12, 15, 12);
    Uri url(DateTime exp) => Uri.parse(
      'https://rr1.googlevideo.com/videoplayback?expire=${exp.millisecondsSinceEpoch ~/ 1000}&itag=251',
    );
    test('usa el parámetro expire', () {
      expect(
        AudioMath.urlStillValid(
          url(now.add(const Duration(hours: 5))),
          now,
          now,
        ),
        isTrue,
      );
      expect(
        AudioMath.urlStillValid(
          url(now.add(const Duration(minutes: 5))),
          now,
          now,
        ),
        isFalse,
      );
    });
    test('sin expire confía 30 min', () {
      final u = Uri.parse('http://127.0.0.1:5000/a');
      expect(
        AudioMath.urlStillValid(u, now, now.add(const Duration(minutes: 20))),
        isTrue,
      );
      expect(
        AudioMath.urlStillValid(u, now, now.add(const Duration(minutes: 40))),
        isFalse,
      );
    });
  });

  test('fundido: sube al inicio, baja al final, 1 en el medio', () {
    const total = Duration(minutes: 3);
    expect(AudioMath.fadeFactor(Duration.zero, total, 4), 0);
    expect(AudioMath.fadeFactor(const Duration(minutes: 1), total, 4), 1);
    expect(
      AudioMath.fadeFactor(const Duration(seconds: 178), total, 4),
      lessThan(0.8),
    );
    expect(AudioMath.fadeFactor(Duration.zero, total, 0), 1);
  });

  test('copia de seguridad: ida y vuelta sin claves privadas', () async {
    SharedPreferences.setMockInitialValues({
      'profiles': '[{"id":"a1","name":"Yo","color":1}]',
      'favorites:a1': '[]',
      'geminiKey': 'SECRETO',
      'homeDensity': 2,
      'genres': ['Rock'],
    });
    final p = await SharedPreferences.getInstance();
    final text = Backup.export(p);
    expect(text, isNot(contains('SECRETO')));
    await p.clear();
    final n = await Backup.restore(p, text);
    expect(n, 4);
    expect(p.getInt('homeDensity'), 2);
    expect(p.getStringList('genres'), ['Rock']);
    expect(p.getString('geminiKey'), isNull);
    expect(
      () => Backup.restore(p, '{"app":"otra"}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('PIN de perfil: se guarda la huella y se verifica', () {
    final pr = Profile('abc', 'Ana', 1);
    expect(pr.checkPin('0000'), isTrue); // sin PIN
    pr.pinHash = Profile.hashPin(pr.id, '1234');
    expect(pr.pinHash, isNot(contains('1234')));
    expect(pr.checkPin('1234'), isTrue);
    expect(pr.checkPin('4321'), isFalse);
    final back = Profile.fromJson(pr.toJson());
    expect(back.checkPin('1234'), isTrue);
  });

  test('SHA256SUMS: se leen las huellas por archivo', () {
    final h = 'a' * 64;
    final m = Updater.parseSha256Sums(
      '$h  sonora-arm64-v8a.apk\n${'b' * 64} *sonora-windows-x64.zip\nbasura',
    );
    expect(m['sonora-arm64-v8a.apk'], h);
    expect(m['sonora-windows-x64.zip'], 'b' * 64);
    expect(m.length, 2);
  });

  test('Connect solo acepta direcciones de la red local', () {
    bool ok(String a) => ConnectService.isLocalAddress(InternetAddress(a));
    expect(ok('192.168.1.20'), isTrue);
    expect(ok('10.0.0.5'), isTrue);
    expect(ok('172.20.1.1'), isTrue);
    expect(ok('127.0.0.1'), isTrue);
    expect(ok('8.8.8.8'), isFalse);
    expect(ok('172.32.0.1'), isFalse);
  });

  test('registro: oculta URLs completas y claves', () {
    final s = Diag.sanitize(
      'fallo https://rr3.googlevideo.com/videoplayback?c=ANDROID_VR&itag=251&sig=XYZ key=AIzaSyA1234567890abcdef', // gitleaks:allow (clave falsa de prueba)
    );
    expect(s, contains('<rr3.googlevideo.com c=ANDROID_VR itag=251>'));
    expect(s, isNot(contains('sig=XYZ')));
    expect(s, contains('key=***'));
  });

  test('caché de portadas: nombre estable por URL', () {
    const u = 'https://i.ytimg.com/vi/abc/hqdefault.jpg';
    expect(ImageDiskCache.keyFor(u), ImageDiskCache.keyFor(u));
    expect(ImageDiskCache.keyFor(u), isNot(ImageDiskCache.keyFor('${u}x')));
  });
}
