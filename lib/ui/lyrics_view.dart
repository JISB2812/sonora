import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/lyrics.dart';
import '../core/models.dart';
import '../core/player_controller.dart';

/// Letras que siguen la canción línea por línea (si hay versión sincronizada).
class LyricsView extends StatefulWidget {
  const LyricsView(this.track, {super.key});
  final Track track;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  late Future<Lyrics> _future;
  final _scroll = ScrollController();
  final _keys = <GlobalKey>[];
  int _lastIndex = -1;

  @override
  void initState() {
    super.initState();
    _future = context.read<LyricsService>().get(widget.track);
  }

  @override
  void didUpdateWidget(LyricsView old) {
    super.didUpdateWidget(old);
    if (old.track != widget.track) {
      _future = context.read<LyricsService>().get(widget.track);
      _lastIndex = -1;
    }
  }

  void _follow(int index) {
    if (index == _lastIndex || index < 0 || index >= _keys.length) return;
    _lastIndex = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[index].currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.4,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Lyrics>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData)
          return const Center(child: CircularProgressIndicator());
        final l = snap.data!;
        if (l.isEmpty) {
          return const Center(
            child: Text('No se encontró la letra de esta canción'),
          );
        }
        if (l.synced.isEmpty) {
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              l.plain!,
              style: const TextStyle(fontSize: 20, height: 1.6),
            ),
          );
        }
        final pos = context.select<PlayerController, Duration>(
          (p) => p.position,
        );
        var current = -1;
        for (var i = 0; i < l.synced.length; i++) {
          if (l.synced[i].time <= pos) current = i;
        }
        while (_keys.length < l.synced.length) {
          _keys.add(GlobalKey());
        }
        _follow(current);
        final accent = Theme.of(context).colorScheme.primary;
        return ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.symmetric(vertical: 120),
          itemCount: l.synced.length,
          itemBuilder: (_, i) {
            final line = l.synced[i];
            final active = i == current;
            return InkWell(
              key: _keys[i],
              onTap: () => context.read<PlayerController>().seek(line.time),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 250),
                  style: TextStyle(
                    fontSize: active ? 28 : 22,
                    fontWeight: active ? FontWeight.bold : FontWeight.w500,
                    color: active
                        ? accent
                        : Colors.white.withValues(
                            alpha: i < current ? 0.45 : 0.7,
                          ),
                  ),
                  child: Text(line.text.isEmpty ? '♪' : line.text),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
