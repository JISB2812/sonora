import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/connect_service.dart';
import '../core/net_status.dart';
import '../core/settings.dart';
import '../core/updater.dart';
import '../core/player_controller.dart';
import 'home_page.dart';
import 'library_tabs.dart';
import 'player_bar.dart';
import 'radio_podcasts_page.dart';
import 'search_page.dart';
import 'settings_page.dart';

/// Pestaña activa; otras pantallas (como Inicio) pueden cambiarla.
final shellTab = ValueNotifier<int>(0);

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int get _tab => shellTab.value;

  void _onTab() => setState(() {});

  @override
  void initState() {
    super.initState();
    shellTab.addListener(_onTab);
    _connect = context.read<ConnectService>()
      ..pending.addListener(_onConnectRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) => _whatsNew());
  }

  /// "Novedades": una vez por versión nueva, con las notas de la Release.
  Future<void> _whatsNew() async {
    final s = context.read<Settings>();
    if (kBuild <= 0 || s.lastSeenBuild >= kBuild) return;
    // Instalación nueva (primer uso hace menos de 1 h): nada que contar.
    final fresh =
        DateTime.now().millisecondsSinceEpoch - s.firstRun <
        const Duration(hours: 1).inMilliseconds;
    s.markBuildSeen(kBuild);
    if (fresh) return;
    final notes = await Updater.notesFor(kBuild);
    if (notes == null || !mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.celebration_outlined),
        title: const Text('Novedades de esta versión'),
        content: SingleChildScrollView(
          child: Text(notes.replaceAll(RegExp(r'^#+\s*', multiLine: true), '')),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('¡Genial!'),
          ),
        ],
      ),
    );
  }

  late final ConnectService _connect;

  /// Otro equipo pide controlar este: preguntar (se niega solo a los 30 s).
  bool _askOpen = false;

  void _onConnectRequest() {
    final r = _connect.pending.value;
    if (!mounted) return;
    if (r == null) {
      // Venció el plazo con el diálogo abierto: cerrarlo.
      if (_askOpen) Navigator.of(context).pop();
      return;
    }
    _askOpen = true;
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.cast_connected),
        title: Text('¿Permitir que ${r.name} controle este equipo?'),
        content: const Text(
          'Podrá elegir qué suena aquí. Solo se pregunta la primera vez.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No permitir'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Permitir'),
          ),
        ],
      ),
    ).then((ok) {
      _askOpen = false;
      r.reply(ok ?? false);
    });
  }

  @override
  void dispose() {
    _connect.pending.removeListener(_onConnectRequest);
    shellTab.removeListener(_onTab);
    super.dispose();
  }

  static const _dests = [
    (Icons.home_outlined, 'Inicio'),
    (Icons.search, 'Buscar'),
    (Icons.library_music_outlined, 'Biblioteca'),
    (Icons.radio, 'Radio'),
    (Icons.settings_outlined, 'Ajustes'),
  ];

  Widget _page() => switch (_tab) {
    0 => const HomePage(),
    1 => const SearchPage(),
    2 => const LibraryTabs(),
    3 => const RadioPodcastsPage(),
    _ => const SettingsPage(),
  };

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final wide = MediaQuery.sizeOf(context).width >= 760;

    // Teclas multimedia (teclado de PC y control remoto de TV).
    final shortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.mediaPlayPause):
          player.togglePlay,
      const SingleActivator(LogicalKeyboardKey.mediaPlay): player.play,
      const SingleActivator(LogicalKeyboardKey.mediaPause): player.pause,
      const SingleActivator(LogicalKeyboardKey.mediaTrackNext): player.next,
      const SingleActivator(LogicalKeyboardKey.mediaTrackPrevious):
          player.previous,
      const SingleActivator(LogicalKeyboardKey.mediaFastForward): () =>
          player.seekRelative(10),
      const SingleActivator(LogicalKeyboardKey.mediaRewind): () =>
          player.seekRelative(-10),
      // Teclado de PC.
      const SingleActivator(LogicalKeyboardKey.space): player.togglePlay,
      const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
          player.next,
      const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
          player.previous,
      const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true): () =>
          player.seekRelative(10),
      const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true): () =>
          player.seekRelative(-10),
      const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
          shellTab.value = 1,
      const SingleActivator(LogicalKeyboardKey.keyL, control: true): () =>
          shellTab.value = 2,
      const SingleActivator(LogicalKeyboardKey.f1): () =>
          _shortcutsHelp(context),
      const CharacterActivator('?'): () => _shortcutsHelp(context),
      for (final (i, k) in const [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit5,
      ].indexed)
        SingleActivator(k, alt: true): () => shellTab.value = i,
    };

    final body = Column(
      children: [
        const OfflineBanner(),
        Expanded(child: FocusTraversalGroup(child: _page())),
        const PlayerBar(),
      ],
    );

    return CallbackShortcuts(
      bindings: shortcuts,
      child: Scaffold(
        body: SafeArea(
          child: wide
              ? Row(
                  children: [
                    FocusTraversalGroup(
                      child: NavigationRail(
                        selectedIndex: _tab,
                        onDestinationSelected: (i) => shellTab.value = i,
                        labelType: NavigationRailLabelType.all,
                        leading: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Icon(Icons.graphic_eq, size: 32),
                        ),
                        destinations: [
                          for (final d in _dests)
                            NavigationRailDestination(
                              icon: Icon(d.$1),
                              label: Text(d.$2),
                            ),
                        ],
                      ),
                    ),
                    Expanded(child: body),
                  ],
                )
              : body,
        ),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: (i) => shellTab.value = i,
                destinations: [
                  for (final d in _dests)
                    NavigationDestination(icon: Icon(d.$1), label: d.$2),
                ],
              ),
      ),
    );
  }
}

/// Aviso fijo cuando no hay internet, con acceso a las descargas.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final net = context.watch<NetStatus>();
    final cs = Theme.of(context).colorScheme;
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      child: net.online
          ? const SizedBox(width: double.infinity)
          : Material(
              color: cs.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                child: Row(
                  children: [
                    Icon(Icons.cloud_off, color: cs.onTertiaryContainer),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Sin conexión. Puedes escuchar tus descargas.',
                        style: TextStyle(color: cs.onTertiaryContainer),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        LibraryTabs.jump.value = 3;
                        shellTab.value = 2;
                      },
                      child: const Text('Descargas'),
                    ),
                    TextButton(
                      onPressed: net.checking ? null : net.check,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

void _shortcutsHelp(BuildContext context) {
  const keys = [
    ('Espacio', 'Reproducir / pausar'),
    ('Ctrl + → / ←', 'Siguiente / anterior'),
    ('Shift + → / ←', 'Adelantar / retroceder 10 s'),
    ('Ctrl + F', 'Buscar'),
    ('Ctrl + L', 'Biblioteca'),
    ('Alt + 1…5', 'Ir a cada pestaña'),
    ('F1 o ?', 'Ver esta ayuda'),
  ];
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Atajos de teclado'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (k, v) in keys)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: SizedBox(
                width: 110,
                child: Text(
                  k,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              title: Text(v),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Listo'),
        ),
      ],
    ),
  );
}
