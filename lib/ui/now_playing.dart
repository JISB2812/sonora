import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/image_cache.dart';

import 'playlists_page.dart' show addToPlaylistSheet;
import 'queue_page.dart';
import 'sound_controls.dart';

import 'package:flutter/foundation.dart';

import '../core/platform.dart';
import '../core/device_form.dart';
import '../core/downloads.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import '../core/settings.dart';
import 'controls.dart';
import 'devices_sheet.dart';
import 'drive_page.dart';
import 'artist_page.dart' show openArtist;
import 'immersive.dart';
import 'lyrics_view.dart';
import 'notices.dart';
import 'player_skins.dart';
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
  late bool _lyrics = context.read<Settings>().playerLayout == 'letra';

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final o = SkinOpts.of(s);
    final skinned = o.skin.id != 'original';
    // Inmersivo: fondo oscuro con la portada, pero con los controles del
    // estilo elegido.
    var theme = buildTheme(
      Brightness.dark,
      seed: skinned ? o.color : Color(s.accent),
      style: s.style,
      skin: skinned && !s.immersive ? o : null,
    );
    if (skinned && s.immersive) {
      theme = theme.copyWith(
        extensions: [...theme.extensions.values, SkinLook(o)],
      );
    }
    return Theme(
      data: theme,
      child: Builder(builder: _build),
    );
  }

  Widget _build(BuildContext context) {
    final p = context.watch<PlayerController>();
    final dl = context.watch<Downloads>();
    final s = context.watch<Settings>();
    final o = SkinOpts.of(s);
    final skinned = o.skin.id != 'original';
    final t = p.current;
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    final art = (landscape ? size.height * 0.55 : size.width * 0.8).clamp(
      160.0,
      520.0,
    );

    if (t == null) {
      return Scaffold(
        body: EmptyState(
          Icons.music_off,
          'Nada en reproducción',
          actionLabel: 'Buscar música',
          onAction: () => EmptyState.goSearch(context),
        ),
      );
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    String up(String v) => o.skin.upper ? v.toUpperCase() : v;
    final titleStyle = theme.textTheme.headlineSmall?.copyWith(
      fontWeight: o.skin.fx.titleFont == null ? FontWeight.bold : null,
      fontFamily: skinned ? o.skin.fx.titleFont ?? o.skin.font : null,
      color: skinned ? Color.lerp(scheme.onSurface, o.color, 0.15) : null,
      letterSpacing: o.skin.upper ? 1.2 : null,
    );
    final align = landscape
        ? CrossAxisAlignment.start
        : CrossAxisAlignment.start;

    // Título + artista (tocar el artista abre su página) + favorito.
    final heading = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: align,
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Text(
                  up(t.title),
                  key: ValueKey(t.id),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle,
                ),
              ),
              const SizedBox(height: 4),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: t.isSong && t.artist.isNotEmpty
                    ? () => openArtist(context, t.artist)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          up(t.artist),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFamily: skinned ? o.skin.font : null,
                          ),
                        ),
                      ),
                      if (t.isSong && t.artist.isNotEmpty)
                        Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        FavoriteButton(t),
      ],
    );

    final actions = Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (t.isSong) RatingButtons(t),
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
        if (DeviceInfo.form == DeviceForm.phone ||
            DeviceInfo.form == DeviceForm.tablet)
          IconButton(
            tooltip: 'Modo auto',
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const DrivePage())),
            icon: const Icon(Icons.directions_car_outlined),
          ),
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
                  onPressed: dl.isDownloaded(t) ? null : () => dl.download(t),
                  icon: Icon(
                    dl.isDownloaded(t) ? Icons.download_done : Icons.download,
                  ),
                ),
        if (!kIsWeb) const DevicesButton(),
      ],
    );

    final details = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        if (p.error != null) ...[
          const SizedBox(height: 8),
          Text(p.error!, style: const TextStyle(color: Colors.redAccent)),
        ],
        const SizedBox(height: 12),
        if (skinned && o.viz) ...[
          SkinBars(o, height: 28),
          const SizedBox(height: 4),
        ],
        const SeekBar(chapters: true),
        const SizedBox(height: 4),
        const Center(child: TransportControls(big: true, autofocusPlay: true)),
        const SizedBox(height: 4),
        actions,
        if (p.isRemote) ...[
          const SizedBox(height: 8),
          Text(
            'Reproduciendo en ${p.remoteName}',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.primary),
          ),
        ],
        if (hasVolumeControl || p.isRemote) ...[
          const SizedBox(height: 8),
          const VolumeControl(),
        ],
      ],
    );

    // Arriba: cerrar · "Reproduciendo n de N" · estilo · inmersivo.
    final topBar = Row(
      children: [
        IconButton(
          tooltip: 'Cerrar',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.keyboard_arrow_down, size: 32),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                up(
                  p.queueSource == null
                      ? 'Reproduciendo'
                      : 'Desde ${p.queueSource}',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  letterSpacing: 1.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (p.queue.length > 1)
                Text(
                  '${p.index + 1} de ${p.queue.length}',
                  style: theme.textTheme.labelMedium,
                ),
            ],
          ),
        ),
        if (p.notices.isNotEmpty)
          IconButton(
            tooltip: 'Avisos recientes',
            onPressed: () => showNotices(context, p),
            icon: const Icon(Icons.notifications_none),
          ),
        IconButton(
          tooltip: s.immersive ? 'Salir del modo inmersivo' : 'Modo inmersivo',
          isSelected: s.immersive,
          onPressed: () => s.setImmersive(!s.immersive),
          icon: const Icon(Icons.blur_on),
        ),
        IconButton(
          tooltip: 'Estilo del reproductor',
          onPressed: () => showSkinSheet(context),
          icon: const Icon(Icons.palette_outlined),
        ),
      ],
    );

    final lyricsBox = LyricsView(
      t,
      // Sin letra: se ve la portada en su lugar.
      fallback: _cover(context, p, t, art * (landscape ? 0.9 : 0.85), o),
    );

    return Scaffold(
      body: GestureDetector(
        // Deslizar hacia abajo cierra la pantalla completa.
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 600) Navigator.maybePop(context);
        },
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 500),
                child: s.immersive
                    ? ImmersiveBackground(t, key: const ValueKey('imm'))
                    : skinned
                    ? SkinBackground(o, key: ValueKey('sk-${o.skin.id}'))
                    : Backdrop(t, key: const ValueKey('bd')),
              ),
            ),
            // Velo del color del estilo detrás de los controles, para que el
            // dibujo del fondo no compita con los textos y botones.
            if (skinned && !s.immersive)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: landscape
                          ? Alignment.centerLeft
                          : Alignment.topCenter,
                      end: landscape
                          ? Alignment.centerRight
                          : Alignment.bottomCenter,
                      stops: landscape
                          ? const [0, 0.24, 0.42, 1]
                          : const [0, 0.14, 0.54, 1],
                      colors: [
                        for (final k in const [0.3, 0.0, 0.62, 0.62])
                          theme.scaffoldBackgroundColor.withValues(alpha: k),
                      ],
                    ),
                  ),
                ),
              ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: topBar,
                  ),
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: landscape
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (_lyrics && t.isSong)
                                    SizedBox(
                                      width: art * 1.2,
                                      height: size.height * 0.75,
                                      child: lyricsBox,
                                    )
                                  else
                                    _cover(context, p, t, art, o),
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
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 560,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const SizedBox(height: 8),
                                      if (_lyrics && t.isSong)
                                        SizedBox(height: art, child: lyricsBox)
                                      else
                                        _cover(context, p, t, art, o),
                                      const SizedBox(height: 24),
                                      details,
                                    ],
                                  ),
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
  Widget _cover(
    BuildContext context,
    PlayerController p,
    Track t,
    double art,
    SkinOpts o,
  ) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final immersive = context.select<Settings, bool>((s) => s.immersive);
    final disco =
        context.select<Settings, bool>((s) => s.playerLayout == 'disco') &&
        o.core != SkinCore.vinilo;
    Widget cover = disco
        // Diseño Disco: vinilo negro con el color del estilo (02.25, 03.36).
        ? SkinCover(
            SkinOpts(PlayerSkin.byId('tocadiscos'), {
              'color': o.color.toARGB32(),
              'variant': 2,
              'motion': o.motion,
            }),
            t,
            art,
            key: ValueKey('disco-${t.id}'),
          )
        : o.skin.id == 'original'
        ? Artwork(t, key: ValueKey(t.id), size: art, high: true)
        : SkinCover(o, t, art, key: ValueKey(t.id));
    if (immersive && o.skin.id == 'original') {
      // Inmersivo: la portada flota con una sombra de su propio color.
      cover = DecoratedBox(
        key: ValueKey(t.id),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: (CoverPalette.cached(t.id)?.colors.first ?? Colors.black)
                  .withValues(alpha: 0.6),
              blurRadius: 48,
              spreadRadius: 4,
            ),
          ],
        ),
        child: cover,
      );
    }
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
          child: cover,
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
