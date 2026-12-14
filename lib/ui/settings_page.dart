import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/connect_service.dart';
import '../core/downloads.dart';
import '../core/settings.dart';
import 'downloads_page.dart' show fmtBytes;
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
        const _PlaybackSection(),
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

class _PlaybackSection extends StatelessWidget {
  const _PlaybackSection();

  Future<T?> _pick<T>(
    BuildContext context,
    String title,
    List<(T, String)> options,
    T current,
  ) {
    return showDialog<T>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          for (final (v, label) in options)
            ListTile(
              autofocus: v == current,
              leading: Icon(
                v == current
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
              ),
              title: Text(label),
              onTap: () => Navigator.pop(ctx, v),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final dl = context.watch<Downloads>();
    final qualities = [for (final q in AudioQuality.values) (q, q.label)];
    const themes = [
      (ThemeMode.dark, 'Oscuro'),
      (ThemeMode.light, 'Claro'),
      (ThemeMode.system, 'Según el sistema'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Header('Calidad de audio'),
        ListTile(
          leading: const Icon(Icons.graphic_eq),
          title: const Text('Al reproducir por internet'),
          subtitle: Text(s.quality.label),
          onTap: () async {
            final q = await _pick(
              context,
              'Calidad al reproducir',
              qualities,
              s.quality,
            );
            if (q != null) s.setQuality(q);
          },
        ),
        if (dl.supported)
          ListTile(
            leading: const Icon(Icons.download),
            title: const Text('Al descargar'),
            subtitle: Text(s.downloadQuality.label),
            onTap: () async {
              final q = await _pick(
                context,
                'Calidad de descarga',
                qualities,
                s.downloadQuality,
              );
              if (q != null) s.setDownloadQuality(q);
            },
          ),
        if (!kIsWeb) ...[
          const _Header('Sonido'),
          ListTile(
            leading: const Icon(Icons.equalizer),
            title: const Text('Ecualizador'),
            subtitle: Text(s.eqPreset),
            onTap: () async {
              final e = await _pick(context, 'Ecualizador', [
                for (final k in eqPresets.keys) (k, k),
              ], s.eqPreset);
              if (e != null) s.setEq(e);
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.volume_up_outlined),
            title: const Text('Nivelar volumen'),
            subtitle: const Text(
              'Todas las canciones suenan a un volumen parecido',
            ),
            value: s.normalize,
            onChanged: s.setNormalize,
          ),
        ],
        const _Header('Apariencia'),
        ListTile(
          leading: const Icon(Icons.dark_mode_outlined),
          title: const Text('Tema'),
          subtitle: Text(themes.firstWhere((t) => t.$1 == s.themeMode).$2),
          onTap: () async {
            final m = await _pick(context, 'Tema', themes, s.themeMode);
            if (m != null) s.setTheme(m);
          },
        ),
        SwitchListTile(
          secondary: const Icon(Icons.lyrics_outlined),
          title: const Text('Mostrar letra al abrir el reproductor'),
          subtitle: const Text('Letras sincronizadas de LRCLIB'),
          value: s.showLyrics,
          onChanged: s.setShowLyrics,
        ),
        if (dl.supported) ...[
          const _Header('Almacenamiento'),
          ListTile(
            leading: const Icon(Icons.sd_storage_outlined),
            title: const Text('Descargas'),
            subtitle: Text(
              '${dl.tracks.length} canciones · ${fmtBytes(dl.totalBytes)}',
            ),
            trailing: dl.tracks.isEmpty
                ? null
                : TextButton(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('¿Borrar todas las descargas?'),
                          content: const Text(
                            'Las canciones seguirán disponibles por internet.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancelar'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Borrar'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        for (final t in List.of(dl.tracks)) {
                          await dl.remove(t);
                        }
                      }
                    },
                    child: const Text('Borrar todo'),
                  ),
          ),
        ],
      ],
    );
  }
}
