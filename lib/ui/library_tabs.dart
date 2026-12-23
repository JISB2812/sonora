import 'package:flutter/material.dart';

import 'downloads_page.dart';
import 'library_pages.dart';
import 'player_skins.dart';
import 'playlists_page.dart';
import 'stats_page.dart';

/// Biblioteca: favoritos, historial, descargas y estadísticas.
class LibraryTabs extends StatefulWidget {
  const LibraryTabs({super.key});

  /// Pide abrir una pestaña (3 = Descargas), esté o no visible la Biblioteca.
  static final ValueNotifier<int> jump = ValueNotifier(0);

  @override
  State<LibraryTabs> createState() => _LibraryTabsState();
}

class _LibraryTabsState extends State<LibraryTabs>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(
    length: 5,
    vsync: this,
    initialIndex: LibraryTabs.jump.value,
  );

  void _onJump() {
    final v = LibraryTabs.jump.value;
    if (v <= 0) return;
    _tabs.animateTo(v);
    Future.microtask(() => LibraryTabs.jump.value = 0);
  }

  @override
  void initState() {
    super.initState();
    _tabs.index; // crea el controlador con la pestaña pedida
    LibraryTabs.jump.value = 0;
    LibraryTabs.jump.addListener(_onJump);
  }

  @override
  void dispose() {
    LibraryTabs.jump.removeListener(_onJump);
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            const Tab(icon: Icon(Icons.queue_music), text: 'Listas'),
            Tab(
              icon: switch (SkinLook.of(context)) {
                null => const Icon(Icons.favorite_outline),
                // Builder: toma el color de la pestaña, activa o no.
                final look => Builder(
                  builder: (context) => SkinHeart(
                    look: look,
                    filled: true,
                    color: IconTheme.of(context).color,
                  ),
                ),
              },
              text: 'Favoritos',
            ),
            const Tab(icon: Icon(Icons.history), text: 'Historial'),
            const Tab(
              icon: Icon(Icons.download_for_offline_outlined),
              text: 'Descargas',
            ),
            const Tab(icon: Icon(Icons.insights), text: 'Estadísticas'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: const [
              PlaylistsPage(),
              FavoritesPage(),
              HistoryPage(),
              DownloadsPage(),
              StatsPage(),
            ],
          ),
        ),
      ],
    );
  }
}
