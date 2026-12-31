import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'kit/tokens.dart';

import '../core/lyrics.dart';
import '../core/lyrics_offset.dart';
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
  bool _canTranslate = false;

  /// Corrección de sincronía de esta canción (06.53).
  Duration _offset = Duration.zero;

  Future<void> _loadOffset() async {
    final id = widget.track.id;
    final d = await LyricsOffset.of(id);
    if (mounted && widget.track.id == id) setState(() => _offset = d);
  }

  void _nudge(Duration by) {
    final d = by == Duration.zero ? Duration.zero : _offset + by;
    final clamped = d > LyricsOffset.limit
        ? LyricsOffset.limit
        : (d < -LyricsOffset.limit ? -LyricsOffset.limit : d);
    setState(() => _offset = clamped);
    LyricsOffset.set(widget.track.id, clamped);
  }

  Widget _offsetBar() => Positioned(
    left: 4,
    top: 4,
    child: Material(
      type: MaterialType.transparency,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Atrasar la letra medio segundo',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_circle_outline, size: 20),
            onPressed: () => _nudge(-LyricsOffset.step),
          ),
          if (_offset != Duration.zero)
            TextButton(
              onPressed: () => _nudge(Duration.zero),
              child: Text(
                'Letra ${LyricsOffset.label(_offset)}',
                semanticsLabel:
                    'Letra corrida ${LyricsOffset.label(_offset)}. Tocar para volver a como venía',
              ),
            ),
          IconButton(
            tooltip: 'Adelantar la letra medio segundo',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_circle_outline, size: 20),
            onPressed: () => _nudge(LyricsOffset.step),
          ),
        ],
      ),
    ),
  );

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
    if (!_canTranslate) return child;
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
    _loadOffset();
  }

  @override
  void didUpdateWidget(LyricsView old) {
    super.didUpdateWidget(old);
    if (old.track != widget.track) {
      _future = context.read<LyricsService>().get(widget.track);
      _lastIndex = -1;
      _tr = null;
      _offset = Duration.zero;
      _loadOffset();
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
          duration: ctx.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _canTranslate = context.select<Settings, bool>(
      (s) => s.geminiKey.isNotEmpty,
    );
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
              const Positioned(
                bottom: 0,
                child: SizedBox(
                  width: 72,
                  child: LinearProgressIndicator(
                    minHeight: 2,
                    semanticsLabel: 'Buscando la letra',
                  ),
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
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final wide = MediaQuery.sizeOf(context).shortestSide >= 500;
        if (l.synced.isEmpty) {
          final tr = _tr;
          return _withTranslate(
            l,
            _fade(
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 48, 24, 64),
                child: Text(
                  tr == null ? l.plain! : tr.join('\n'),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontSize: wide ? 21 : 19,
                    height: 1.7,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ),
          );
        }
        final pos =
            context.select<PlayerController, Duration>((p) => p.position) +
            _offset;
        var current = -1;
        for (var i = 0; i < l.synced.length; i++) {
          if (l.synced[i].time <= pos) current = i;
        }
        while (_keys.length < l.synced.length) {
          _keys.add(GlobalKey());
        }
        _follow(current);
        final tr = _tr;
        return _withOffset(
          _withTranslate(
            l,
            LayoutBuilder(
              builder: (context, box) => _fade(
                // Todas las líneas armadas: al abrir a mitad de canción se puede
                // ir directo a la que suena.
                SingleChildScrollView(
                  controller: _scroll,
                  padding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: box.maxHeight * 0.4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, line) in l.synced.indexed)
                        InkWell(
                          key: _keys[i],
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => context.read<PlayerController>().seek(
                            line.time - _offset < Duration.zero
                                ? Duration.zero
                                : line.time - _offset,
                          ),
                          child: _Line(
                            line.text.isEmpty ? '♪' : line.text,
                            translated:
                                tr != null &&
                                    i < tr.length &&
                                    tr[i].isNotEmpty &&
                                    tr[i] != line.text
                                ? tr[i]
                                : null,
                            size: wide ? 32 : 26,
                            state: (i - current).sign,
                            progress: i == current && !context.reduceMotion
                                ? _sung(l.synced, i, pos)
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Con letra sincronizada, los botones para corregir su sincronía.
  Widget _withOffset(Widget child) => Stack(
    children: [
      Positioned.fill(child: child),
      _offsetBar(),
    ],
  );

  /// Cuánto de la línea ya se cantó (0 a 1).
  static double _sung(List<LyricLine> all, int i, Duration pos) {
    final from = all[i].time;
    final to = i + 1 < all.length
        ? all[i + 1].time
        : from + const Duration(seconds: 4);
    final span = (to - from).inMilliseconds;
    return span <= 0 ? 1 : ((pos - from).inMilliseconds / span).clamp(0.0, 1.0);
  }

  /// La letra se desvanece arriba y abajo en vez de cortarse.
  static Widget _fade(Widget child) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (r) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0x00000000),
        Color(0xFF000000),
        Color(0xFF000000),
        Color(0x00000000),
      ],
      stops: [0, 0.14, 0.82, 1],
    ).createShader(r),
    child: child,
  );
}

/// Una línea de la letra. Todas miden lo mismo (el texto no salta de renglón
/// al activarse): cambian el peso visual y el color.
class _Line extends StatelessWidget {
  const _Line(
    this.text, {
    required this.size,
    required this.state,
    this.translated,
    this.progress,
  });
  final String text;
  final String? translated;
  final double size;

  /// -1 ya pasó, 0 suena, 1 falta.
  final int state;

  /// Barrido de la línea que suena (plan 2 · 03.29); null = pintada entera.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final active = state == 0;
    // El color del estilo solo si se lee sobre su fondo.
    final sung =
        contrastRatio(scheme.primary, theme.scaffoldBackgroundColor) >= 4.5
        ? scheme.primary
        : scheme.onSurface;
    final rest = scheme.onSurface;
    final style = theme.textTheme.titleLarge!.copyWith(
      fontFamily: theme.textTheme.bodyLarge?.fontFamily,
      fontSize: size,
      height: 1.25,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.3,
      color: active ? sung : rest.withValues(alpha: state < 0 ? 0.5 : 0.68),
    );
    final f = progress;
    Widget body = Text(text);
    if (f != null) {
      body = ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(
          colors: [sung, sung, rest, rest],
          stops: [0, f, (f + 0.06).clamp(0, 1), 1],
        ).createShader(r),
        child: body,
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: AnimatedScale(
        scale: active ? 1 : 0.86,
        alignment: Alignment.centerLeft,
        duration: SonoraTokens.medium,
        curve: SonoraTokens.enter,
        child: AnimatedDefaultTextStyle(
          duration: SonoraTokens.medium,
          style: style,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              body,
              if (translated != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    translated!,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: size * 0.68,
                      color: rest.withValues(alpha: 0.7),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
