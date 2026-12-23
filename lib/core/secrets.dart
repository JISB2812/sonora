import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'diag.dart';

/// Claves privadas (Gemini, ListenBrainz) guardadas cifradas por el sistema:
/// Android Keystore en Android y DPAPI en Windows. Si el almacén seguro no
/// está disponible se usa el almacenamiento normal, como antes.
class Secrets {
  static const _store = FlutterSecureStorage();
  static bool _ok = !kIsWeb;

  /// Lee [key]; si estaba en texto plano (versiones anteriores), la mueve
  /// al almacén cifrado y la borra de las preferencias.
  static Future<String> load(SharedPreferences p, String key) async {
    final plain = p.getString(key) ?? '';
    if (!_ok) return plain;
    try {
      final v = await _store.read(key: key).timeout(const Duration(seconds: 5));
      if (plain.isNotEmpty) {
        await _store.write(key: key, value: plain);
        await p.remove(key);
        Diag.log('clave "$key" movida al almacén cifrado');
        return plain;
      }
      return v ?? '';
    } catch (e) {
      _ok = false;
      Diag.log('almacén cifrado no disponible: $e');
      return plain;
    }
  }

  static Future<void> save(
    SharedPreferences p,
    String key,
    String value,
  ) async {
    if (_ok) {
      try {
        if (value.isEmpty) {
          await _store.delete(key: key);
        } else {
          await _store.write(key: key, value: value);
        }
        await p.remove(key);
        return;
      } catch (e) {
        _ok = false;
        Diag.log('almacén cifrado no disponible: $e');
      }
    }
    await p.setString(key, value);
  }

  static bool get encrypted => _ok;
}
