import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool get isAndroid => !kIsWeb && Platform.isAndroid;
bool get isWindows => !kIsWeb && Platform.isWindows;

/// Escritorio o web: hay ratón y control de volumen propio.
bool get hasVolumeControl => kIsWeb || isWindows;

const _ch = MethodChannel('sonora/platform');

Future<String> androidAbi() async {
  if (!isAndroid) return '';
  return (await _ch.invokeMethod<String>('abi')) ?? 'arm64-v8a';
}

Future<void> acquireMulticastLock() async {
  if (!isAndroid) return;
  try {
    await _ch.invokeMethod('multicastLock');
  } catch (_) {}
}

/// Salida de audio: headphones, speaker, tv o '' si no se sabe.
Future<String> audioOutputType() async {
  if (!isAndroid) return '';
  try {
    return (await _ch.invokeMethod<String>('outputType')) ?? '';
  } catch (_) {
    return '';
  }
}
