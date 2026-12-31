import 'dart:convert';
import 'dart:typed_data';

/// Código QR mínimo, sin paquetes (modo bytes, corrección M, versiones 1 a
/// 10: hasta 213 bytes, de sobra para una dirección de la red de la casa).
/// Sigue la norma ISO/IEC 18004. Se usa para el modo fiesta.
class QrCode {
  QrCode._(this.version, this.size, this._dark, this.mask);

  final int version;

  /// Módulos por lado (sin el margen blanco).
  final int size;

  /// Patrón de máscara usado (0 a 7).
  final int mask;
  final Uint8List _dark;

  bool dark(int x, int y) => _dark[y * size + x] == 1;

  /// Bloques de corrección M por versión: (bloques, bytes por bloque, datos).
  static const _blocks = <List<(int, int, int)>>[
    [(1, 26, 16)],
    [(1, 44, 28)],
    [(1, 70, 44)],
    [(2, 50, 32)],
    [(2, 67, 43)],
    [(4, 43, 27)],
    [(4, 49, 31)],
    [(2, 60, 38), (2, 61, 39)],
    [(3, 58, 36), (2, 59, 37)],
    [(4, 69, 43), (1, 70, 44)],
  ];

  static const _align = <List<int>>[
    [],
    [6, 18],
    [6, 22],
    [6, 26],
    [6, 30],
    [6, 34],
    [6, 22, 38],
    [6, 24, 42],
    [6, 26, 46],
    [6, 28, 50],
  ];

  static int _dataBytes(int v) =>
      _blocks[v - 1].fold(0, (s, b) => s + b.$1 * b.$3);

  /// Arma el código de [text]. [mask] fija la máscara (para las pruebas);
  /// si no, se elige la de menor penalización, como manda la norma.
  factory QrCode.encode(String text, {int? version, int? mask}) {
    final data = utf8.encode(text);
    var v = version ?? 1;
    while (v <= 10 && _dataBytes(v) < 2 + data.length + (v >= 10 ? 1 : 0)) {
      if (version != null) throw ArgumentError('No entra en la versión $v');
      v++;
    }
    if (v > 10) throw ArgumentError('Texto demasiado largo para un QR');
    final codewords = _codewords(data, v);
    final size = 17 + 4 * v;
    final base = _Matrix(size);
    base.functionPatterns(v);
    base.placeData(codewords);
    var best = -1;
    _Matrix? bestM;
    var bestScore = 1 << 30;
    for (var m = 0; m < 8; m++) {
      if (mask != null && m != mask) continue;
      final t = base.copy()
        ..applyMask(m)
        ..formatBits(m);
      if (v >= 7) t.versionBits(v);
      final score = mask != null ? 0 : t.penalty();
      if (score < bestScore) {
        bestScore = score;
        best = m;
        bestM = t;
      }
    }
    return QrCode._(v, size, bestM!.dark, best);
  }

  static Uint8List _codewords(List<int> data, int v) {
    final bits = _Bits()
      ..add(0x4, 4)
      ..add(data.length, v < 10 ? 8 : 16);
    for (final b in data) {
      bits.add(b, 8);
    }
    final capacity = _dataBytes(v) * 8;
    bits.add(0, (capacity - bits.length).clamp(0, 4));
    if (bits.length % 8 != 0) bits.add(0, 8 - bits.length % 8);
    final bytes = bits.bytes();
    for (var pad = 0xEC; bytes.length < _dataBytes(v); pad ^= 0xEC ^ 0x11) {
      bytes.add(pad);
    }
    // Se parte en bloques, cada uno con su corrección, y se intercalan.
    final dataBlocks = <List<int>>[];
    final ecBlocks = <List<int>>[];
    var at = 0;
    for (final (n, total, d) in _blocks[v - 1]) {
      for (var i = 0; i < n; i++) {
        final block = bytes.sublist(at, at + d);
        at += d;
        dataBlocks.add(block);
        ecBlocks.add(_ReedSolomon.remainder(block, total - d));
      }
    }
    final out = <int>[];
    final maxData = dataBlocks
        .map((b) => b.length)
        .reduce((a, b) => a > b ? a : b);
    for (var i = 0; i < maxData; i++) {
      for (final b in dataBlocks) {
        if (i < b.length) out.add(b[i]);
      }
    }
    for (var i = 0; i < ecBlocks.first.length; i++) {
      for (final b in ecBlocks) {
        out.add(b[i]);
      }
    }
    return Uint8List.fromList(out);
  }
}

class _Bits {
  final List<int> _b = [];
  int get length => _b.length;
  void add(int value, int n) {
    for (var i = n - 1; i >= 0; i--) {
      _b.add((value >> i) & 1);
    }
  }

  List<int> bytes() => [
    for (var i = 0; i < _b.length; i += 8)
      _b.sublist(i, i + 8).fold(0, (a, bit) => (a << 1) | bit),
  ];
}

class _ReedSolomon {
  static final _exp = Uint8List(512);
  static final _log = Uint8List(256);
  static bool _ready = false;

  static void _init() {
    if (_ready) return;
    var x = 1;
    for (var i = 0; i < 255; i++) {
      _exp[i] = x;
      _log[x] = i;
      x <<= 1;
      if (x & 0x100 != 0) x ^= 0x11D;
    }
    for (var i = 255; i < 512; i++) {
      _exp[i] = _exp[i - 255];
    }
    _ready = true;
  }

  static int _mul(int a, int b) =>
      a == 0 || b == 0 ? 0 : _exp[_log[a] + _log[b]];

  /// Bytes de corrección de [data] ([n] bytes).
  static List<int> remainder(List<int> data, int n) {
    _init();
    // Polinomio generador: (x - α^0)(x - α^1)…(x - α^(n-1)).
    var gen = <int>[1];
    for (var i = 0; i < n; i++) {
      final next = List<int>.filled(gen.length + 1, 0);
      for (var j = 0; j < gen.length; j++) {
        next[j] ^= gen[j];
        next[j + 1] ^= _mul(gen[j], _exp[i]);
      }
      gen = next;
    }
    final res = List<int>.filled(n, 0, growable: true);
    for (final d in data) {
      final f = d ^ res[0];
      res
        ..removeAt(0)
        ..add(0);
      for (var j = 0; j < n; j++) {
        res[j] ^= _mul(gen[j + 1], f);
      }
    }
    return res;
  }
}

class _Matrix {
  _Matrix(this.size)
    : dark = Uint8List(size * size),
      reserved = Uint8List(size * size);
  _Matrix._copy(this.size, this.dark, this.reserved);

  final int size;
  final Uint8List dark, reserved;

  _Matrix copy() => _Matrix._copy(
    size,
    Uint8List.fromList(dark),
    Uint8List.fromList(reserved),
  );

  void _set(int x, int y, bool on) {
    dark[y * size + x] = on ? 1 : 0;
    reserved[y * size + x] = 1;
  }

  bool _isDark(int x, int y) => dark[y * size + x] == 1;

  void functionPatterns(int v) {
    // Buscadores en tres esquinas, con su borde blanco.
    for (final (cx, cy) in [(3, 3), (size - 4, 3), (3, size - 4)]) {
      for (var dy = -4; dy <= 4; dy++) {
        for (var dx = -4; dx <= 4; dx++) {
          final x = cx + dx, y = cy + dy;
          if (x < 0 || y < 0 || x >= size || y >= size) continue;
          final d = dx.abs() > dy.abs() ? dx.abs() : dy.abs();
          _set(x, y, d != 2 && d != 4);
        }
      }
    }
    // Líneas de sincronización.
    for (var i = 8; i < size - 8; i++) {
      _set(i, 6, i.isEven);
      _set(6, i, i.isEven);
    }
    // Alineación.
    final pos = QrCode._align[v - 1];
    for (final ax in pos) {
      for (final ay in pos) {
        if ((ax == 6 && ay == 6) ||
            (ax == 6 && ay == size - 7) ||
            (ax == size - 7 && ay == 6)) {
          continue;
        }
        for (var dy = -2; dy <= 2; dy++) {
          for (var dx = -2; dx <= 2; dx++) {
            final d = dx.abs() > dy.abs() ? dx.abs() : dy.abs();
            _set(ax + dx, ay + dy, d != 1);
          }
        }
      }
    }
    // Lugar del formato (se escribe después) y el módulo siempre oscuro.
    for (var i = 0; i < 9; i++) {
      if (!reserved[8 * size + i].isOdd) _set(i, 8, false);
      if (!reserved[i * size + 8].isOdd) _set(8, i, false);
    }
    for (var i = 0; i < 8; i++) {
      _set(size - 1 - i, 8, false);
      _set(8, size - 1 - i, false);
    }
    _set(8, size - 8, true);
    if (v >= 7) {
      for (var i = 0; i < 6; i++) {
        for (var j = 0; j < 3; j++) {
          _set(i, size - 11 + j, false);
          _set(size - 11 + j, i, false);
        }
      }
    }
  }

  void placeData(List<int> codewords) {
    var bit = 0;
    final total = codewords.length * 8;
    var upward = true;
    for (var right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5;
      for (var k = 0; k < size; k++) {
        final y = upward ? size - 1 - k : k;
        for (var c = 0; c < 2; c++) {
          final x = right - c;
          if (reserved[y * size + x] == 1) continue;
          var on = false;
          if (bit < total) {
            on = (codewords[bit >> 3] >> (7 - (bit & 7))) & 1 == 1;
          }
          bit++;
          dark[y * size + x] = on ? 1 : 0;
        }
      }
      upward = !upward;
    }
  }

  static bool _maskBit(int m, int x, int y) => switch (m) {
    0 => (x + y) % 2 == 0,
    1 => y % 2 == 0,
    2 => x % 3 == 0,
    3 => (x + y) % 3 == 0,
    4 => (y ~/ 2 + x ~/ 3) % 2 == 0,
    5 => (x * y) % 2 + (x * y) % 3 == 0,
    6 => ((x * y) % 2 + (x * y) % 3) % 2 == 0,
    _ => ((x + y) % 2 + (x * y) % 3) % 2 == 0,
  };

  void applyMask(int m) {
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final i = y * size + x;
        if (reserved[i] == 0 && _maskBit(m, x, y)) dark[i] ^= 1;
      }
    }
  }

  static int _bch(int value, int poly, int bits) {
    var v = value << bits;
    final top = poly.bitLength;
    while (v.bitLength >= top) {
      v ^= poly << (v.bitLength - top);
    }
    return (value << bits) | v;
  }

  void formatBits(int m) {
    // Corrección M = 00.
    final bits = _bch(m, 0x537, 10) ^ 0x5412;
    bool b(int i) => (bits >> i) & 1 == 1;
    for (var i = 0; i < 6; i++) {
      _set(8, i, b(i));
    }
    _set(8, 7, b(6));
    _set(8, 8, b(7));
    _set(7, 8, b(8));
    for (var i = 9; i < 15; i++) {
      _set(14 - i, 8, b(i));
    }
    for (var i = 0; i < 8; i++) {
      _set(size - 1 - i, 8, b(i));
    }
    for (var i = 8; i < 15; i++) {
      _set(8, size - 15 + i, b(i));
    }
    _set(8, size - 8, true);
  }

  void versionBits(int v) {
    final bits = _bch(v, 0x1F25, 12);
    for (var i = 0; i < 18; i++) {
      final on = (bits >> i) & 1 == 1;
      final a = size - 11 + i % 3, bIdx = i ~/ 3;
      _set(a, bIdx, on);
      _set(bIdx, a, on);
    }
  }

  /// Penalización de la norma: rachas, cuadrados, patrones de buscador y
  /// equilibrio entre oscuro y claro.
  int penalty() {
    var score = 0;
    for (var pass = 0; pass < 2; pass++) {
      for (var a = 0; a < size; a++) {
        var run = 1;
        final history = <int>[];
        bool at(int i) => pass == 0 ? _isDark(i, a) : _isDark(a, i);
        for (var i = 1; i <= size; i++) {
          if (i < size && at(i) == at(i - 1)) {
            run++;
            continue;
          }
          if (run >= 5) score += 3 + run - 5;
          history.add(run);
          run = 1;
        }
        // Patrón 1:1:3:1:1 con cuatro claros a un lado.
        var pos = 0;
        final colors = <bool>[];
        for (final h in history) {
          colors.add(at(pos));
          pos += h;
        }
        for (var i = 0; i + 4 < history.length; i++) {
          final u = history[i + 1];
          if (!colors[i + 2] ||
              history[i] != u ||
              history[i + 2] != 3 * u ||
              history[i + 3] != u ||
              history[i + 4] != u) {
            continue;
          }
          final before = i == 0 ? 4 : (colors[i - 1] ? 0 : history[i - 1]);
          final after = i + 5 >= history.length
              ? 4
              : (colors[i + 5] ? 0 : history[i + 5]);
          if (before >= 4 * u || after >= 4 * u) score += 40;
        }
      }
    }
    for (var y = 0; y < size - 1; y++) {
      for (var x = 0; x < size - 1; x++) {
        final c = _isDark(x, y);
        if (c == _isDark(x + 1, y) &&
            c == _isDark(x, y + 1) &&
            c == _isDark(x + 1, y + 1)) {
          score += 3;
        }
      }
    }
    final darkCount = dark.fold(0, (s, d) => s + d);
    final k =
        ((darkCount * 20 - size * size * 10).abs() + size * size - 1) ~/
            (size * size) -
        1;
    return score + (k < 0 ? 0 : k) * 10;
  }
}
