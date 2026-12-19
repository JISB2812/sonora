import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'kit/tokens.dart';

import '../core/lyrics.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import '../core/settings.dart';
import 'kit/components.dart';

/// Letras que siguen la canción línea por línea (si hay versión sincronizada).
class LyricsView extends StatefulWidget {
  const LyricsView(this.track, {super.key, this.fallback});
  final Track track;

  /// Lo que se muestra mientras carga o si no hay letra (p. ej. la portada).
  final Widget? fallback;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  late Future<Lyrics> _future;
  final _scroll = ScrollController();
  final _keys = <GlobalKey>[];
  int _lastIndex = -1;
  List<String>? _tr;
  bool _translating = false;

  Future<void> _translate(Lyrics l) async {
    if (_tr != null) return setState(() => _tr = null);
    final key = context.read<Settings>().geminiKey;
    final svc = context.read<LyricsService>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _translating = true);
    try {
      final lines = l.synced.isNotEmpty
          ? l.synced.map((e) => e.text).toList()
          : l.plain!.split('\n');
      final tr = await svc.translate(key, widget.track.id, lines);
      if (mounted) setState(() => _tr = tr);
    } catch (e) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('No se pudo traducir ahora. Probá más tarde.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _translating = false);
    }
  }

  Widget _withTranslate(Lyrics l, Widget child) {
    final key = context.select<Settings, String>((s) => s.geminiKey);
    if (key.isEmpty) return child;
    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned(
          top: 4,
          right: 4,
          child: FilterChip(
            avatar: _translating
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.translate, size: 16),
            label: const Text('Traducir'),
            selected: _tr != null,
            onSelected: _translating ? null : (_) => _translate(l),
          ),
        ),
      ],
    );
  }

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
      _tr = null;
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
        final fb = widget.fallback;
        if (snap.hasError) {
          return Center(child: fb ?? const Text('No se pudo cargar la letra'));
        }
        if (!snap.hasData) {
          if (fb == null) {
            return const Center(child: SonoraLoader());
          }
          return Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Center(child: fb),
              const Padding(
                padding: EdgeInsets.all(8),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ],
          );
        }
        final l = snap.data!;
        if (l.isEmpty) {
          if (fb != null) return Center(child: fb);
          return const Center(
            child: Text('No se encontró la letra de esta canción'),
          );
        }
        if (l.synced.isEmpty) {
          final tr = _tr;
          return _withTranslate(
            l,
            SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Text(
                tr == null ? l.plain! : tr.join('\n'),
                style: const TextStyle(fontSize: 20, height: 1.6),
              ),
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
        final tr = _tr;
        return _withTranslate(
          l,
          ListView.builder(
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (active && !context.reduceMotion)
                          // Letra con barrido (plan 2 · 03.29): la línea
                          // se pinta de izquierda a derecha mientras suena.
                          ShaderMask(
                            blendMode: BlendMode.srcIn,
                            shaderCallback: (r) {
                              final next = i + 1 < l.synced.length
                                  ? l.synced[i + 1].time
                                  : line.time + const Duration(seconds: 4);
                              final span = (next - line.time).inMilliseconds;
                              final f = span <= 0
                                  ? 1.0
                                  : ((pos - line.time).inMilliseconds / span)
                                        .clamp(0.0, 1.0);
                              return LinearGradient(
                                colors: [
                                  accent,
                                  accent,
                                  Colors.white.withValues(alpha: 0.85),
                                  Colors.white.withValues(alpha: 0.85),
                                ],
                                stops: [0, f, f, 1],
                              ).createShader(r);
                            },
                            child: Text(line.text.isEmpty ? '♪' : line.text),
                          )
                        else
                          Text(line.text.isEmpty ? '♪' : line.text),
                        if (tr != null &&
                            i < tr.length &&
                            tr[i].isNotEmpty &&
                            tr[i] != line.text)
                          Text(
                            tr[i],
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w400,
                              color: Colors.white.withValues(alpha: 0.55),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
