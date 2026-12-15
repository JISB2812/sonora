import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';

import 'playlists_page.dart' show addToPlaylistSheet;
import 'queue_page.dart';
import 'sound_controls.dart';

import 'package:flutter/foundation.dart';

import '../core/platform.dart';
import '../core/downloads.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import '../core/settings.dart';
import 'controls.dart';
import 'devices_sheet.dart';
import 'lyrics_view.dart';
import 'sleep_timer.dart';
import 'theme.dart';
import 'widgets.dart';

/// Vista de reproducción a pantalla completa (ideal para TV).
class NowPlayingPage extends StatefulWidget {
  const NowPlayingPage({super.key});

  @override
  State<NowPlayingPage> createState() => _NowPlayingPageState();
}

class _NowPlayingPageState extends State<NowPlayingPage> {
  late bool _lyrics = context.read<Settings>().showLyrics;

  @override
  Widget build(BuildContext context) => Theme(
    data: buildTheme(
      Brightness.dark,
      seed: Color(context.watch<Settings>().accent),
      style: context.watch<Settings>().style,
    ),
    child: Builder(builder: _build),
  );

  Widget _build(BuildContext context) {
    final p = context.watch<PlayerController>();
    final dl = context.watch<Downloads>();
    final t = p.current;
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    final art = (landscape ? size.height * 0.55 : size.width * 0.8).clamp(
      160.0,
      520.0,
    );

    if (t == null) {
      return const Scaffold(
        body: EmptyState(Icons.music_off, 'Nada en reproducción'),
      );
    }

    final details = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: landscape
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: Text(
            t.title,
            key: ValueKey(t.id),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: landscape ? TextAlign.start : TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          t.artist,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        if (p.error != null) ...[
          const SizedBox(height: 8),
          Text(p.error!, style: const TextStyle(color: Colors.redAccent)),
        ],
        const SizedBox(height: 24),
        const SeekBar(),
        const SizedBox(height: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const TransportControls(big: true, autofocusPlay: true),
            const SizedBox(width: 8),
            FavoriteButton(t),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: _lyrics ? 'Ocultar letra' : 'Ver letra',
              isSelected: _lyrics,
              onPressed: () => setState(() => _lyrics = !_lyrics),
              icon: const Icon(Icons.lyrics_outlined),
            ),
            IconButton(
              tooltip: 'Sonido y calidad',
              onPressed: () => showSoundSheet(context),
              icon: const Icon(Icons.equalizer),
            ),
            IconButton(
              tooltip: 'Cola',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('Cola')),
                    body: const QueuePage(),
                  ),
                ),
              ),
              icon: const Icon(Icons.queue_music),
            ),
            IconButton(
              tooltip: 'Compartir',
              onPressed: () => shareTrack(t),
              icon: const Icon(Icons.share_outlined),
            ),
            IconButton(
              tooltip: 'Añadir a una lista',
              onPressed: () => addToPlaylistSheet(context, t),
              icon: const Icon(Icons.playlist_add),
            ),
            if (!kIsWeb) const SleepTimerButton(),
            if (dl.supported && t.isSong)
              dl.isDownloading(t)
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : IconButton(
                      tooltip: dl.isDownloaded(t) ? 'Descargada' : 'Descargar',
                      onPressed: dl.isDownloaded(t)
                          ? null
                          : () => dl.download(t),
                      icon: Icon(
                        dl.isDownloaded(t)
                            ? Icons.download_done
                            : Icons.download,
                      ),
                    ),
            if (!kIsWeb) const DevicesButton(),
          ],
        ),
        if (p.isRemote) ...[
          const SizedBox(height: 8),
          Text(
            'Reproduciendo en ${p.remoteName}',
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        ],
        if (hasVolumeControl || p.isRemote) ...[
          const SizedBox(height: 8),
          const VolumeControl(),
        ],
      ],
    );

    return Scaffold(
      body: GestureDetector(
        // Deslizar hacia abajo cierra la pantalla completa.
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 600) Navigator.maybePop(context);
        },
        child: Stack(
          children: [
            // Fondo: degradado con el color de la carátula o la carátula difuminada.
            Positioned.fill(child: Backdrop(t)),
            SafeArea(
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      tooltip: 'Cerrar',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.keyboard_arrow_down, size: 32),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: landscape
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (_lyrics && t.isSong)
                                    SizedBox(
                                      width: art * 1.2,
                                      height: size.height * 0.75,
                                      child: LyricsView(t),
                                    )
                                  else
                                    _cover(context, p, t, art),
                                  const SizedBox(width: 48),
                                  Flexible(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 560,
                                      ),
                                      child: details,
                                    ),
                                  ),
                                ],
                              )
                            : SingleChildScrollView(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_lyrics && t.isSong)
                                      SizedBox(
                                        height: art,
                                        child: LyricsView(t),
                                      )
                                    else
                                      _cover(context, p, t, art),
                                    const SizedBox(height: 32),
                                    details,
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Portada con gestos (deslizar = siguiente/anterior) y cambio animado.
  Widget _cover(BuildContext context, PlayerController p, Track t, double art) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -300) {
          _dir = 1;
          p.next();
        } else if (v > 300) {
          _dir = -1;
          p.previous();
        }
      },
      child: Hero(
        tag: 'np-art',
        child: AnimatedSwitcher(
          duration: Duration(milliseconds: still ? 0 : 320),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (c, a) {
            final incoming = c.key == ValueKey(t.id);
            final dx = (incoming ? 0.25 : -0.25) * _dir;
            return FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: Offset(dx, 0),
                  end: Offset.zero,
                ).animate(a),
                child: ScaleTransition(
                  scale: Tween(begin: 0.92, end: 1.0).animate(a),
                  child: c,
                ),
              ),
            );
          },
          child: Artwork(t, key: ValueKey(t.id), size: art, high: true),
        ),
      ),
    );
  }

  /// Dirección del último gesto (1 = siguiente, -1 = anterior).
  double _dir = 1;
}

class Backdrop extends StatefulWidget {
  const Backdrop(this.track, {super.key});
  final Track track;

  @override
  State<Backdrop> createState() => _BackdropState();
}

class _BackdropState extends State<Backdrop>
    with SingleTickerProviderStateMixin {
  // Fondo vivo: el degradado se desplaza lentamente (20 s por vuelta).
  late final _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 20),
  )..repeat();

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  static final Map<String, Color> _cache = {};
  Color? _color;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(Backdrop old) {
    super.didUpdateWidget(old);
    if (old.track != widget.track) _load();
  }

  Future<void> _load() async {
    final id = widget.track.id;
    if (_cache.containsKey(id)) {
      setState(() => _color = _cache[id]);
      return;
    }
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: CachedNetImage.of(widget.track.thumb),
        brightness: Brightness.dark,
      );
      _cache[id] = scheme.primary;
      if (mounted && widget.track.id == id) {
        setState(() => _color = scheme.primary);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final dynamic_ = context.select<Settings, bool>((s) => s.dynamicColor);
    final neon = context.select<Settings, bool>(
      (s) => s.style == AppStyle.neon,
    );
    if (neon) {
      // Estilo neón: degradado morado/rosa con un toque del color de la portada.
      return AnimatedContainer(
        duration: const Duration(milliseconds: 600),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF7B2FF7).withValues(alpha: 0.85),
              Color.lerp(
                const Color(0xFFF107A3),
                _color ?? const Color(0xFFF107A3),
                0.35,
              )!.withValues(alpha: 0.55),
              const Color(0xFF0D0820),
            ],
            stops: const [0, 0.45, 1],
          ),
        ),
      );
    }
    if (dynamic_ && _color != null) {
      final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (still) _drift.stop();
      return AnimatedBuilder(
        animation: _drift,
        builder: (_, _) {
          final a = _drift.value * 2 * math.pi;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 600),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(0.6 * math.sin(a), -1),
                end: Alignment(-0.6 * math.sin(a), 1),
                colors: [
                  _color!.withValues(alpha: 0.6),
                  Color.lerp(_color!, Colors.black, 0.7)!,
                  Colors.black,
                ],
                stops: [0, 0.5 + 0.1 * math.cos(a), 1],
              ),
            ),
          );
        },
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Opacity(
          opacity: 0.25,
          child: Image(
            image: CachedNetImage.of(widget.track.thumb),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox(),
          ),
        ),
        Container(color: Colors.black.withValues(alpha: 0.6)),
      ],
    );
  }
}
