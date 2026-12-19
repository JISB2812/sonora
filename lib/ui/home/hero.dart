part of '../home_page.dart';

// Recomendación principal del Inicio a ancho completo (plan 2 · 01.21, 02.24).

class _HomeHero extends StatelessWidget {
  const _HomeHero(this.now);
  final ParaAhora now;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final tk = context.tokens;
    final tv = DeviceInfo.form == DeviceForm.tv;
    final player = context.read<PlayerController>();
    final seed = now.seed;
    final height = tv ? 230.0 : 210.0;
    void play() => player.playTrack(seed, from: now.title);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SonoraTokens.s4,
        SonoraTokens.s2,
        SonoraTokens.s4,
        SonoraTokens.s1,
      ),
      child: Pressable(
        child: Material(
          color: t.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(tk.radiusSheet),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            autofocus: tv,
            onTap: play,
            onLongPress: () => showTrackActions(context, seed),
            child: SizedBox(
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Portada grande, recortada al ancho de la tarjeta.
                  Image(
                    image: CachedNetImage.of(seed.thumbHigh),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => ColoredBox(
                      color: placeholderColor(seed.artist, t.brightness),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.15, 1],
                        colors: [Color(0x00000000), Color(0xDD05080F)],
                      ),
                    ),
                  ),
                  Positioned(
                    left: SonoraTokens.s4 + 2,
                    right: 88,
                    bottom: SonoraTokens.s4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PARA AHORA · ${now.label}',
                          style: t.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFFFFD6F0),
                          ),
                        ),
                        const SizedBox(height: SonoraTokens.s1),
                        Text(
                          now.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.headlineSmall?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          '${now.subtitle} · empieza con «${seed.title}»',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.bodyMedium?.copyWith(
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: SonoraTokens.s4,
                    bottom: SonoraTokens.s4 + 2,
                    child: Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      elevation: SonoraTokens.elev2,
                      child: IconButton(
                        tooltip: 'Reproducir ${now.title}',
                        iconSize: 30,
                        color: const Color(0xFF0B1020),
                        onPressed: play,
                        icon: const Icon(Icons.play_arrow_rounded),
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
        child: Material(
          color: th.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(context.tokens.radiusCard),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: go,
            child: Padding(
              padding: const EdgeInsets.all(SonoraTokens.s3),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: th.colorScheme.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(SonoraTokens.s3),
                    ),
                    child: Icon(icon, color: th.colorScheme.primary),
                  ),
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
                  TextButton(
                    onPressed: go,
                    child: const Text('Continuar aquí'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
