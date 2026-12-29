import 'dart:ffi';

/// GetSystemPowerStatus: [0] enchufada, [1] marcas, [2] nivel, [3] ahorro.
(int?, bool, bool) windowsPower() {
  final k = DynamicLibrary.open('kernel32.dll');
  final alloc = k
      .lookupFunction<
        Pointer<Uint8> Function(Uint32, IntPtr),
        Pointer<Uint8> Function(int, int)
      >('LocalAlloc');
  final free = k
      .lookupFunction<
        Pointer<Void> Function(Pointer<Uint8>),
        Pointer<Void> Function(Pointer<Uint8>)
      >('LocalFree');
  final status = k
      .lookupFunction<
        Int32 Function(Pointer<Uint8>),
        int Function(Pointer<Uint8>)
      >('GetSystemPowerStatus');
  final p = alloc(0x40, 12);
  try {
    if (status(p) == 0) return (null, true, false);
    final noBattery = p[1] & 128 != 0 || p[1] == 255;
    if (noBattery) return (null, true, false);
    return (p[2] <= 100 ? p[2] : null, p[0] == 1, p[3] == 1);
  } finally {
    free(p);
  }
}
