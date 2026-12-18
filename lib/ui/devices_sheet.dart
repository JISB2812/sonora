import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/connect_service.dart';
import '../core/library.dart';
import '../core/updater.dart' show kBuild;
import '../core/platform.dart';
import '../core/player_controller.dart';
import '../core/sync_service.dart';
import 'sync_section.dart';

Future<void> showDevicesSheet(BuildContext context) => showModalBottomSheet(
  context: context,
  showDragHandle: true,
  builder: (_) => const _DevicesSheet(),
);

class DevicesButton extends StatelessWidget {
  const DevicesButton({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerController>();
    return IconButton(
      tooltip: p.isRemote ? 'Reproduciendo en ${p.remoteName}' : 'Dispositivos',
      onPressed: () => showDevicesSheet(context),
      icon: Icon(
        p.isRemote ? Icons.cast_connected : Icons.cast,
        color: p.isRemote ? Theme.of(context).colorScheme.primary : null,
      ),
    );
  }
}

class _DevicesSheet extends StatelessWidget {
  const _DevicesSheet();

  IconData _icon(String kind) => switch (kind) {
    'windows' => Icons.computer,
    'android' => Icons.devices_other,
    _ => Icons.speaker,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ConnectService>();
    final p = context.watch<PlayerController>();
    final sync = context.watch<SyncService>();
    final lib = context.read<Library>();
    final accent = Theme.of(context).colorScheme.primary;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Conectar a un dispositivo',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
            ListTile(
              autofocus: true,
              leading: Icon(
                isWindows ? Icons.computer : Icons.smartphone,
                color: p.isRemote ? null : accent,
              ),
              title: Text('Este dispositivo (${c.deviceName})'),
              subtitle: Text(
                p.isRemote
                    ? 'Toca para traer la música aquí'
                    : 'Reproduciendo aquí',
              ),
              selected: !p.isRemote,
              onTap: () {
                if (p.isRemote) c.disconnect();
                Navigator.pop(context);
              },
            ),
            for (final d in c.visibleDevices)
              ListTile(
                leading: Icon(
                  _icon(d.kind),
                  color: p.remoteName == d.name ? accent : null,
                ),
                title: Text(d.name),
                subtitle: Text(
                  p.remoteName == d.name
                      ? 'Conectado'
                      : c.connectingTo == d.id
                      ? 'Acepta el permiso en ${d.name}…'
                      : d.build == 0
                      ? 'Versión vieja de Sonora: actualízala en ese equipo'
                      : d.build < kBuild
                      ? 'Tiene una versión anterior (build ${d.build})'
                      : sync.peers.containsKey(d.id)
                      ? 'Vinculado · mismo historial'
                      : 'Toca para poner música allí',
                ),
                selected: p.remoteName == d.name,
                trailing: c.connectingTo == d.id
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : d.build > 0 && d.build < kBuild
                    ? IconButton(
                        tooltip: 'Actualizar Sonora en ${d.name}',
                        icon: const Icon(Icons.system_update),
                        onPressed: () async {
                          final msg = ScaffoldMessenger.of(context);
                          try {
                            await c.askUpdate(d);
                            msg.showSnackBar(
                              SnackBar(
                                content: Text(
                                  '${d.name} está bajando la versión nueva. '
                                  'Acepta la instalación allí.',
                                ),
                              ),
                            );
                          } catch (e) {
                            msg.showSnackBar(
                              SnackBar(content: Text('No se pudo: $e')),
                            );
                          }
                        },
                      )
                    : sync.peers.containsKey(d.id)
                    ? Tooltip(
                        message: 'Vinculado: comparten historial y biblioteca',
                        child: Icon(Icons.sync, color: accent),
                      )
                    : IconButton(
                        tooltip: 'Vincular (mismo historial y biblioteca)',
                        icon: const Icon(Icons.add_link),
                        onPressed: () => pairWith(context, d),
                      ),
                onTap: () async {
                  final nav = Navigator.of(context);
                  final msg = ScaffoldMessenger.of(context);
                  try {
                    await c.connectTo(d);
                    nav.pop();
                    // Un solo paso: al conectar también quedan vinculados
                    // (mismo historial), sin preguntar de nuevo allí.
                    final me = lib.current;
                    if (d.build > 0 &&
                        !sync.peers.containsKey(d.id) &&
                        me != null &&
                        !Library.genericName(me.name)) {
                      sync.pair(d).catchError((_) {});
                    }
                  } catch (e) {
                    msg.showSnackBar(
                      SnackBar(content: Text('No se pudo conectar: $e')),
                    );
                  }
                },
              ),
            if (c.visibleDevices.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Buscando otros equipos con Sonora abierta en la misma red Wi-Fi…',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
