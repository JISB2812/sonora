part of '../home_page.dart';

// Tarjetas y estantes del Inicio.

class _QuickItem {
  _QuickItem.track(this.label, Track t, this.onTap, {this.track})
    : art = t,
      icon = null;
  _QuickItem.icon(this.label, IconData this.icon, this.onTap)
    : art = null,
      track = null;
  final String label;
  final Track? art;
  final Track? track;
  final IconData? icon;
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
    final sf = context.surface;
    return Pressable(
      shape: sf.shape(sf.tileRadius),
      child: SurfaceCard(
        radius: sf.tileRadius,
        autofocus: autofocus,
        onTap: item.onTap,
        onLongPress: t == null ? null : () => showTrackActions(context, t),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 58,
              child: item.art != null
                  ? Image(
                      image: CachedNetImage.of(item.art!.thumb),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          Icon(Icons.music_note, color: scheme.primary),
                    )
                  : ColoredBox(
                      color: scheme.primaryContainer,
                      child: Icon(item.icon, color: scheme.primary),
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                item.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontSize: 13,
                  height: 1.25,
                  color: current ? scheme.primary : null,
                ),
              ),
            ),
            if (current)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: PlayingBars(),
              ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

class _MoodCard extends StatelessWidget {
  const _MoodCard({
    required this.label,
    required this.icon,
    required this.tone,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sf = context.surface;
    return Pressable(
      shape: sf.shape(sf.tileRadius),
      child: SurfaceCard(
        radius: sf.tileRadius,
        color: Color.alphaBlend(
          tone.withValues(alpha: sf.light ? 0.1 : 0.13),
          sf.cardColor,
        ),
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Icon(icon, color: tone, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(height: 1.25),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Alto de un renglón de [size] px con el tamaño de letra elegido.
double _line(BuildContext context, double size) =>
    MediaQuery.textScalerOf(context).scale(size) * 1.5;

/// Alto del título y el artista debajo de una portada.
double _cardText(BuildContext context) =>
    12 + _line(context, 13) + _line(context, 12);

/// Título y bajada de una portada del Inicio.
class _CardText extends StatelessWidget {
  const _CardText(this.title, this.subtitle, {this.active = false});
  final String title, subtitle;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.textTheme.labelLarge?.copyWith(
            fontSize: 13,
            height: 1.4,
            color: active ? t.colorScheme.primary : null,
          ),
        ),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            height: 1.4,
            fontWeight: FontWeight.w400,
            color: t.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Tarjeta de mix: portadas en mosaico y botón de reproducir.
class _MixCard extends StatelessWidget {
  const _MixCard({
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.size,
  });
  final String title;
  final String subtitle;
  final List<Track> tracks;
  final double size;

  @override
  Widget build(BuildContext context) {
    final sf = context.surface;
    final covers = tracks.take(4).toList();
    Widget img(Track c) => Expanded(
      child: Image(
        image: CachedNetImage.of(c.thumb),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, _, _) => const SizedBox(),
      ),
    );
    return Pressable(
      shape: sf.cover,
      child: SizedBox(
        width: size,
        child: InkWell(
          customBorder: sf.cover,
          onTap: () => _openList(context, title, tracks),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  SurfaceClip(
                    child: Container(
                      width: size,
                      height: size,
                      color: sf.tonal,
                      // Mosaico con una hendija del color del fondo.
                      child: covers.length < 4
                          ? Row(children: [img(covers.first)])
                          : Column(
                              spacing: 2,
                              children: [
                                for (final i in const [0, 2])
                                  Expanded(
                                    child: Row(
                                      spacing: 2,
                                      children: [
                                        img(covers[i]),
                                        img(covers[i + 1]),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: PlayBadge(
                      size: 40,
                      tooltip: 'Reproducir $title',
                      onPressed: () =>
                          context.read<PlayerController>().playList(tracks),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _CardText(title, subtitle),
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
                          icon: const Icon(Icons.play_arrow_rounded),
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        SeeAllButton(
                          onPressed: () =>
                              _openList(context, widget.title, items),
                        ),
                      ],
                    ),
            ),
            SizedBox(height: size + _cardText(context), child: body),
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
      shape: context.surface.cover,
      child: InkWell(
        customBorder: context.surface.cover,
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
                          color: Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(
                            math.min(context.surface.radius, 6),
                          ),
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
              const SizedBox(height: 8),
              _CardText(track.title, track.artist, active: current),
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
              borderRadius: context.tokens.coverRadius,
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
