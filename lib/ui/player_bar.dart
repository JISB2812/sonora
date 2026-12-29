import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:flutter/foundation.dart';

import '../core/device_form.dart';
import '../core/library.dart';
import '../core/mini_window.dart';
import '../core/perf_probe.dart';
import '../core/platform.dart';
import '../core/power.dart';
import '../core/settings.dart';
import 'artist_page.dart' show openArtist;
import 'controls.dart';
import 'devices_sheet.dart';
import 'now_playing.dart';
import 'queue_page.dart' show QueuePanel;
import 'widgets.dart';
import 'kit/surface.dart';
import 'kit/tokens.dart';
import 'kit/components.dart';
import '../core/metrics.dart';
import 'kit/breakpoints.dart';
import 'kit/watch_player.dart';

/// Abre el reproductor completo (también desde la barra lateral de la TV).
///
/// [cover]: la portada desde donde se abre; por defecto, la de la barra.
void openNowPlaying(BuildContext context, {Object cover = 'np-art'}) {
  QualityMetrics.recordScreen('Reproductor');
  Navigator.of(context).push(slideUpRoute(NowPlayingPage(cover: cover)));
}

class PlayerBar extends StatelessWidget {
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final p = watchPlayer(context);
    final t = p.current;
    if (t == null) return const SizedBox.shrink();
    final wide = MediaQuery.sizeOf(context).width >= Breakpoints.wideBar;
    final tv = DeviceInfo.form == DeviceForm.tv;
    final roomy = MediaQuery.sizeOf(context).width >= 1100;

    void openFull() => openNowPlaying(context);

    final info = GestureDetector(
      // Gestos: deslizar a los lados cambia de canción; hacia arriba abre.
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -250) p.next();
        if (v > 250) p.previous();
      },
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -250) openFull();
      },
      child: InkWell(
        onTap: openFull,
        customBorder: context.surface.shape(context.surface.tileRadius),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              Artwork(t, size: 52, heroTag: 'np-art'),
              const SizedBox(width: 12),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(
                        begin: const Offset(0.08, 0),
                        end: Offset.zero,
                      ).animate(a),
                      child: c,
                    ),
                  ),
                  layoutBuilder: (cur, prev) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...prev, ?cur],
                  ),
                  child: Column(
                    key: ValueKey(t.id),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        t.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      GestureDetector(
                        // Tocar el artista abre su página.
                        onTap:
                            p.error == null && !p.loading && t.artist.isNotEmpty
                            ? () => openArtist(context, t.artist)
                            : null,
                        child: Text(
                          p.error ??
                              (p.loading
                                  ? 'Buscando la mejor fuente…'
                                  : null) ??
                              (p.isRemote
                                  ? 'En ${p.remoteName} · ${t.artist}'
                                  : t.artist),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.error != null
                                ? Theme.of(context).colorScheme.error
                                : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final sf = context.surface;
    final bar = Material(
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        verticalDirection: wide ? VerticalDirection.down : VerticalDirection.up,
        children: [
          if (!wide)
            // Progreso suave: interpola entre las actualizaciones del reproductor.
            PlayerProgress(
              (_, now) => TweenAnimationBuilder<double>(
                tween: Tween(end: now),
                duration: const Duration(milliseconds: 300),
                builder: (_, v, _) =>
                    LinearProgressIndicator(minHeight: 2.5, value: v),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: wide
                ? Row(
                    children: [
                      Expanded(flex: 3, child: info),
                      Expanded(
                        flex: tv ? 5 : 4,
                        // TV: en un solo renglón, para dejarle más alto al
                        // contenido.
                        child: tv
                            ? const Row(
                                children: [
                                  TransportControls(),
                                  Expanded(child: SeekBar()),
                                ],
                              )
                            : const Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [TransportControls(), SeekBar()],
                              ),
                      ),
                      // Ancho propio (no flexible): con todos los botones no
                      // entraba en ventanas de menos de 1200 px.
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FavoriteButton(t),
                          if (!kIsWeb) const DevicesButton(),
                          if (QueuePanel.fits(context))
                            IconButton(
                              tooltip: 'Mostrar u ocultar la cola',
                              onPressed: () =>
                                  QueuePanel.toggle(context.read<Library>()),
                              icon: const Icon(Icons.queue_music),
                            ),
                          if (hasVolumeControl || p.isRemote)
                            VolumeControl(sliderWidth: roomy ? 120 : 88),
                          if (MiniWindow.supported && roomy)
                            const IconButton(
                              tooltip: 'Mini reproductor (siempre visible)',
                              onPressed: MiniWindow.enter,
                              icon: Icon(Icons.picture_in_picture_alt),
                            ),
                          IconButton(
                            tooltip: 'Pantalla completa',
                            onPressed: openFull,
                            icon: const Icon(Icons.open_in_full),
                          ),
                        ],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: info),
                      if (!kIsWeb) const DevicesButton(),
                      IconButton(
                        iconSize: 32,
                        onPressed: p.togglePlay,
                        tooltip: p.playing ? 'Pausar' : 'Reproducir',
                        icon: PlayPauseIcon(playing: p.playing),
                      ),
                      IconButton(
                        tooltip: 'Siguiente',
                        onPressed: p.next,
                        icon: const Icon(Icons.skip_next_rounded),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
    // Cápsula flotante con margen, sombra y, si el equipo da para eso, el
    // fondo del estilo desenfocado detrás (plan 2 · 02.28).
    final styled = context.select<Settings, bool>(
      (s) => s.appSkin && s.playerSkin != 'original',
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        SonoraTokens.s2,
        SonoraTokens.s1,
        SonoraTokens.s2,
        // La TV ya tiene su margen y le falta alto.
        tv ? 0 : SonoraTokens.s2,
      ),
      child: ListenableBuilder(
        listenable: Listenable.merge([PerfProbe.lowEnd, Power.saving]),
        builder: (_, child) => SurfaceCard(
          raised: true,
          // Los estilos de esquina recta conservan la suya.
          radius: sf.radius >= 12 ? 20 : null,
          blur: styled && !tv && !PerfProbe.lowEnd.value && !Power.saving.value,
          child: child!,
        ),
        child: bar,
      ),
    );
  }
}
