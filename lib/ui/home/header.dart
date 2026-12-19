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
      Material(color: color, elevation: overlaps ? 2 : 0, child: child);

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
        child: CircleAvatar(
          radius: 22,
          backgroundColor: Color(p?.color ?? 0xFF888888),
          child: Text(
            name.isEmpty ? '?' : name.characters.first.toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ),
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
        color: scheme.surfaceContainerHigh,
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
    final player = context.watch<PlayerController>();
    final isCurrent = player.current == track;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // La que suena: abre el reproductor (con el control remoto es
          // el camino más corto); la pausa queda en el botón de la derecha.
          onTap: () =>
              isCurrent ? openNowPlaying(context) : player.playTrack(track),
          onLongPress: () => showTrackActions(context, track),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Hero(
                  tag: 'home-continue-${track.id}',
                  child: Artwork(track, size: 84),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isCurrent ? 'SONANDO AHORA' : 'SEGUIR ESCUCHANDO',
                        style: TextStyle(
                          color: scheme.primary,
                          fontSize: 11,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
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
                            icon: const Icon(Icons.radio, size: 18),
                            label: const Text('Radio'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton.filled(
                  iconSize: 30,
                  tooltip: isCurrent && player.playing
                      ? 'Pausar'
                      : 'Reproducir',
                  onPressed: () =>
                      isCurrent ? player.togglePlay() : player.playTrack(track),
                  icon: Icon(
                    isCurrent && player.playing
                        ? Icons.pause
                        : Icons.play_arrow,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AiBanner extends StatelessWidget {
  const _AiBanner();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
    child: Material(
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF7B2FF7), Color(0xFFF107A3)],
          ),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 6,
          ),
          leading: const Icon(Icons.auto_awesome, color: Colors.white),
          title: const Text(
            'Pedile a la IA',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          subtitle: const Text(
            'Decime qué querés escuchar y armo la lista',
            style: TextStyle(color: Colors.white70),
          ),
          trailing: const Icon(Icons.chevron_right, color: Colors.white),
          onTap: () => openAssistant(context),
        ),
      ),
    ),
  );
}

/// Cabecera de sección del sistema de diseño (kit).
typedef _SectionTitle = SectionHeader;
