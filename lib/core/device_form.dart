import 'package:flutter/services.dart';

import 'platform.dart';

/// Tipo de equipo. Cada uno tiene su propia versión de Android
/// (`sonora-<tipo>-<abi>.apk`) y su diseño.
enum DeviceForm {
  phone('Celular'),
  tablet('Tablet'),
  tv('TV'),
  desktop('PC');

  const DeviceForm(this.label);
  final String label;

  static DeviceForm? parse(String s) => switch (s) {
    'phone' => phone,
    'tablet' => tablet,
    'tv' => tv,
    _ => null,
  };
}

/// Versión con la que se compiló este APK (--dart-define=FORM=…);
/// vacío en compilaciones locales o anteriores a v1.18.
const String kForm = String.fromEnvironment('FORM');

const _ch = MethodChannel('sonora/platform');

/// Tipo de equipo detectado y ABI soportadas, leídos una vez al iniciar.
class DeviceInfo {
  static DeviceForm detected = isWindows
      ? DeviceForm.desktop
      : DeviceForm.phone;
  static List<String> abis = const [];

  /// Marca del equipo (Android), para nombrarlo en la red.
  static String brand = '';

  /// Elegido en Ajustes ('auto' = [detected]).
  static String choice = 'auto';

  static DeviceForm get form => DeviceForm.parse(choice) ?? detected;

  /// Versión compilada para este equipo (o null si no aplica).
  static DeviceForm? get built => DeviceForm.parse(kForm);

  /// La versión instalada no es la del tipo de equipo (por ejemplo,
  /// el APK de celular en una TV): la próxima actualización la corrige.
  static bool get mismatch => isAndroid && built != null && built != form;

  static Future<void> init() async {
    if (!isAndroid) return;
    try {
      detected =
          DeviceForm.parse(
            await _ch.invokeMethod<String>('formFactor') ?? '',
          ) ??
          DeviceForm.phone;
    } catch (_) {
      detected = DeviceForm.parse(kForm) ?? DeviceForm.phone;
    }
    try {
      brand = (await _ch.invokeMethod<String>('brand') ?? '').trim();
    } catch (_) {}
    try {
      abis = [
        for (final a in await _ch.invokeMethod<List>('abis') ?? const []) '$a',
      ];
    } catch (_) {
      abis = [await androidAbi()];
    }
  }
}

/// Elige el APK de una Release para [form] y las [abis] del equipo (en
/// orden de preferencia). Prueba primero la versión del tipo de equipo
/// (sonora-tv-armeabi-v7a.apk), luego la general (sonora-armeabi-v7a.apk)
/// y por último la de 32 bits, que corre en casi todo.
Map<String, dynamic>? pickApk(
  List<Map<String, dynamic>> assets,
  DeviceForm form,
  List<String> abis,
) {
  Map<String, dynamic>? named(String n) {
    for (final a in assets) {
      if (a['name'] == n) return a;
    }
    return null;
  }

  final f = form == DeviceForm.desktop ? DeviceForm.phone : form;
  final order = [...abis, 'armeabi-v7a'];
  for (final abi in order) {
    final a = named('sonora-${f.name}-$abi.apk');
    if (a != null) return a;
  }
  for (final abi in order) {
    final a = named('sonora-$abi.apk');
    if (a != null) return a;
  }
  return null;
}

/// Nombre con que aparece un equipo Android en la red si nadie le puso uno:
/// el tipo y la marca («TV TCL», «Celular Samsung»), o el tipo y un código
/// corto si no se sabe la marca (plan 2 · 11.50).
String friendlyDeviceName(DeviceForm form, String brand, String id) {
  final b = brand.trim();
  final known = b.isNotEmpty && b.toLowerCase() != 'unknown';
  if (!known) {
    final code = id.length >= 4 ? id.substring(0, 4).toUpperCase() : id;
    return '${form.label} $code'.trim();
  }
  // «samsung» → «Samsung»; «TCL», «LG» quedan como vienen.
  final pretty = b == b.toLowerCase()
      ? '${b[0].toUpperCase()}${b.substring(1)}'
      : b;
  return '${form.label} $pretty';
}
