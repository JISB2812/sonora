import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/player_controller.dart';
import 'widgets.dart';

class QueuePage extends StatelessWidget {
  const QueuePage({super.key});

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
              ? const EmptyState(Icons.queue_music, 'La cola está vacía')
              : ReorderableListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  itemCount: p.queue.length,
                  onReorderItem: p.reorder,
                  itemBuilder: (_, i) {
                    final t = p.queue[i];
                    return ListTile(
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
                          ? const Icon(Icons.graphic_eq)
                          : IconButton(
                              tooltip: 'Quitar',
                              icon: const Icon(Icons.close),
                              onPressed: () => p.removeFromQueue(i),
                            ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
