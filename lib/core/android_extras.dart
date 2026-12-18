import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'diag.dart';
import 'image_cache.dart';
import 'library.dart';
import 'music_source.dart';
import 'platform.dart';
import 'player_controller.dart';

/// Extras de Android: widget de pantalla de inicio y búsqueda por voz
/// ("Ok Google, pon X en Sonora").
class AndroidExtras {
  AndroidExtras(this.player, this.library, this.source);

  final PlayerController player;
  final Library library;
  final MusicSource source;
  static const _ch = MethodChannel('sonora/platform');

  String? _artId;
  String _sent = '';

  void start() {
    if (!isAndroid) return;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'voice') await playQuery(call.arguments as String?);
      return null;
    });
    _ch.invokeMethod<String>('voiceQuery').then(playQuery, onError: (_) {});
    player.addListener(_sync);
  }

  /// Reproduce lo pedido por voz; vacío = tus favoritos.
  Future<void> playQuery(String? q) =>
      playVoiceQuery(player, library, source, q);

  Future<void> _sync() async {
    final t = player.current;
    final key = '${t?.id}|${player.playing}';
    if (key == _sent) return;
    _sent = key;
    String? art;
    try {
      if (t != null) {
        final dir = await getApplicationSupportDirectory();
        final f = File('${dir.path}${Platform.pathSeparator}widget_art.jpg');
        if (_artId != t.id) {
          final bytes = await ImageDiskCache.load(t.thumb);
          await f.writeAsBytes(bytes, flush: true);
          _artId = t.id;
        }
        if (f.existsSync()) art = f.path;
      }
      await _ch.invokeMethod('widget', {
        'title': t?.title ?? '',
        'artist': t?.artist ?? '',
        'playing': player.playing,
        'art': art,
      });
    } catch (e) {
      Diag.log('widget: $e');
    }
  }
}

/// Búsqueda por voz o desde Android Auto.
Future<void> playVoiceQuery(
  PlayerController player,
  Library library,
  MusicSource source,
  String? q,
) async {
  if (q == null) return;
  if (q.trim().isEmpty) {
    final l = library.favorites.isNotEmpty
        ? library.favorites
        : library.history;
    if (l.isNotEmpty) await player.playList(List.of(l));
    return;
  }
  final r = await source.search(q);
  if (r.isNotEmpty) await player.playList(r.take(30).toList());
}
