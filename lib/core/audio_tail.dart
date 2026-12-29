import 'dart:io';

import 'package:flutter/foundation.dart';

/// Encuentra el silencio largo del final de una canción (plan 2 · 05.29) sin
/// decodificar el audio: en AAC y Opus un cuadro de silencio ocupa una
/// fracción de lo que ocupa uno con música, y el tamaño de cada cuadro está
/// en el índice del archivo (m4a) o delante de cada bloque (webm).
class AudioTail {
  /// Silencios más cortos que esto se respetan.
  static const minSilence = Duration(seconds: 4);

  /// Se deja un respiro antes de pasar a la siguiente.
  static const breath = Duration(milliseconds: 800);

  /// Momento en que conviene terminar la canción, o null si no hay un
  /// silencio largo al final (o el formato no se entiende).
  static Duration? endOf(Uint8List b) {
    try {
      final f = b.length > 8 && b[0] == 0x1A && b[1] == 0x45
          ? _webm(b)
          : _mp4(b);
      return f == null ? null : fromFrames(f.$1, f.$2);
    } catch (_) {
      return null; // archivo raro: suena entero
    }
  }

  static Future<Duration?> ofFile(String path) => compute(_ofFile, path);
  static Duration? _ofFile(String path) => endOf(File(path).readAsBytesSync());

  /// [sizes] de cada cuadro y [starts] en milisegundos.
  static Duration? fromFrames(List<int> sizes, List<double> starts) {
    final n = sizes.length;
    if (n < 500) return null;
    final sorted = List.of(sizes)..sort();
    final typical = sorted[n ~/ 2];
    if (typical < 40) return null;
    // Un clic aislado no es música: se busca el último tramo donde al menos 3
    // de cada 10 cuadros tienen contenido.
    final limit = typical * 0.3;
    var last = n;
    var loud = 0;
    for (var i = n - 1; i >= 0; i--) {
      if (sizes[i] > limit) loud++;
      if (i + 10 < n && sizes[i + 10] > limit) loud--;
      if (loud >= 3) {
        last = i + 10;
        break;
      }
    }
    if (last >= n) return null;
    final total = starts.last, at = starts[last];
    if (total - at < minSilence.inMilliseconds || at < total / 2) return null;
    return Duration(milliseconds: at.round()) + breath;
  }

  static (List<int>, List<double>)? _mp4(Uint8List b) {
    final d = ByteData.sublistView(b);
    final sizes = <int>[];
    final starts = <double>[];
    var scale = 0, defDur = 0, defSize = 0;
    var clock = 0;
    // Archivo común (no por fragmentos): tamaños en stsz, duración en stts.
    final plain = <int>[];
    var plainDur = 0;

    void walk(int from, int to) {
      var i = from;
      while (i + 8 <= to) {
        var size = d.getUint32(i);
        final type = String.fromCharCodes(b, i + 4, i + 8);
        var head = 8;
        if (size == 1) {
          size = d.getUint32(i + 8) * 0x100000000 + d.getUint32(i + 12);
          head = 16;
        } else if (size == 0) {
          size = to - i;
        }
        if (size < head) return;
        final p = i + head, end = i + size;
        switch (type) {
          case 'moov' ||
              'trak' ||
              'mdia' ||
              'minf' ||
              'stbl' ||
              'mvex' ||
              'moof' ||
              'traf':
            walk(p, end < to ? end : to);
          case 'mdhd':
            scale = d.getUint32(p + (b[p] == 1 ? 20 : 12));
          case 'trex':
            defDur = d.getUint32(p + 12);
            defSize = d.getUint32(p + 16);
          case 'stsz':
            final fixed = d.getUint32(p + 4), n = d.getUint32(p + 8);
            for (var k = 0; k < n; k++) {
              plain.add(fixed > 0 ? fixed : d.getUint32(p + 12 + k * 4));
            }
          case 'stts':
            if (d.getUint32(p + 4) > 0) plainDur = d.getUint32(p + 12);
          case 'tfhd':
            final fl = d.getUint32(p) & 0xFFFFFF;
            var o = p + 8;
            if (fl & 0x1 != 0) o += 8;
            if (fl & 0x2 != 0) o += 4;
            if (fl & 0x8 != 0) {
              defDur = d.getUint32(o);
              o += 4;
            }
            if (fl & 0x10 != 0) defSize = d.getUint32(o);
          case 'trun':
            final fl = d.getUint32(p) & 0xFFFFFF;
            final n = d.getUint32(p + 4);
            var o = p + 8;
            if (fl & 0x1 != 0) o += 4;
            if (fl & 0x4 != 0) o += 4;
            for (var k = 0; k < n; k++) {
              var dur = defDur, sz = defSize;
              if (fl & 0x100 != 0) {
                dur = d.getUint32(o);
                o += 4;
              }
              if (fl & 0x200 != 0) {
                sz = d.getUint32(o);
                o += 4;
              }
              if (fl & 0x400 != 0) o += 4;
              if (fl & 0x800 != 0) o += 4;
              sizes.add(sz);
              starts.add(clock * 1000 / scale);
              clock += dur;
            }
        }
        i = end;
      }
    }

    walk(0, b.length);
    if (scale == 0) return null;
    if (sizes.isNotEmpty) return (sizes, starts);
    if (plain.isEmpty || plainDur == 0) return null;
    return (
      plain,
      [for (var i = 0; i < plain.length; i++) i * plainDur * 1000 / scale],
    );
  }

  static (List<int>, List<double>)? _webm(Uint8List b) {
    final sizes = <int>[];
    final starts = <double>[];
    var i = 0;
    var cluster = 0;

    // Entero de largo variable; con [keep] se conserva la marca (es un id).
    int vint({bool keep = false}) {
      final first = b[i];
      var len = 1;
      while (len <= 8 && first & (0x80 >> (len - 1)) == 0) {
        len++;
      }
      if (len > 8) throw const FormatException('webm');
      var v = keep ? first : first & (0xFF >> len);
      var ones = v == (0xFF >> len);
      for (var k = 1; k < len; k++) {
        v = v * 256 + b[i + k];
        ones = ones && b[i + k] == 0xFF;
      }
      i += len;
      return !keep && ones ? -1 : v; // -1: tamaño sin declarar
    }

    while (i + 2 < b.length) {
      final id = vint(keep: true);
      final size = vint();
      switch (id) {
        // Segment, Cluster y BlockGroup: se entra.
        case 0x18538067 || 0x1F43B675 || 0xA0:
          continue;
        case 0xE7:
          cluster = 0;
          for (var k = 0; k < size; k++) {
            cluster = cluster * 256 + b[i + k];
          }
        case 0xA3 || 0xA1:
          sizes.add(size - 4);
          final rel = ByteData.sublistView(b, i + 1, i + 3).getInt16(0);
          starts.add((cluster + rel).toDouble());
      }
      if (size < 0) return null;
      i += size;
    }
    return sizes.isEmpty ? null : (sizes, starts);
  }
}
