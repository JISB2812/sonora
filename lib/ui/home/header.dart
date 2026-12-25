part of '../home_page.dart';

// Cabecera del Inicio: chips, perfil, encuesta, primeros pasos, continuar y asistente.

class _ChipsHeader extends SliverPersistentHeaderDelegate {
  _ChipsHeader({required this.child, required this.color});
  final Widget child;
  final Color color;

  @override
  double get minExtent => 52;
  @override
  double get maxExtent => 52;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) =>
      // Solo se tapa el fondo cuando hay contenido pasando por debajo.
      Material(
        color: overlaps || shrink > 0 ? color : color.withValues(alpha: 0),
        shape: overlaps || shrink > 0
            ? Border(bottom: BorderSide(color: context.surface.hairline))
            : null,
        child: child,
      );

  @override
  bool shouldRebuild(_ChipsHeader old) =>
      old.child != child || old.color != color;
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton(this.profile);
  final Profile? profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final name = p?.name ?? '?';
    return Tooltip(
      message: 'Cambiar de perfil (mantené pulsado para ver todos)',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => _profileSheet(context),
        onLongPress: () => context.read<Library>().signOut(),
        child: ProfileAvatar(name: name, color: Color(p?.color ?? 0xFF888888)),
      ),
    );
  }
}

/// Cambio rápido de perfil sin pasar por la pantalla "¿Quién escucha?".
void _profileSheet(BuildContext context) {
  final lib = context.read<Library>();
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final p in lib.profiles)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: Color(p.color),
                child: Text(
                  p.name.isEmpty ? '?' : p.name.characters.first.toUpperCase(),
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              title: Text(p.name),
              trailing: p == lib.current
                  ? const Icon(Icons.check)
                  : (p.hasPin ? const Icon(Icons.lock, size: 18) : null),
              onTap: () async {
                Navigator.pop(ctx);
                if (p != lib.current && await unlockProfile(context, p)) {
                  lib.selectProfile(p);
                }
              },
            ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.manage_accounts),
            title: const Text('Administrar perfiles'),
            onTap: () {
              Navigator.pop(ctx);
              lib.signOut();
            },
          ),
        ],
      ),
    ),
  );
}

/// Encuesta de 1 toque tras 7 días de uso (se guarda solo en el equipo).
class _Survey extends StatelessWidget {
  const _Survey();

  @override
  Widget build(BuildContext context) {
    final s = context.read<Settings>();
    const faces = ['😞', '😐', '🙂', '😍'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  '¿Qué tal te va con Sonora?',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              for (final (i, f) in faces.indexed)
                IconButton(
                  tooltip: const ['Mal', 'Regular', 'Bien', 'Me encanta'][i],
                  onPressed: () {
                    s.answerSurvey(i);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('¡Gracias! Lo tendremos en cuenta.'),
                      ),
                    );
                  },
                  icon: Text(f, style: const TextStyle(fontSize: 22)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bienvenida para perfiles nuevos, sin historial ni géneros.
class _FirstSteps extends StatelessWidget {
  const _FirstSteps();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.waving_hand, color: scheme.primary, size: 32),
              const SizedBox(height: 8),
              Text(
                'Armemos tu Inicio',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'Elegí tus géneros o reproducí algo: esta pantalla se '
                'llena sola con lo que te gusta.',
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    autofocus: true,
                    onPressed: () => showHomeCustomizer(context),
                    icon: const Icon(Icons.library_add_check),
                    label: const Text('Elegir géneros'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => shellTab.value = 1,
                    icon: const Icon(Icons.search),
                    label: const Text('Buscar música'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjeta grande para retomar lo último que sonó.
class _ContinueCard extends StatelessWidget {
  const _ContinueCard(this.track);
  final Track track;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final player = watchPlayer(context);
    final isCurrent = player.current == track;
    final text = Theme.of(context).textTheme;
    final playing = isCurrent && player.playing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Pressable(
        shape: context.surface.shape(),
        child: SurfaceCard(
          // La que suena: abre el reproductor (con el control remoto es
          // el camino más corto); la pausa queda en el botón de la derecha.
          onTap: () => isCurrent
              ? openNowPlaying(context, cover: 'home-continue-${track.id}')
              : player.playTrack(track),
          onLongPress: () => showTrackActions(context, track),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Hero(
                tag: 'home-continue-${track.id}',
                child: Artwork(track, size: 72),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isCurrent ? 'SONANDO AHORA' : 'SEGUIR ESCUCHANDO',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelSmall?.copyWith(
                        color: scheme.primary,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium,
                    ),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Radio de esta canción',
                onPressed: () async {
                  final rel = await context
                      .read<MusicSource>()
                      .relatedCached(track)
                      .catchError((_) => <Track>[]);
                  await player.playList([
                    track,
                    ...rel.where((t) => t != track),
                  ]);
                },
                icon: const Icon(Icons.radio),
              ),
              const SizedBox(width: 4),
              PlayBadge(
                tonal: true,
                playing: playing,
                tooltip: playing ? 'Pausar' : 'Reproducir',
                onPressed: () =>
                    isCurrent ? player.togglePlay() : player.playTrack(track),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AiBanner extends StatelessWidget {
  const _AiBanner();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Pressable(
        shape: context.surface.shape(),
        child: SurfaceCard(
          color: context.surface.tonal,
          onTap: () => openAssistant(context),
          padding: const EdgeInsets.all(SonoraTokens.s4),
          child: Row(
            children: [
              const IconPlate(Icons.auto_awesome),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pedile a la IA', style: t.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      'Decime qué querés escuchar y armo la lista',
                      style: t.textTheme.bodyMedium?.copyWith(
                        color: Color.lerp(
                          context.surface.muted,
                          context.surface.text,
                          0.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cabecera de sección del sistema de diseño (kit).
typedef _SectionTitle = SectionHeader;
