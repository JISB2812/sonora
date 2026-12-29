import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/connect_service.dart';
import '../core/library.dart';
import '../core/sync_service.dart';
import 'pair_code_dialog.dart';
import 'profiles_page.dart' show askName;

String _ago(int ms) {
  if (ms == 0) return 'todavía no';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inMinutes < 1) return 'recién';
  if (d.inHours < 1) return 'hace ${d.inMinutes} min';
  if (d.inDays < 1) return 'hace ${d.inHours} h';
  return 'hace ${d.inDays} días';
}

/// Vincula con [d] y avisa el resultado.
Future<void> pairWith(BuildContext context, RemoteDevice d) async {
  final msg = ScaffoldMessenger.of(context);
  final sync = context.read<SyncService>();
  final lib = context.read<Library>();
  // El historial se comparte por persona: hace falta un nombre propio
  // (si tu perfil se llama "Yo", tu mamá y tú quedarían juntos).
  final me = lib.current;
  if (me != null && Library.genericName(me.name)) {
    final n = await askName(context, '¿Cómo te llamas?', '');
    if (n == null || n.trim().isEmpty || Library.genericName(n)) return;
    lib.renameProfile(me, n);
  }
  if (!context.mounted) return;
  try {
    if (!await enterCode(context, d)) return;
  } catch (e) {
    msg.showSnackBar(SnackBar(content: Text('No se pudo vincular: $e')));
    return;
  }
  msg.showSnackBar(
    SnackBar(
      content: Text('Aceptá "Vincular" en ${d.name}…'),
      duration: const Duration(seconds: 30),
    ),
  );
  try {
    await sync.pair(d);
    msg
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Vinculado con ${d.name}. ${sync.status ?? ''}'),
        ),
      );
  } catch (e) {
    msg
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('No se pudo vincular: $e')));
  }
}

/// Ajustes › Sincronizar equipos.
class SyncSection extends StatelessWidget {
  const SyncSection({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncService>();
    final c = context.watch<ConnectService>();
    final scheme = Theme.of(context).colorScheme;
    final others = [
      for (final d in c.visibleDevices)
        if (!sync.peers.containsKey(d.id)) d,
    ];
    final online = {for (final d in sync.online) d.id};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(
            'Vinculá tu celular, tablet, TV y PC para tener en todos el '
            'mismo historial, favoritos, listas, artistas que seguís y '
            'podcasts. Sin cuentas y gratis: se vinculan con un '
            'toque y se ponen al día solos cada vez que están en la misma '
            'Wi-Fi con Sonora abierta.\n\n'
            'Cada persona tiene su perfil con su nombre: el tuyo es el mismo '
            'en todos tus equipos. Si tu mamá pone música en la TV desde su '
            'celular, la TV cambia sola a su perfil y tu historial no se toca.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
        if (sync.peers.isNotEmpty) ...[
          const _H('Equipos vinculados'),
          for (final p in sync.peers.values)
            ListTile(
              leading: Icon(
                online.contains(p.id) ? Icons.sync : Icons.sync_disabled,
                color: online.contains(p.id) ? scheme.primary : null,
              ),
              title: Text(p.name),
              subtitle: Text(
                '${online.contains(p.id) ? 'En tu Wi-Fi' : 'No está en tu Wi-Fi ahora'}'
                ' · última vez ${_ago(p.last)}'
                '${sync.outbox.has('sync', p.id) ? '. Tiene cambios por recibir: le llegan solos cuando aparezca' : ''}',
              ),
              trailing: IconButton(
                tooltip: 'Desvincular',
                icon: const Icon(Icons.link_off),
                onPressed: () => sync.unpair(p.id),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.sync),
            title: const Text('Sincronizar ahora'),
            subtitle: Text(
              sync.status ?? 'Se hace solo; esto es por si tenés apuro',
            ),
            enabled: sync.online.isNotEmpty,
            onTap: sync.syncAll,
          ),
        ],
        const _H('Vincular un equipo'),
        if (others.isEmpty)
          const ListTile(
            leading: Icon(Icons.wifi_find),
            title: Text('Buscando equipos…'),
            subtitle: Text(
              'Abrí Sonora en el otro equipo (TV, tablet, PC) conectado a la '
              'misma Wi-Fi. Aparecerá aquí.',
            ),
          ),
        for (final d in others)
          ListTile(
            leading: const Icon(Icons.add_link),
            title: Text(d.name),
            subtitle: const Text(
              'Tocá para vincular; aceptá en el otro equipo',
            ),
            onTap: () => pairWith(context, d),
          ),
      ],
    );
  }
}

class _H extends StatelessWidget {
  const _H(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(
      text,
      style: TextStyle(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
