import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/player_controller.dart';
import 'widgets.dart';
import 'kit/undo.dart';

class QueuePage extends StatelessWidget {
  const QueuePage({super.key});

  void _remove(BuildContext context, PlayerController p, int i) {
    final t = p.queue[i];
    p.removeFromQueue(i);
    Undo.push(
      'Quitaste «${t.title}»',
      () => p.insertAt(i, t),
      messenger: ScaffoldMessenger.of(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Cola de reproducción',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              FilterChip(
                label: const Text('Radio automática'),
                selected: p.autoRadio,
                onSelected: (_) => p.toggleAutoRadio(),
              ),
            ],
          ),
        ),
        Expanded(
          child: p.queue.isEmpty
              ? EmptyState(
                  Icons.queue_music,
                  'La cola está vacía',
                  actionLabel: 'Buscar algo para escuchar',
                  onAction: () => EmptyState.goSearch(context),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  itemCount: p.queue.length,
                  onReorderItem: p.reorder,
                  itemBuilder: (_, i) {
                    final t = p.queue[i];
                    final tile = ListTile(
                      key: ValueKey('${t.id}-$i'),
                      selected: i == p.index,
                      leading: Artwork(t),
                      title: Text(
                        t.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(t.artist, maxLines: 1),
                      onTap: () => p.jumpTo(i),
                      trailing: i == p.index
                          ? const PlayingBars()
                          : IconButton(
                              tooltip: 'Quitar',
                              icon: const Icon(Icons.close),
                              onPressed: () => _remove(context, p, i),
                            ),
                    );
                    if (i == p.index) return tile;
                    // Deslizar para quitar, con "Deshacer".
                    return Dismissible(
                      key: ValueKey('d-${t.id}-$i'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 24),
                        color: Theme.of(context).colorScheme.errorContainer,
                        child: const Icon(Icons.delete_outline),
                      ),
                      onDismissed: (_) => _remove(context, p, i),
                      child: tile,
                    );
                  },
                ),
        ),
      ],
    );
  }
}
