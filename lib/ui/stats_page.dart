import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/library.dart';
import 'home_page.dart' show openSearch;

class StatsPage extends StatelessWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final top = lib.topArtists.take(10).toList();
    final max = top.isEmpty ? 1 : lib.artistPlays[top.first]!;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            _Stat('Reproducciones', '${lib.totalPlays}'),
            const SizedBox(width: 12),
            _Stat('Artistas', '${lib.artistPlays.length}'),
            const SizedBox(width: 12),
            _Stat('Favoritas', '${lib.favorites.length}'),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          'Tus artistas más escuchados',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        if (top.isEmpty)
          const Text('Aún no hay datos: escucha algo de música.'),
        for (final (i, a) in top.indexed)
          InkWell(
            onTap: () => openSearch(context, a, title: a),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: lib.artistPlays[a]! / max,
                            minHeight: 6,
                            color: scheme.primary,
                            backgroundColor: scheme.surfaceContainerHighest,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('${lib.artistPlays[a]}'),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            Text(label),
          ],
        ),
      ),
    ),
  );
}
