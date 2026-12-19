part of '../home_page.dart';

// Tarjetas y estantes del Inicio.

class _QuickItem {
  _QuickItem.track(this.label, Track t, this.onTap, {this.track})
    : art = t,
      icon = null,
      color = null;
  _QuickItem.icon(this.label, IconData this.icon, Color this.color, this.onTap)
    : art = null,
      track = null;
  final String label;
  final Track? art;
  final Track? track;
  final IconData? icon;
  final Color? color;
  final VoidCallback onTap;
}

class _QuickTile extends StatelessWidget {
  const _QuickTile(this.item, {this.autofocus = false});
  final _QuickItem item;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final t = item.track;
    final current = context.select<PlayerController, bool>(
      (p) => t != null && p.current == t,
    );
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          autofocus: autofocus,
          onTap: item.onTap,
          onLongPress: t == null ? null : () => showTrackActions(context, t),
          child: Row(
            children: [
              SizedBox(
                width: 58,
                height: 58,
                child: item.art != null
                    ? Image(
                        image: CachedNetImage.of(item.art!.thumb),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(Icons.music_note),
                      )
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              item.color!,
                              item.color!.withValues(alpha: 0.5),
                            ],
                          ),
                        ),
                        child: Icon(item.icon, color: Colors.white),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: current ? scheme.primary : null,
                  ),
                ),
              ),
              if (current)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: PlayingBars(),
                ),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoodCard extends StatelessWidget {
  const _MoodCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    child: Material(
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [color, color.withValues(alpha: 0.6)],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(icon, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Tarjeta de mix: portada en mosaico con color y botón de reproducir.
class _MixCard extends StatelessWidget {
  const _MixCard({
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.color,
    required this.size,
  });
  final String title;
  final String subtitle;
  final List<Track> tracks;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final covers = tracks.take(4).toList();
    return Pressable(
      child: SizedBox(
        width: size,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openList(context, title, tracks),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: size,
                      height: size,
                      color: color,
                      child: covers.length < 4
                          ? Image(
                              image: CachedNetImage.of(covers.first.thumb),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const SizedBox(),
                            )
                          : GridView.count(
                              crossAxisCount: 2,
                              physics: const NeverScrollableScrollPhysics(),
                              padding: EdgeInsets.zero,
                              children: [
                                for (final c in covers)
                                  Image(
                                    image: CachedNetImage.of(c.thumb),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const SizedBox(),
                                  ),
                              ],
                            ),
                    ),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            color.withValues(alpha: 0.85),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    bottom: 8,
                    right: 10,
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 6,
                    top: 6,
                    child: IconButton.filled(
                      tooltip: 'Reproducir $title',
                      onPressed: () =>
                          context.read<PlayerController>().playList(tracks),
                      icon: const Icon(Icons.play_arrow),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fila horizontal de canciones cargada bajo demanda, con esqueleto de carga,
/// reintento si falla y botones "Reproducir" y "Ver todo".
class _Shelf extends StatefulWidget {
  const _Shelf({
    super.key,
    required this.title,
    required this.loader,
    required this.size,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final double size;
  final Future<List<Track>> Function(MusicSource) loader;

  @override
  State<_Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<_Shelf> {
  late Future<List<Track>> _future = _load();

  Future<List<Track>> _load() => widget
      .loader(context.read<MusicSource>())
      .timeout(const Duration(seconds: 25));

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return FutureBuilder<List<Track>>(
      future: _future,
      builder: (context, snap) {
        final items = snap.data ?? const <Track>[];
        final done = snap.connectionState == ConnectionState.done;
        if (done && !snap.hasError && items.isEmpty) return const SizedBox();
        final Widget body;
        if (snap.hasError) {
          body = Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('No se pudo cargar esta sección'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _future = _load()),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                ),
              ],
            ),
          );
        } else if (!done) {
          body = ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: 6,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, _) => _Skeleton(size: size),
          );
        } else {
          body = ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => _TrackCard(
              items[i],
              size: size,
              onTap: () =>
                  context.read<PlayerController>().playList(items, start: i),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionTitle(
              widget.title,
              subtitle: widget.subtitle,
              trailing: items.isEmpty
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Reproducir todo',
                          onPressed: () =>
                              context.read<PlayerController>().playList(items),
                          icon: const Icon(Icons.play_circle_fill),
                        ),
                        TextButton(
                          onPressed: () =>
                              _openList(context, widget.title, items),
                          child: const Text('Ver todo'),
                        ),
                      ],
                    ),
            ),
            SizedBox(height: size + 48, child: body),
          ],
        );
      },
    );
  }
}

class _TrackCard extends StatelessWidget {
  const _TrackCard(this.track, {required this.size, required this.onTap});
  final Track track;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final current = context.select<PlayerController, bool>(
      (p) => p.current == track,
    );
    final scheme = Theme.of(context).colorScheme;
    final offline = context.select<Downloads, bool>(
      (d) => d.isDownloaded(track),
    );
    return Pressable(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        onLongPress: () => showTrackActions(context, track),
        child: SizedBox(
          width: size,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  Artwork(track, size: size),
                  if (offline)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.download_done,
                              size: 12,
                              color: Colors.white,
                            ),
                            SizedBox(width: 3),
                            Text(
                              'Offline',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (current)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: scheme.primary,
                        child: PlayingBars(size: 14, color: scheme.onPrimary),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: current ? scheme.primary : null,
                ),
              ),
              Text(
                track.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Marcador de carga que late suavemente.
class _Skeleton extends StatefulWidget {
  const _Skeleton({required this.size});
  final double size;

  @override
  State<_Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<_Skeleton>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.onSurface;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) _c.stop();
    return FadeTransition(
      opacity: still
          ? const AlwaysStoppedAnimation(0.1)
          : Tween(begin: 0.05, end: 0.14).animate(_c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: base,
              borderRadius: BorderRadius.circular(widget.size > 100 ? 16 : 6),
            ),
          ),
          const SizedBox(height: 8),
          Container(width: widget.size * 0.8, height: 10, color: base),
          const SizedBox(height: 6),
          Container(width: widget.size * 0.5, height: 10, color: base),
        ],
      ),
    );
  }
}

/// Color del cielo según la hora: amanecer, día, atardecer y noche.
Color skyColor(DateTime t, Color day) {
  const stops = <(double, Color)>[
    (0, Color(0xFF283593)), // noche
    (5.5, Color(0xFF3949AB)),
    (7, Color(0xFFFF8A50)), // amanecer
    (10, Color(0x00000000)), // día: color de acento
    (17, Color(0x00000000)),
    (19, Color(0xFFFF4F81)), // atardecer
    (21, Color(0xFF5E35B1)),
    (24, Color(0xFF283593)),
  ];
  final h = t.hour + t.minute / 60;
  for (var i = 0; i < stops.length - 1; i++) {
    final (a, ca) = stops[i];
    final (b, cb) = stops[i + 1];
    if (h >= a && h <= b) {
      Color fix(Color c) => c.a == 0 ? day : c;
      return Color.lerp(fix(ca), fix(cb), (h - a) / (b - a))!;
    }
  }
  return day;
}
