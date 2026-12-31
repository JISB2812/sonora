import 'dart:math' as math;
import 'dart:ui' as ui;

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
import '../core/library.dart';
import '../core/models.dart';
import '../core/player_controller.dart';
import '../core/settings.dart';
import 'controls.dart';
import 'devices_sheet.dart';
import 'drive_page.dart';
import 'artist_page.dart' show openArtist;
import 'immersive.dart';
import 'lyrics_view.dart';
import 'kit/tokens.dart';
import 'notices.dart';
import 'player_skins.dart';
import 'sleep_timer.dart';
import 'theme.dart';
import 'widgets.dart';
import 'kit/watch_player.dart';

/// Vista de reproducción a pantalla completa (ideal para TV).
class NowPlayingPage extends StatefulWidget {
  const NowPlayingPage({super.key, this.cover = 'np-art'});

  /// La portada desde donde se abrió, que viaja hasta el centro.
  final Object cover;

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
    if (!skinned) {
      // Original: el acento elegido, tal cual, en el botón y la barra.
      final accent = Color(s.accent);
      theme = theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          primary: accent,
          onPrimary:
              contrastRatio(Colors.white, accent) >=
                  contrastRatio(Colors.black, accent)
              ? Colors.white
              : Colors.black,
        ),
      );
    }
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
    final p = watchPlayer(context);
    final s = context.watch<Settings>();
    final o = SkinOpts.of(s);
    final skinned = o.skin.id != 'original';
    final t = p.current;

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

    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    // Con la letra a la vista, el fondo se apaga también detrás de ella.
    final reading = _lyrics && t.isSong;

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
            // Velo del color del estilo detrás de los textos y controles: el
            // dibujo del fondo se ve alrededor del objeto y no compite con
            // lo que hay que leer.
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
                          ? const [0, 0.12, 0.58, 1]
                          : const [0, 0.12, 0.3, 0.6, 1],
                      colors: [
                        for (final k
                            in landscape
                                ? [
                                    reading ? 0.8 : 0.35,
                                    reading ? 0.8 : 0.2,
                                    0.82,
                                    0.82,
                                  ]
                                : reading
                                ? const [0.7, 0.8, 0.8, 0.84, 0.86]
                                : const [0.6, 0.2, 0.15, 0.82, 0.86])
                          bg.withValues(alpha: k),
                      ],
                    ),
                  ),
                ),
              ),
            SafeArea(
              minimum: DeviceInfo.form == DeviceForm.tv
                  ? SonoraTokens.tvSafe
                  : EdgeInsets.zero,
              child: Column(
                children: [
                  _topBar(context, p, o),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => landscape
                          ? _wide(context, box, p, t, o)
                          : _tall(context, box, p, t, o),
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

  /// Parado (celular y tablet): objeto arriba, centrado en el aire que
  /// sobra; textos y controles juntos al alcance del pulgar.
  Widget _tall(
    BuildContext context,
    BoxConstraints box,
    PlayerController p,
    Track t,
    SkinOpts o,
  ) {
    final width = math.min(box.maxWidth, 640.0);
    final reading = _lyrics && t.isSong;
    final details = Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: SizedBox(
        width: width,
        child: _details(context, p, t, o, dense: box.maxHeight < 620),
      ),
    );
    Widget stage(double art, double height) => reading
        ? SizedBox(
            width: width,
            height: height,
            child: LyricsView(
              t,
              // Sin letra: se ve la portada en su lugar.
              fallback: _cover(context, p, t, art, o),
            ),
          )
        : SizedBox(
            height: height,
            child: Center(child: _cover(context, p, t, art, o)),
          );
    // Con letra del sistema muy grande o poco alto no entra todo: se desplaza.
    final grow = MediaQuery.textScalerOf(context).scale(20) / 20;
    if (box.maxHeight < 560 + (grow - 1) * 320) {
      final art = math.min(width - 48, 260.0);
      return SingleChildScrollView(
        child: Center(child: Column(children: [stage(art, art + 24), details])),
      );
    }
    // Los controles miden lo que miden; el objeto usa todo lo que sobra.
    return Center(
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, room) => stage(
                math
                    .min(width - 48, room.maxHeight - 20)
                    .clamp(80.0, 600.0)
                    .toDouble(),
                room.maxHeight,
              ),
            ),
          ),
          details,
        ],
      ),
    );
  }

  /// Acostado (TV y PC): objeto a la izquierda y controles a la derecha,
  /// como un solo bloque centrado.
  Widget _wide(
    BuildContext context,
    BoxConstraints box,
    PlayerController p,
    Track t,
    SkinOpts o,
  ) {
    final gap = (box.maxWidth * 0.045).clamp(16.0, 72.0);
    final art = math
        .min(box.maxHeight - 32, box.maxWidth * 0.42)
        .clamp(140.0, 620.0)
        .toDouble();
    final lyrics = _lyrics && t.isSong;
    return Center(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(width: 16),
          if (lyrics)
            SizedBox(
              width: art,
              height: box.maxHeight - 16,
              child: LyricsView(t, fallback: _cover(context, p, t, art, o)),
            )
          else
            _cover(context, p, t, art, o),
          SizedBox(width: gap - 24),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: SingleChildScrollView(
                child: _details(context, p, t, o, dense: box.maxHeight < 400),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Arriba: cerrar · de dónde suena · estilo.
  Widget _topBar(BuildContext context, PlayerController p, SkinOpts o) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Cerrar',
            iconSize: 30,
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  p.isRemote
                      ? 'En ${p.remoteName}'
                      : p.loading
                      ? 'Preparando…'
                      : p.queueSource == null
                      ? 'Reproduciendo'
                      : 'Desde ${p.queueSource}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: p.isRemote ? scheme.primary : scheme.onSurface,
                  ),
                ),
                if (p.queue.length > 1)
                  Text(
                    '${p.index + 1} de ${p.queue.length}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Estilo del reproductor',
            onPressed: () => showSkinSheet(context),
            icon: const Icon(Icons.palette_outlined),
          ),
        ],
      ),
    );
  }

  /// Título, barra de progreso, botones y acciones.
  Widget _details(
    BuildContext context,
    PlayerController p,
    Track t,
    SkinOpts o, {
    required bool dense,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final skinned = o.skin.id != 'original';
    // La letra de 8 bits no trae mayúsculas con tilde de cuerpo entero.
    String up(String v) => o.skin.upper && o.skin.fx.titleFont != 'PressStart2P'
        ? v.toUpperCase()
        : v;
    final wide = MediaQuery.sizeOf(context).shortestSide >= 500;
    final face = _TitleFace.of(o);
    const side = EdgeInsets.symmetric(horizontal: 24);
    final vu = o.skin.fx.viz == VizStyle.vu;
    final volume = hasVolumeControl || p.isRemote;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 24, right: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      layoutBuilder: (now, old) => Stack(
                        alignment: Alignment.centerLeft,
                        children: [...old, ?now],
                      ),
                      child: _FitTitle(
                        up(t.title),
                        key: ValueKey(t.id),
                        style: TextStyle(
                          fontFamily:
                              face.font ??
                              theme.textTheme.titleLarge?.fontFamily,
                          fontWeight: face.weight,
                          height: face.height,
                          letterSpacing: face.spacing,
                          color: scheme.onSurface,
                        ),
                        max: face.size * (wide ? 1.22 : 1),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: t.isSong && t.artist.isNotEmpty
                          ? () => openArtist(context, t.artist)
                          : null,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                t.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontSize: wide ? 19 : 17,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            if (t.isSong && t.artist.isNotEmpty)
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: scheme.onSurfaceVariant,
                              ),
                          ],
                        ),
                      ),
                    ),
                    _NoteLine(t),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FavoriteButton(t, size: 30),
            ],
          ),
        ),
        if (p.error != null)
          Padding(
            padding: side.copyWith(bottom: 8),
            child: Text(
              p.error!,
              style: TextStyle(
                color: scheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (skinned && o.viz && !dense)
          Padding(
            padding: side.copyWith(top: 4),
            child: SkinBars(o, height: vu ? 44 : 26),
          ),
        const SeekBar(chapters: true),
        SizedBox(height: dense ? 0 : 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: const TransportControls(big: true, autofocusPlay: true),
            ),
          ),
        ),
        SizedBox(height: dense ? 4 : 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: _actions(context, p, t),
            ),
          ),
        ),
        if (volume) const Center(child: VolumeControl(sliderWidth: 200)),
      ],
    );
  }

  /// Lo que más se usa, a la vista; el resto, en «Más».
  Widget _actions(BuildContext context, PlayerController p, Track t) {
    final dl = context.watch<Downloads>();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          tooltip: _lyrics ? 'Ocultar letra' : 'Ver letra',
          isSelected: _lyrics,
          onPressed: () => setState(() => _lyrics = !_lyrics),
          icon: const Icon(Icons.lyrics_outlined),
          selectedIcon: const Icon(Icons.lyrics),
        ),
        IconButton(
          tooltip: 'Sonido y calidad',
          onPressed: () => showSoundSheet(context),
          icon: const Icon(Icons.equalizer_rounded),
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
          icon: const Icon(Icons.queue_music_rounded),
        ),
        if (!kIsWeb) const DevicesButton(),
        // El temporizador solo aparece acá si está corriendo.
        if (!kIsWeb && (p.sleepAt != null || p.sleepAfterTrack))
          const SleepTimerButton(),
        if (dl.isDownloading(t))
          const SizedBox.square(
            dimension: 48,
            child: Padding(
              padding: EdgeInsets.all(14),
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                semanticsLabel: 'Descargando',
              ),
            ),
          ),
        IconButton(
          tooltip: 'Más opciones',
          onPressed: () => showNowPlayingMore(context, t),
          icon: Badge(
            isLabelVisible: p.notices.isNotEmpty,
            smallSize: 7,
            child: const Icon(Icons.more_horiz_rounded),
          ),
        ),
      ],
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
    final disco = context.select<Settings, bool>(
      (s) => s.playerLayout == 'disco',
    );
    // La clave lleva la canción (para animar el cambio) y el diseño.
    final key = ValueKey((t.id, disco));
    final cover = disco
        // Diseño Disco: vinilo negro con el color del estilo (02.25, 03.36).
        ? SkinCover(
            SkinOpts(PlayerSkin.byId('tocadiscos'), {
              'color': o.color.toARGB32(),
              'variant': 2,
              'motion': o.motion,
            }),
            t,
            art,
            key: key,
          )
        : SkinCover(o, t, art, key: key);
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
        tag: widget.cover,
        child: AnimatedSwitcher(
          duration: Duration(milliseconds: still ? 0 : 320),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (c, a) {
            final incoming = c.key == key;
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

/// Letra del título: cada tipografía luce a un tamaño distinto.
class _TitleFace {
  const _TitleFace(
    this.font,
    this.size, {
    this.weight = FontWeight.w400,
    this.height = 1.12,
    this.spacing = 0,
  });
  final String? font;
  final double size, height, spacing;
  final FontWeight weight;

  static _TitleFace of(SkinOpts o) {
    final font = o.skin.fx.titleFont ?? o.skin.font;
    return switch (font) {
      'Bangers' => const _TitleFace('Bangers', 36, height: 1.05, spacing: 0.8),
      'Cinzel' => const _TitleFace(
        'Cinzel',
        27,
        weight: FontWeight.w700,
        height: 1.15,
      ),
      'CourierPrime' => const _TitleFace(
        'CourierPrime',
        28,
        weight: FontWeight.w700,
        spacing: -0.8,
      ),
      'Limelight' => const _TitleFace('Limelight', 30, spacing: 0.2),
      'Orbitron' => const _TitleFace(
        'Orbitron',
        25,
        weight: FontWeight.w700,
        height: 1.2,
      ),
      'PressStart2P' => const _TitleFace('PressStart2P', 19, height: 1.5),
      'Quicksand' => const _TitleFace(
        'Quicksand',
        29,
        weight: FontWeight.w700,
        spacing: -0.3,
      ),
      'Rajdhani' => const _TitleFace(
        'Rajdhani',
        35,
        weight: FontWeight.w600,
        height: 1,
        spacing: 0.2,
      ),
      // `monospace` no existe en Windows; la nuestra va en la app.
      'ShareTechMono' ||
      'monospace' => const _TitleFace('ShareTechMono', 29, spacing: -0.4),
      'Shrikhand' => const _TitleFace('Shrikhand', 30, height: 1.15),
      _ => _TitleFace(
        font,
        28,
        weight: FontWeight.w800,
        height: 1.15,
        spacing: -0.4,
      ),
    };
  }
}

/// Título que se adapta: entero en una línea si entra casi al tamaño
/// pedido; si no, en dos, achicando hasta un mínimo legible.
class _FitTitle extends StatelessWidget {
  const _FitTitle(
    this.text, {
    super.key,
    required this.style,
    required this.max,
  });
  final String text;
  final TextStyle style;
  final double max;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final base = DefaultTextStyle.of(context).style.merge(style);
      final scaler = MediaQuery.textScalerOf(context);
      // La palabra más larga tiene que entrar entera en la línea.
      final word = text
          .split(' ')
          .reduce((a, b) => a.length >= b.length ? a : b);
      final tp = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: scaler,
      );
      bool fits(double size, int lines) {
        final st = base.copyWith(fontSize: size);
        tp
          ..maxLines = 1
          ..text = TextSpan(text: word, style: st)
          ..layout();
        if (tp.width > box.maxWidth) return false;
        tp
          ..maxLines = lines
          ..text = TextSpan(text: text, style: st)
          ..layout(maxWidth: box.maxWidth);
        return !tp.didExceedMaxLines;
      }

      var size = max * 0.56;
      search:
      for (final (from, to, lines) in [(1.0, 0.76, 1), (1.0, 0.56, 2)]) {
        for (var k = from; k >= to; k -= 0.06) {
          if (fits(max * k, lines)) {
            size = max * k;
            break search;
          }
        }
      }
      tp.dispose();
      return Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: base.copyWith(fontSize: size),
      );
    },
  );
}

/// Menú «Más»: lo que no hace falta tener siempre a la vista.
Future<void> showNowPlayingMore(BuildContext context, Track t) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => _MoreSheet(t, context),
    );

class _MoreSheet extends StatelessWidget {
  const _MoreSheet(this.track, this.page);
  final Track track;

  /// Contexto del reproductor: sigue vivo cuando la hoja se cierra.
  final BuildContext page;

  @override
  Widget build(BuildContext context) {
    final p = watchPlayer(context);
    final s = context.watch<Settings>();
    final dl = context.watch<Downloads>();
    final theme = Theme.of(context);
    final t = track;
    final sleeping = p.sleepAt != null || p.sleepAfterTrack;
    void go(VoidCallback f) {
      Navigator.pop(context);
      if (page.mounted) f();
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
              child: Row(
                children: [
                  Artwork(t, size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (t.isSong) RatingButtons(t),
                ],
              ),
            ),
            const Divider(height: 1),
            const SizedBox(height: 4),
            if (p.notices.isNotEmpty)
              ListTile(
                leading: const Badge(
                  smallSize: 7,
                  child: Icon(Icons.notifications_none_rounded),
                ),
                title: const Text('Avisos recientes'),
                onTap: () => go(() => showNotices(page, p)),
              ),
            ListTile(
              autofocus: true,
              leading: const Icon(Icons.playlist_add_rounded),
              title: const Text('Añadir a una lista'),
              onTap: () => go(() => addToPlaylistSheet(page, t)),
            ),
            if (dl.supported && t.isSong)
              ListTile(
                enabled: !dl.isDownloaded(t) && !dl.isDownloading(t),
                leading: Icon(
                  dl.isDownloaded(t)
                      ? Icons.download_done_rounded
                      : Icons.download_rounded,
                ),
                title: Text(
                  dl.isDownloaded(t)
                      ? 'Descargada'
                      : dl.isDownloading(t)
                      ? 'Descargando…'
                      : 'Descargar',
                ),
                onTap: () => go(() => dl.download(t)),
              ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Compartir'),
              onTap: () => go(() => shareTrack(t)),
            ),
            if (!kIsWeb) ...[
              ListTile(
                leading: Icon(
                  sleeping ? Icons.bedtime : Icons.bedtime_outlined,
                  color: sleeping ? theme.colorScheme.primary : null,
                ),
                title: const Text('Temporizador para dormir'),
                subtitle: !sleeping
                    ? null
                    : Text(
                        p.sleepAfterTrack
                            ? 'Se detendrá al terminar la canción'
                            : 'Se detendrá a las ${TimeOfDay.fromDateTime(p.sleepAt!).format(context)}',
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(56, 0, 16, 8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final m in const [15, 30, 45, 60, 90])
                      ActionChip(
                        label: Text('$m min'),
                        onPressed: () => p.setSleepTimer(m),
                      ),
                    ActionChip(
                      label: const Text('Al terminar'),
                      onPressed: () => p.setSleepTimer(0),
                    ),
                    if (sleeping)
                      ActionChip(
                        avatar: const Icon(Icons.close_rounded, size: 18),
                        label: const Text('Desactivar'),
                        onPressed: () => p.setSleepTimer(null),
                      ),
                  ],
                ),
              ),
            ],
            if (DeviceInfo.form == DeviceForm.phone ||
                DeviceInfo.form == DeviceForm.tablet)
              ListTile(
                leading: const Icon(Icons.directions_car_outlined),
                title: const Text('Modo auto'),
                onTap: () => go(
                  () => Navigator.of(
                    page,
                  ).push(MaterialPageRoute(builder: (_) => const DrivePage())),
                ),
              ),
            SwitchListTile(
              secondary: const Icon(Icons.blur_on),
              title: const Text('Modo inmersivo'),
              subtitle: const Text('Fondo con los colores de la portada'),
              value: s.immersive,
              onChanged: s.setImmersive,
            ),
          ],
        ),
      ),
    );
  }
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

  /// Mismo tono de la portada, a una luz fija: el fondo queda profundo y el
  /// texto blanco se lee siempre, sea cual sea la imagen.
  static Color _tone(Color c, double light) {
    final h = HSLColor.fromColor(c);
    return h
        .withLightness(light)
        .withSaturation((h.saturation * 1.1).clamp(0.12, 0.55))
        .toColor();
  }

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
                  _tone(_color!, 0.34),
                  _tone(_color!, 0.17),
                  const Color(0xFF08080A),
                ],
                stops: [0, 0.48 + 0.08 * math.cos(a), 1],
              ),
            ),
          );
        },
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        // Mientras no hay color: la portada, chica y muy difuminada (quieta,
        // se calcula una sola vez).
        RepaintBoundary(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: 48,
              sigmaY: 48,
              tileMode: TileMode.mirror,
            ),
            child: Image(
              image: ResizeImage(
                CachedNetImage.of(widget.track.thumb),
                width: 48,
              ),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox(),
            ),
          ),
        ),
        Container(color: Colors.black.withValues(alpha: 0.6)),
      ],
    );
  }
}

/// Tu nota sobre la canción que suena (plan 2 · 06.41), en un renglón;
/// tocarla la abre para leerla entera o cambiarla.
class _NoteLine extends StatelessWidget {
  const _NoteLine(this.track);
  final Track track;

  @override
  Widget build(BuildContext context) {
    final note = context.select<Library, String?>((l) => l.noteOf(track));
    if (note == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => editNote(context, track),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sticky_note_2_outlined, size: 16, color: scheme.primary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                note,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                semanticsLabel: 'Tu nota: $note',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
