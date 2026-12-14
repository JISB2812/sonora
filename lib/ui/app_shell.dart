import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/player_controller.dart';
import 'downloads_page.dart';
import 'library_pages.dart';
import 'player_bar.dart';
import 'queue_page.dart';
import 'search_page.dart';
import 'settings_page.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;

  static const _dests = [
    (Icons.search, 'Buscar'),
    (Icons.favorite_outline, 'Favoritos'),
    (Icons.history, 'Historial'),
    (Icons.download_for_offline_outlined, 'Descargas'),
    (Icons.queue_music, 'Cola'),
    (Icons.settings_outlined, 'Ajustes'),
  ];

  Widget _page() => switch (_tab) {
    0 => const SearchPage(),
    1 => const FavoritesPage(),
    2 => const HistoryPage(),
    3 => const DownloadsPage(),
    4 => const QueuePage(),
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
    };

    final body = Column(
      children: [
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
                        onDestinationSelected: (i) => setState(() => _tab = i),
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
                onDestinationSelected: (i) => setState(() => _tab = i),
                destinations: [
                  for (final d in _dests)
                    NavigationDestination(icon: Icon(d.$1), label: d.$2),
                ],
              ),
      ),
    );
  }
}
