import 'dart:io';

import 'package:flutter/services.dart';

const _ch = MethodChannel('sonora/platform');

Future<String> androidAbi() async {
  if (!Platform.isAndroid) return '';
  return (await _ch.invokeMethod<String>('abi')) ?? 'arm64-v8a';
}

Future<void> acquireMulticastLock() async {
  if (!Platform.isAndroid) return;
  try {
    await _ch.invokeMethod('multicastLock');
  } catch (_) {}
}
