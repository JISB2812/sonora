import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Caché de portadas en disco: se ven sin conexión y no se bajan dos veces.
/// En web se usa la caché del navegador (NetworkImage).
class ImageDiskCache {
  static Directory? _dir;
  static const _maxBytes = 150 * 1024 * 1024;
  static final _client = http.Client();

  /// TV en segundo plano (plan 2 · 05.51): suelta las portadas de la memoria.
  /// Al volver se leen del disco. Devuelve los bytes liberados.
  static int release() {
    final c = PaintingBinding.instance.imageCache;
    final n = c.currentSizeBytes;
    c
      ..clear()
      ..clearLiveImages();
    return n;
  }

  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      final base = await getApplicationSupportDirectory();
      final d = Directory('${base.path}${Platform.pathSeparator}img');
      await d.create(recursive: true);
      _dir = d;
      // Más memoria para portadas (por defecto 100 MB / 1000 imágenes).
      PaintingBinding.instance.imageCache.maximumSizeBytes = 160 << 20;
      unawaited(_trim(d));
    } catch (_) {}
  }

  /// Bytes de portadas en el disco (panel de privacidad).
  static Future<int> bytes() async {
    final d = _dir;
    if (d == null || !d.existsSync()) return 0;
    var total = 0;
    await for (final e in d.list()) {
      if (e is File) total += await e.length();
    }
    return total;
  }

  /// Borra las portadas guardadas (se vuelven a bajar cuando hacen falta).
  static Future<void> clear() async {
    final d = _dir;
    if (d == null || !d.existsSync()) return;
    await for (final e in d.list()) {
      try {
        await e.delete(recursive: true);
      } catch (_) {}
    }
    release();
  }

  @visibleForTesting
  static set dirForTest(Directory? d) => _dir = d;

  /// Borra las sin uso hace 90 días y, si la carpeta pasa de 150 MB,
  /// las menos usadas.
  static Future<void> _trim(Directory d) async {
    final files = <File, FileStat>{};
    var total = 0;
    await for (final e in d.list()) {
      if (e is File) {
        final s = await e.stat();
        files[e] = s;
        total += s.size;
      }
    }
    // Portadas que no se usan hace más de 90 días.
    final old = DateTime.now().subtract(const Duration(days: 90));
    for (final e in files.entries.toList()) {
      if (e.value.accessed.isBefore(old) && e.value.modified.isBefore(old)) {
        try {
          await e.key.delete();
          total -= e.value.size;
          files.remove(e.key);
        } catch (_) {}
      }
    }
    if (total <= _maxBytes) return;
    final sorted = files.entries.toList()
      ..sort((a, b) => a.value.accessed.compareTo(b.value.accessed));
    for (final e in sorted) {
      if (total <= _maxBytes * 0.8) break;
      total -= e.value.size;
      try {
        await e.key.delete();
      } catch (_) {}
    }
  }

  /// Nombre de archivo estable para una URL: dos FNV-1a de 32 bits
  /// (con distinta semilla) para evitar choques; válido también en web.
  static String keyFor(String url) {
    var a = 0x811c9dc5, b = 0x01000193 ^ url.length;
    for (final c in url.codeUnits) {
      a = ((a ^ c) * 0x01000193) & 0xFFFFFFFF;
      b = ((b ^ c) * 0x01000193 + 7) & 0xFFFFFFFF;
    }
    return a.toRadixString(16).padLeft(8, '0') +
        b.toRadixString(16).padLeft(8, '0');
  }

  /// Baja una portada al disco por adelantado (p. ej. la próxima canción).
  static void prefetch(String url) {
    if (kIsWeb || _dir == null) return;
    load(url).then((_) {}, onError: (_) {});
  }

  static Future<Uint8List> load(String url) async {
    final d = _dir;
    final f = d == null
        ? null
        : File('${d.path}${Platform.pathSeparator}${keyFor(url)}');
    if (f != null && await f.exists()) {
      final b = await f.readAsBytes();
      if (b.isNotEmpty) return b;
    }
    final res = await _client
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 20));
    // YouTube devuelve una imagen gris de 120×90 si no existe maxresdefault.
    if (res.statusCode != 200 || res.bodyBytes.length < 1200) {
      throw Exception('imagen ${res.statusCode}');
    }
    if (f != null) {
      unawaited(f.writeAsBytes(res.bodyBytes).catchError((_) => f));
    }
    return res.bodyBytes;
  }
}

/// ImageProvider con caché en disco.
class CachedNetImage extends ImageProvider<CachedNetImage> {
  const CachedNetImage(this.url);
  final String url;

  /// Con [px], la imagen se decodifica a ese ancho como mucho (plan 2 ·
  /// 04.56): una miniatura de 48 dp no ocupa en memoria lo de una de 720.
  static ImageProvider of(String url, {int? px}) {
    final ImageProvider p = kIsWeb ? NetworkImage(url) : CachedNetImage(url);
    // Las miniaturas de video son 16:9 y después se recortan al cuadrado:
    // se pide más ancho para que el cuadrado quede del tamaño buscado.
    if (px != null && !kIsWeb && YtCover.applies(url)) {
      px = (px * 16 / 9).ceil();
    }
    return px == null || px <= 0
        ? p
        : ResizeImage(p, width: px, allowUpscaling: false);
  }

  @override
  Future<CachedNetImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    CachedNetImage key,
    ImageDecoderCallback decode,
  ) => YtCover.applies(key.url)
      // Miniatura de video: se queda solo con la portada cuadrada.
      ? OneFrameImageStreamCompleter(YtCover.load(key.url, decode))
      : MultiFrameImageStreamCompleter(
          codec: _decode(decode),
          scale: 1,
          debugLabel: key.url,
        );

  Future<ui.Codec> _decode(ImageDecoderCallback decode) async {
    final bytes = await ImageDiskCache.load(url);
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) => other is CachedNetImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

/// Las miniaturas de YouTube son 16:9 (o 4:3 con franjas negras) y en los
/// temas de YouTube Music la portada cuadrada va en el centro, entre dos
/// bandas de color. Acá se recorta ese cuadrado central, así ninguna
/// pantalla muestra las franjas.
class YtCover {
  static bool applies(String url) => url.contains('i.ytimg.com/vi/');

  /// Cuadrado central de la zona útil de una imagen de [w]×[h].
  static Rect crop(int w, int h) {
    // En 4:3 la imagen real es 16:9 y el resto son franjas negras.
    final useful = w / h < 1.5 ? math.min(h.toDouble(), w * 9 / 16) : h * 1.0;
    final side = math.min(w.toDouble(), useful);
    return Rect.fromLTWH((w - side) / 2, (h - side) / 2, side, side);
  }

  static Future<ImageInfo> load(String url, ImageDecoderCallback decode) async {
    final bytes = await ImageDiskCache.load(url);
    final codec = await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    final full = (await codec.getNextFrame()).image;
    codec.dispose();
    final src = crop(full.width, full.height);
    final side = src.width.floor();
    final rec = ui.PictureRecorder();
    Canvas(rec).drawImageRect(
      full,
      src,
      Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final pic = rec.endRecording();
    final out = await pic.toImage(side, side);
    pic.dispose();
    full.dispose();
    return ImageInfo(image: out, debugLabel: url);
  }
}
