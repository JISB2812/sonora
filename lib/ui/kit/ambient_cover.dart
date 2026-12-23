import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/image_cache.dart';

/// Portada muy desenfocada, para dar ambiente a una tarjeta sin estirar la
/// tapa. El desenfoque se hace una sola vez en una imagen chica y queda
/// guardado: dibujarla después cuesta lo mismo que una miniatura.
class AmbientCover extends StatefulWidget {
  const AmbientCover(this.url, {super.key});
  final String url;

  @override
  State<AmbientCover> createState() => _AmbientCoverState();
}

class _AmbientCoverState extends State<AmbientCover> {
  static const _side = 48;
  static final _cache = <String, ui.Image>{};

  ui.Image? _image;
  ImageStream? _stream;
  late final _listener = ImageStreamListener(_onImage, onError: (_, _) {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(AmbientCover old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _load();
  }

  void _load() {
    _stream?.removeListener(_listener);
    _stream = null;
    final hit = _cache[widget.url];
    if (hit != null) {
      _image = hit;
      return;
    }
    _stream = CachedNetImage.of(
      widget.url,
    ).resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  void _onImage(ImageInfo info, bool sync) {
    final src = info.image;
    final rec = ui.PictureRecorder();
    const box = Rect.fromLTWH(0, 0, _side + 0.0, _side + 0.0);
    final k = src.width < src.height ? src.width : src.height;
    Canvas(rec).drawImageRect(
      src,
      Rect.fromCenter(
        center: Offset(src.width / 2, src.height / 2),
        width: k.toDouble(),
        height: k.toDouble(),
      ),
      box,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: 7,
          sigmaY: 7,
          tileMode: TileMode.clamp,
        ),
    );
    final pic = rec.endRecording();
    final out = pic.toImageSync(_side, _side);
    pic.dispose();
    info.dispose();
    // Pocas en memoria: 48×48 cada una. No se liberan a mano porque otra
    // tarjeta puede estar usándolas.
    if (_cache.length > 24) _cache.remove(_cache.keys.first);
    _cache[widget.url] = out;
    if (!mounted) return;
    sync ? _image = out : setState(() => _image = out);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _image == null
      ? const SizedBox.expand()
      : RawImage(
          image: _image,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          filterQuality: FilterQuality.high,
        );
}
