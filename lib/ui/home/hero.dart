part of '../home_page.dart';

// Recomendación principal del Inicio a ancho completo (plan 2 · 01.21, 02.24).

/// La portada va nítida y cuadrada a un costado; el resto de la tarjeta
/// toma su color desenfocado, siempre bajo un velo del estilo para que el
/// texto se lea.
class _HomeHero extends StatelessWidget {
  const _HomeHero(this.now);
  final ParaAhora now;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final sf = context.surface;
    final tv = DeviceInfo.form == DeviceForm.tv;
    final player = context.read<PlayerController>();
    final seed = now.seed;
    void play() => player.playTrack(seed, from: now.title);
    final base = sf.cardColor;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SonoraTokens.s4,
        SonoraTokens.s2,
        SonoraTokens.s4,
        0,
      ),
      child: Pressable(
        shape: sf.shape(),
        child: SurfaceCard(
          autofocus: tv,
          onTap: play,
          onLongPress: () => showTrackActions(context, seed),
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth > 560;
              final art = wide ? 188.0 : (box.maxWidth * 0.36).clamp(96, 148);
              return Stack(
                children: [
                  Positioned.fill(child: AmbientCover(seed.thumb)),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          stops: const [0.35, 1],
                          colors: [
                            base.withValues(alpha: 0.93),
                            base.withValues(alpha: sf.light ? 0.7 : 0.45),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(SonoraTokens.s4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'PARA AHORA · ${now.label}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.textTheme.labelSmall?.copyWith(
                                  color: sf.accent,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 6),
                              FitTitle(
                                now.title,
                                style: wide
                                    ? t.textTheme.headlineMedium
                                    : t.textTheme.headlineSmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${now.subtitle} · empieza con «${seed.title}»',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: t.textTheme.bodySmall?.copyWith(
                                  color: Color.lerp(sf.muted, sf.text, 0.35),
                                  fontWeight: FontWeight.w400,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: SonoraTokens.s3),
                              PlayBadge(
                                tooltip: 'Reproducir ${now.title}',
                                onPressed: play,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: SonoraTokens.s4),
                        Artwork(seed, size: art.toDouble(), high: true),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// «Seguías en el celular»: retoma aquí lo que suena en otro equipo de la
/// casa con la misma persona (plan 2 · 01.22).
class _ContinueElsewhere extends StatelessWidget {
  const _ContinueElsewhere();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ConnectService>();
    final p = context.watch<PlayerController>();
    final me = context.read<Library>().current?.name ?? '';
    final now = DateTime.now();
    RemoteDevice? best;
    for (final d in c.devices.values) {
      final t = d.nowPlaying;
      final at = d.npAt;
      if (t == null || at == null) continue;
      if (now.difference(at) > const Duration(minutes: 2)) continue;
      if (t.id == p.current?.id) continue;
      if (d.npProfile.isNotEmpty && me.isNotEmpty && d.npProfile != me) {
        continue;
      }
      if (best == null || (d.npPlaying && !best.npPlaying)) best = d;
    }
    final d = best;
    if (d == null) return const SizedBox.shrink();
    final t = d.nowPlaying!;
    final pos = d.npPos + (d.npPlaying ? now.difference(d.npAt!).inSeconds : 0);
    final th = Theme.of(context);
    final icon = switch (d.form) {
      'tv' => Icons.tv,
      'desktop' => Icons.computer,
      'tablet' => Icons.tablet_android,
      _ => Icons.smartphone,
    };
    void go() => p.playList(
      [t],
      startAt: Duration(seconds: pos),
      from: 'otro equipo',
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SonoraTokens.s4,
        SonoraTokens.s2,
        SonoraTokens.s4,
        0,
      ),
      child: Pressable(
        child: SurfaceCard(
          onTap: go,
          child: Padding(
            padding: const EdgeInsets.all(SonoraTokens.s3),
            child: Row(
              children: [
                IconPlate(icon),
                const SizedBox(width: SonoraTokens.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        d.npPlaying
                            ? 'Sonando en ${d.name}'
                            : 'Seguías en ${d.name}',
                        style: th.textTheme.titleMedium,
                      ),
                      Text(
                        '${t.title} · ${t.artist} · ${fmtDuration(Duration(seconds: pos))}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: th.textTheme.bodySmall?.copyWith(
                          color: th.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(onPressed: go, child: const Text('Continuar aquí')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
