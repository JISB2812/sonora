import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/audio_cache.dart';
import '../core/auto_backup.dart';
import '../core/connect_service.dart';
import '../core/diag.dart';
import '../core/image_cache.dart';
import '../core/library.dart';
import '../core/settings.dart';

/// Panel de privacidad (plan 2 · 09.33): qué guarda Sonora, dónde y con qué
/// sale a internet, con un botón para borrar cada cosa.
class PrivacyPage extends StatefulWidget {
  const PrivacyPage({super.key});

  static void open(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const PrivacyPage()));

  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

/// Tamaños medidos al abrir el panel.
class PrivacySizes {
  const PrivacySizes({
    this.images = 0,
    this.log = 0,
    this.backups = 0,
    this.pages = 0,
  });
  final int images, log, backups, pages;
}

/// «12 MB», «850 KB».
String readableBytes(int b) {
  if (b >= 1 << 30) return '${(b / (1 << 30)).toStringAsFixed(1)} GB';
  if (b >= 1 << 20) return '${(b / (1 << 20)).round()} MB';
  if (b >= 1 << 10) return '${(b / (1 << 10)).round()} KB';
  return '$b B';
}

class _PrivacyPageState extends State<PrivacyPage> {
  late Future<PrivacySizes> _sizes = _measure();

  Future<PrivacySizes> _measure() async {
    final lib = context.read<Library>();
    // Cada medida por su cuenta: si una falla, las demás se muestran igual.
    Future<int> safe(FutureOr<int> Function() f) async {
      try {
        return await f();
      } catch (_) {
        return 0;
      }
    }

    return PrivacySizes(
      images: await safe(ImageDiskCache.bytes),
      log: await safe(Diag.bytes),
      backups: await safe(() async => (await AutoBackup.files()).length),
      pages: await safe(lib.db.cacheCount),
    );
  }

  void _refresh() {
    final next = _measure();
    setState(() {
      _sizes = next;
    });
  }

  Future<void> _confirm(
    String title,
    String body,
    String action,
    Future<void> Function() run,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await run();
    if (!mounted) return;
    _refresh();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Listo, borrado.')));
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final settings = context.watch<Settings>();
    final cache = _maybe<AudioCache?>(context);
    final connect = _maybe<ConnectService>(context);
    final profile = lib.current?.name ?? 'este perfil';
    final theme = Theme.of(context);

    Widget item({
      required IconData icon,
      required String title,
      required String detail,
      String? button,
      VoidCallback? onTap,
    }) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(detail),
      trailing: button == null
          ? null
          : TextButton(onPressed: onTap, child: Text(button)),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Privacidad')),
      body: FutureBuilder<PrivacySizes>(
        future: _sizes,
        builder: (context, snap) {
          final s = snap.data ?? const PrivacySizes();
          final keys = [
            if (settings.geminiKey.isNotEmpty) 'Gemini',
            if (settings.listenBrainzToken.isNotEmpty) 'ListenBrainz',
            if (settings.spotifySecret.isNotEmpty) 'Spotify',
          ];
          return ListView(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  'Todo queda en este equipo: Sonora no tiene cuentas ni '
                  'servidor propio. Sale a internet solo para buscar y '
                  'escuchar (YouTube), las letras (LRCLIB), las radios y '
                  'podcasts, las actualizaciones (GitHub) y, si les pusiste '
                  'una clave, Gemini y ListenBrainz.',
                ),
              ),
              _title(theme, 'Lo de $profile'),
              item(
                icon: Icons.history,
                title: 'Historial reciente',
                detail: '${lib.history.length} canciones',
                button: lib.history.isEmpty ? null : 'Borrar',
                onTap: () => _confirm(
                  '¿Borrar el historial?',
                  'Se borra lo último que escuchó $profile. Las favoritas y '
                      'las listas quedan.',
                  'Borrar',
                  () async => lib.clearHistory(),
                ),
              ),
              item(
                icon: Icons.favorite_border,
                title: 'Favoritas, listas y artistas seguidos',
                detail:
                    '${lib.favorites.length} favoritas · '
                    '${lib.playlists.length} listas · '
                    '${lib.followed.length} artistas',
              ),
              _title(theme, 'Guardado en el equipo'),
              if (cache != null)
                item(
                  icon: Icons.offline_bolt_outlined,
                  title: 'Canciones ya escuchadas',
                  detail:
                      '${cache.count} canciones · '
                      '${readableBytes(cache.totalBytes)}',
                  button: cache.count == 0 ? null : 'Vaciar',
                  onTap: () => _confirm(
                    '¿Vaciar las canciones guardadas?',
                    'Vuelven a sonar por internet. Las descargas que '
                        'elegiste no se tocan.',
                    'Vaciar',
                    cache.clear,
                  ),
                ),
              item(
                icon: Icons.image_outlined,
                title: 'Portadas',
                detail: readableBytes(s.images),
                button: s.images == 0 ? null : 'Vaciar',
                onTap: () => _confirm(
                  '¿Vaciar las portadas?',
                  'Se vuelven a bajar cuando hagan falta.',
                  'Vaciar',
                  ImageDiskCache.clear,
                ),
              ),
              item(
                icon: Icons.web_outlined,
                title: 'Páginas de artistas y álbumes',
                detail: '${s.pages} guardadas para abrir más rápido',
                button: s.pages == 0 ? null : 'Vaciar',
                onTap: () => _confirm(
                  '¿Vaciar las páginas guardadas?',
                  'Se vuelven a pedir la próxima vez que las abras.',
                  'Vaciar',
                  () async => lib.db.cacheClear(),
                ),
              ),
              item(
                icon: Icons.bug_report_outlined,
                title: 'Registro técnico',
                detail:
                    '${readableBytes(s.log)} · sin direcciones completas ni '
                    'claves',
                button: s.log == 0 ? null : 'Borrar',
                onTap: () => _confirm(
                  '¿Borrar el registro técnico?',
                  'Sirve para encontrar fallas. Se empieza uno nuevo.',
                  'Borrar',
                  Diag.clear,
                ),
              ),
              item(
                icon: Icons.backup_outlined,
                title: 'Respaldos automáticos',
                detail: s.backups == 0
                    ? 'Ninguno todavía'
                    : '${s.backups} (uno por semana, los 4 más nuevos)',
                button: s.backups == 0 ? null : 'Borrar',
                onTap: () => _confirm(
                  '¿Borrar los respaldos automáticos?',
                  'No se pueden recuperar. La semana que viene se hace uno '
                      'nuevo.',
                  'Borrar',
                  () async => AutoBackup.deleteAll(),
                ),
              ),
              _title(theme, 'Claves y permisos'),
              item(
                icon: Icons.key_outlined,
                title: 'Claves guardadas',
                detail: keys.isEmpty
                    ? 'Ninguna'
                    : '${keys.join(', ')} · guardadas solo en este equipo',
                button: keys.isEmpty ? null : 'Quitar',
                onTap: () => _confirm(
                  '¿Quitar las claves?',
                  'Se dejan de usar ${keys.join(', ')}. Las podés volver a '
                      'poner en Ajustes.',
                  'Quitar',
                  () async {
                    settings
                      ..setGeminiKey('')
                      ..setListenBrainzToken('')
                      ..setSpotifyApp('', '');
                  },
                ),
              ),
              if (connect != null)
                item(
                  icon: Icons.devices_other_outlined,
                  title: 'Equipos con permiso',
                  detail: connect.trusted.isEmpty
                      ? 'Ninguno'
                      : '${connect.trusted.length} pueden controlar este sin '
                            'preguntar',
                  button: connect.trusted.isEmpty ? null : 'Olvidar',
                  onTap: () => _confirm(
                    '¿Olvidar los equipos?',
                    'La próxima vez que quieran controlar este, Sonora '
                        'vuelve a preguntar.',
                    'Olvidar',
                    () async => connect.forgetTrusted(),
                  ),
                ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  Widget _title(ThemeData theme, String t) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(t, style: theme.textTheme.titleSmall),
  );
}

/// Lo que esta pantalla usa si está a mano (en pruebas o en la web puede no
/// estar).
T? _maybe<T>(BuildContext context) {
  try {
    return Provider.of<T>(context);
  } on ProviderNotFoundException {
    return null;
  }
}
