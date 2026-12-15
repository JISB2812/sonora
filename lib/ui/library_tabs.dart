import 'package:flutter/material.dart';

import 'downloads_page.dart';
import 'library_pages.dart';
import 'playlists_page.dart';
import 'stats_page.dart';

/// Biblioteca: favoritos, historial, descargas y estadísticas.
class LibraryTabs extends StatelessWidget {
  const LibraryTabs({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Column(
        children: [
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(icon: Icon(Icons.queue_music), text: 'Listas'),
              Tab(icon: Icon(Icons.favorite_outline), text: 'Favoritos'),
              Tab(icon: Icon(Icons.history), text: 'Historial'),
              Tab(
                icon: Icon(Icons.download_for_offline_outlined),
                text: 'Descargas',
              ),
              Tab(icon: Icon(Icons.insights), text: 'Estadísticas'),
            ],
          ),
          const Expanded(
            child: TabBarView(
              children: [
                PlaylistsPage(),
                FavoritesPage(),
                HistoryPage(),
                DownloadsPage(),
                StatsPage(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
