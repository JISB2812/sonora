import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:flutter/foundation.dart';

import '../core/platform.dart';
import '../core/downloads.dart';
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
    data: buildTheme(Brightness.dark),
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
        Text(
          t.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: landscape ? TextAlign.start : TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.bold),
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
            if (!kIsWeb) const SleepTimerButton(),
            if (dl.supported)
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
      body: Stack(
        children: [
          // Fondo difuminado con la carátula.
          Positioned.fill(
            child: Opacity(
              opacity: 0.25,
              child: Image.network(
                t.thumb,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox(),
              ),
            ),
          ),
          Positioned.fill(
            child: Container(color: Colors.black.withValues(alpha: 0.6)),
          ),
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
                                if (_lyrics)
                                  SizedBox(
                                    width: art * 1.2,
                                    height: size.height * 0.75,
                                    child: LyricsView(t),
                                  )
                                else
                                  Artwork(t, size: art, high: true),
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
                                  if (_lyrics)
                                    SizedBox(height: art, child: LyricsView(t))
                                  else
                                    Artwork(t, size: art, high: true),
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
    );
  }
}
