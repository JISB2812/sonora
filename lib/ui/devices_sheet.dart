import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/cast/cast_service.dart';
import '../core/connect_service.dart';
import '../core/library.dart';
import '../core/updater.dart' show kBuild;
import '../core/platform.dart';
import '../core/player_controller.dart';
import '../core/sync_service.dart';
import 'pair_code_dialog.dart';
import 'sync_section.dart';

Future<void> showDevicesSheet(BuildContext context) => showModalBottomSheet(
  context: context,
  showDragHandle: true,
  // Con varios equipos la lista no entra en media pantalla.
  isScrollControlled: true,
  useSafeArea: true,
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

class _DevicesSheet extends StatefulWidget {
  const _DevicesSheet();

  @override
  State<_DevicesSheet> createState() => _DevicesSheetState();
}

class _DevicesSheetState extends State<_DevicesSheet> {
  @override
  void initState() {
    super.initState();
    final c = context.read<ConnectService>();
    c.announceNow();
    // (Avisa a la lista, que en este momento todavía se está armando.)
    final cast = context.read<CastService>();
    scheduleMicrotask(cast.search);
    // Si en 2 s no apareció nadie por aviso, se recorre la red.
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && c.visibleDevices.isEmpty) c.scan();
    });
  }

  Future<void> _byIp(ConnectService c, CastService cast) async {
    final ctl = TextEditingController();
    final msg = ScaffoldMessenger.of(context);
    final ip = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Conectar por IP'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            hintText: '192.168.1.50',
            helperText:
                'La TV la muestra en Ajustes › Dispositivo y conexión. '
                'También sirve la de un Chromecast',
            helperMaxLines: 3,
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctl.text),
            child: const Text('Conectar'),
          ),
        ],
      ),
    );
    if (ip == null || ip.trim().isEmpty) return;
    final found = await Future.wait([c.addByIp(ip), cast.addByIp(ip)]);
    final ok = found.contains(true);
    msg.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Equipo encontrado: tocalo en la lista'
              : 'No hay Sonora ni Chromecast en $ip '
                    '(¿misma Wi-Fi y app abierta?)',
        ),
      ),
    );
  }

  IconData _icon(String kind) => switch (kind) {
    'windows' => Icons.computer,
    'android' => Icons.devices_other,
    _ => Icons.speaker,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ConnectService>();
    final cast = context.watch<CastService>();
    final here = cast.connected;
    final busy = c.scanning || cast.searching;
    final p = context.watch<PlayerController>();
    final sync = context.watch<SyncService>();
    final lib = context.read<Library>();
    final accent = Theme.of(context).colorScheme.primary;
    return SafeArea(
      child: SingleChildScrollView(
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
                    ? 'Tocá para traer la música aquí'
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
                  color: here == null && p.remoteName == d.name ? accent : null,
                ),
                title: Text(d.name),
                subtitle: Text(
                  here == null && p.remoteName == d.name
                      ? 'Conectado'
                      : c.connectingTo == d.id
                      ? 'Aceptá el permiso en ${d.name}…'
                      : d.build == 0
                      ? 'Versión vieja de Sonora: actualízala en ese equipo'
                      : d.build < kBuild
                      ? 'Tiene una versión anterior (build ${d.build})'
                      : sync.peers.containsKey(d.id)
                      ? 'Vinculado · mismo historial'
                      : 'Tocá para poner música allí',
                ),
                selected: here == null && p.remoteName == d.name,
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
                                  'Aceptá la instalación allí.',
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
                    if (!await enterCode(context, d)) return;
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
            for (final d in cast.devices)
              ListTile(
                leading: Icon(
                  d.hasScreen ? Icons.cast : Icons.speaker,
                  color: here?.id == d.id ? accent : null,
                ),
                title: Text(d.name),
                subtitle: Text(
                  here?.id == d.id
                      ? 'Conectado · Google Cast'
                      : cast.connectingTo == d.id
                      ? 'Conectando…'
                      : 'Google Cast · no hace falta instalar Sonora',
                ),
                selected: here?.id == d.id,
                trailing: cast.connectingTo == d.id
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                onTap: here?.id == d.id
                    ? null
                    : () async {
                        final nav = Navigator.of(context);
                        final msg = ScaffoldMessenger.of(context);
                        try {
                          await cast.connectTo(d);
                          if (mounted) nav.pop();
                        } catch (e) {
                          msg.showSnackBar(
                            SnackBar(content: Text('No se pudo conectar: $e')),
                          );
                        }
                      },
              ),
            if (c.visibleDevices.isEmpty && cast.devices.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  busy
                      ? 'Buscando en toda la red Wi-Fi…'
                      : 'No aparece ningún equipo. Prendé el Chromecast o abrí '
                            'Sonora en la TV (misma Wi-Fi) y tocá «Buscar de '
                            'nuevo».',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: busy
                        ? null
                        : () {
                            c.announceNow();
                            c.scan();
                            cast.search(deep: true);
                          },
                    icon: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh),
                    label: const Text('Buscar de nuevo'),
                  ),
                  TextButton.icon(
                    onPressed: () => _byIp(c, cast),
                    icon: const Icon(Icons.lan_outlined),
                    label: const Text('Conectar por IP'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
