import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/device_form.dart';
import '../core/library.dart';
import '../core/player_controller.dart';
import 'widgets.dart';
import 'kit/breakpoints.dart';
import 'kit/undo.dart';
import 'kit/watch_player.dart';

/// Panel de cola siempre visible en pantallas anchas (plan 2 · 01.38).
/// Se puede ocultar; la elección se guarda por perfil.
class QueuePanel extends StatelessWidget {
  const QueuePanel({super.key});

  static const double width = 300;
  static final _changed = ValueNotifier<int>(0);

  /// En TV no: sumaría paradas al control remoto.
  static bool fits(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return DeviceInfo.form != DeviceForm.tv &&
        size.width >= Breakpoints.wideBar &&
        size.height >= 480;
  }

  static bool isOpen(Library lib) => lib.viewPref('queuePanel') != 'off';

  static void toggle(Library lib) {
    lib.setViewPref('queuePanel', isOpen(lib) ? 'off' : null);
    _changed.value++;
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final has = context.select<PlayerController, bool>(
      (p) => p.queue.isNotEmpty,
    );
    return ValueListenableBuilder(
      valueListenable: _changed,
      builder: (context, _, _) => !has || !fits(context) || !isOpen(lib)
          ? const SizedBox.shrink()
          : Container(
              width: width,
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: FocusTraversalGroup(
                  child: QueuePage(onClose: () => toggle(lib)),
                ),
              ),
            ),
    );
  }
}

class QueuePage extends StatelessWidget {
  const QueuePage({super.key, this.onClose});

  /// Como panel lateral: encabezado compacto con botón de cerrar.
  final VoidCallback? onClose;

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
    final p = watchPlayer(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: onClose == null
              ? const EdgeInsets.fromLTRB(20, 20, 12, 8)
              : const EdgeInsets.fromLTRB(16, 8, 4, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  onClose == null ? 'Cola de reproducción' : 'Cola',
                  style: onClose == null
                      ? Theme.of(context).textTheme.headlineSmall
                      : Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (onClose == null)
                FilterChip(
                  label: const Text('Radio automática'),
                  selected: p.autoRadio,
                  onSelected: (_) => p.toggleAutoRadio(),
                )
              else ...[
                IconButton(
                  tooltip: p.autoRadio
                      ? 'Apagar la radio automática'
                      : 'Encender la radio automática',
                  isSelected: p.autoRadio,
                  onPressed: p.toggleAutoRadio,
                  icon: const Icon(Icons.radio),
                ),
                IconButton(
                  tooltip: 'Ocultar la cola',
                  onPressed: onClose,
                  icon: const Icon(Icons.close),
                ),
              ],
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
