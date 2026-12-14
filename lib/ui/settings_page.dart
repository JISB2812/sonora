import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/connect_service.dart';
import '../core/library.dart';
import '../core/platform.dart';
import '../core/updater.dart';
import '../core/web_share.dart';

import 'package:flutter/services.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<void> _rename(BuildContext context, ConnectService c) async {
    final ctrl = TextEditingController(text: c.deviceName);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nombre de este dispositivo'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (name != null) await c.rename(name);
  }

  String _updateText(Updater u) => switch (u.status) {
    UpdateStatus.idle => 'Busca nuevas versiones cada 6 horas',
    UpdateStatus.checking => 'Buscando…',
    UpdateStatus.upToDate => 'Estás en la última versión',
    UpdateStatus.downloading =>
      'Descargando build ${u.latestBuild}: ${u.progress}%',
    UpdateStatus.installing => 'Instalando build ${u.latestBuild}…',
    UpdateStatus.error => 'Error: ${u.message}',
  };

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ConnectService>();
    final u = context.watch<Updater>();
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
          child: Text(
            'Ajustes',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        const _Header('Perfil'),
        Builder(
          builder: (context) {
            final lib = context.watch<Library>();
            final p = lib.current;
            return ListTile(
              leading: CircleAvatar(
                backgroundColor: Color(p?.color ?? 0xFF888888),
                child: Text(
                  p?.name.characters.first.toUpperCase() ?? '?',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              title: Text(p?.name ?? ''),
              subtitle: const Text(
                'Historial y favoritos propios, guardados solo en este dispositivo',
              ),
              trailing: FilledButton.tonal(
                onPressed: lib.signOut,
                child: const Text('Cambiar perfil'),
              ),
            );
          },
        ),
        const _Header('Conexión entre dispositivos'),
        ListTile(
          leading: const Icon(Icons.badge_outlined),
          title: const Text('Nombre de este dispositivo'),
          subtitle: Text(c.deviceName),
          onTap: () => _rename(context, c),
        ),
        ListTile(
          leading: const Icon(Icons.settings_remote),
          title: const Text('Controlado desde'),
          subtitle: Text(
            c.controllers == 0
                ? 'Ningún dispositivo'
                : '${c.controllers} dispositivo(s)',
          ),
        ),
        ListTile(
          leading: const Icon(Icons.wifi_find),
          title: const Text('Dispositivos encontrados'),
          subtitle: Text(
            c.visibleDevices.isEmpty
                ? 'Ninguno en esta red'
                : c.visibleDevices.map((d) => d.name).join(', '),
          ),
        ),
        if (isWindows) ...[
          const _Header('Compartir por link (versión web)'),
          const _WebShareTile(),
        ],
        const _Header('Actualizaciones'),
        ListTile(
          leading: const Icon(Icons.system_update),
          title: Text('Versión: build ${kBuild == 0 ? 'local' : kBuild}'),
          subtitle: Text(
            isAndroid
                ? (u.supported
                      ? _updateText(u)
                      : 'Compilación local: sin autoactualización')
                : 'En Windows descarga la nueva versión desde GitHub',
          ),
          trailing: u.supported
              ? FilledButton.tonal(
                  onPressed: u.status == UpdateStatus.downloading
                      ? null
                      : u.check,
                  child: const Text('Buscar ahora'),
                )
              : null,
        ),
        if (u.status == UpdateStatus.downloading)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LinearProgressIndicator(value: u.progress / 100),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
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

class _WebShareTile extends StatelessWidget {
  const _WebShareTile();

  @override
  Widget build(BuildContext context) {
    final w = context.watch<WebShare>();
    Widget link(String label, String url) => ListTile(
      dense: true,
      title: Text(label),
      subtitle: SelectableText(url),
      trailing: IconButton(
        tooltip: 'Copiar',
        icon: const Icon(Icons.copy),
        onPressed: () {
          Clipboard.setData(ClipboardData(text: url));
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Link copiado')));
        },
      ),
    );
    return Column(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.public),
          title: const Text('Abrir Sonora desde cualquier navegador'),
          subtitle: Text(
            w.status ??
                (w.running
                    ? 'Activo mientras este PC esté encendido y Sonora abierta'
                    : 'Usa la conexión de este PC; el link cambia cada vez que se activa'),
          ),
          value: w.running || w.busy,
          onChanged: w.busy ? null : (v) => v ? w.start() : w.stop(),
        ),
        if (w.publicUrl != null) link('Link público', w.publicUrl!),
        if (w.lanUrl != null) link('En tu red Wi-Fi', w.lanUrl!),
      ],
    );
  }
}
