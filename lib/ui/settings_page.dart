import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/party.dart';
import 'about_page.dart';
import '../core/csv_export.dart';
import '../core/audio_cache.dart';
import '../core/device_form.dart';
import '../core/power.dart';
import '../core/shutdown.dart';
import '../core/backup.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/connect_service.dart';
import '../core/diag.dart';
import '../core/metrics.dart';
import '../core/downloads.dart';
import '../core/library.dart';
import '../core/listenbrainz.dart';
import '../core/music_source.dart';
import '../core/platform.dart';
import '../core/settings.dart';
import '../core/updater.dart';
import '../core/web_share.dart';
import 'downloads_page.dart' show fmtBytes;
import 'profiles_page.dart' show askName;
import 'personalization_page.dart';
import 'player_skins.dart' show PlayerSkin;
import 'kit/surface.dart';
import 'sound_controls.dart';
import 'widgets.dart' show Pressable, ProfileAvatar;
import 'party_page.dart';
import 'privacy_page.dart';
import 'sync_section.dart';

/// Ajustes agrupados por categorías; cada una abre su propia página.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final cats = <(IconData, String, String, Widget)>[
      (
        Icons.palette_outlined,
        'Personalización',
        '${PlayerSkin.all.length} estilos para toda la app, colores, fondo, tamaño de letra',
        const PersonalizationPage(),
      ),
      (
        Icons.tune,
        'Reproducción y sonido',
        'Ecualizador de 10 bandas, realce, volumen extra, velocidad, tono',
        const _SoundSection(),
      ),
      (
        Icons.high_quality_outlined,
        'Calidad y descargas',
        'Calidad de streaming y descarga, almacenamiento',
        const _QualitySection(),
      ),
      (
        Icons.auto_awesome,
        'Asistente IA',
        'Pedile música con tus palabras (Gemini de Google)',
        const AssistantSettings(),
      ),
      (
        Icons.devices_other,
        'Dispositivo y conexión',
        'Nombre, conectar con otros equipos${isWindows ? ', compartir por link' : ''}',
        const _DeviceSection(),
      ),
      (
        Icons.sync,
        'Sincronizar mis equipos',
        'Mismo historial y biblioteca en celular, tablet, TV y PC',
        const SyncSection(),
      ),
      (
        Icons.people_outline,
        'Perfiles',
        'Familia, colores, cambiar de perfil',
        const _ProfilesSection(),
      ),
      (
        Icons.system_update,
        'Actualizaciones y acerca de',
        'Versión ${kBuild == 0 ? 'local' : 'build $kBuild'}',
        const _AboutSection(),
      ),
    ];
    final t = Theme.of(context);
    final sf = context.surface;
    final tv = DeviceInfo.form == DeviceForm.tv;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
      children: [
        Text('Ajustes', style: t.textTheme.headlineMedium),
        const SizedBox(height: 16),
        _ProfileCard(lib),
        const SizedBox(height: 16),
        SurfaceCard(
          // Deja lugar al aro de foco de la TV.
          padding: EdgeInsets.all(tv ? 6 : 0),
          child: Column(
            children: [
              for (final (i, (icon, title, sub, page)) in cats.indexed) ...[
                if (i > 0) const Divider(indent: 70, endIndent: 16),
                _CategoryTile(
                  icon: icon,
                  title: title,
                  subtitle: sub,
                  tone: sf.tones[i % sf.tones.length],
                  autofocus: i == 0,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      // Personalización trae su propia pantalla.
                      builder: (_) => page is PersonalizationPage
                          ? page
                          : Scaffold(
                              appBar: AppBar(title: Text(title)),
                              body: ListView(
                                padding: const EdgeInsets.all(12),
                                children: [page],
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tone,
    required this.autofocus,
    required this.onTap,
  });
  final IconData icon;
  final String title, subtitle;
  final Color tone;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final tile = ListTile(
      autofocus: autofocus,
      contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
      horizontalTitleGap: 14,
      leading: IconPlate(icon, tone: tone),
      title: Text(title, style: t.textTheme.titleMedium),
      subtitle: Text(
        subtitle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: t.textTheme.bodyMedium?.copyWith(
          color: t.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
    return DeviceInfo.form == DeviceForm.tv
        ? Pressable(
            flat: true,
            shape: context.surface.shape(context.surface.tileRadius),
            child: tile,
          )
        : tile;
  }
}

/// Quién está usando la app, con sus números y el cambio de perfil.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard(this.lib);
  final Library lib;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final p = lib.current;
    final change = FilledButton.tonal(
      onPressed: lib.signOut,
      child: const Text('Cambiar perfil'),
    );
    final who = Row(
      children: [
        ProfileAvatar(
          name: p?.name ?? '',
          color: Color(p?.color ?? 0xFF888888),
          size: 56,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FitTitle(p?.name ?? '', style: t.textTheme.titleLarge),
              const SizedBox(height: 2),
              Text(
                '${lib.totalPlays} reproducciones · ${lib.favorites.length} favoritas',
                style: t.textTheme.bodyMedium?.copyWith(
                  color: t.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (_, box) => box.maxWidth > 460
            ? Row(
                children: [
                  Expanded(child: who),
                  const SizedBox(width: 16),
                  change,
                ],
              )
            // En el celular el botón va abajo: los números entran enteros.
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [who, const SizedBox(height: 14), change],
              ),
      ),
    );
  }
}

const autoDownloadSizes = [512, 1024, 2048, 5120, 10240];
String fmtMb(int mb) => mb < 1024 ? '$mb MB' : '${mb ~/ 1024} GB';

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

class _SoundSection extends StatelessWidget {
  const _SoundSection();

  @override
  Widget build(BuildContext context) => const SoundControls();
}

class _QualitySection extends StatelessWidget {
  const _QualitySection();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final dl = context.watch<Downloads>();
    final qualities = [for (final q in AudioQuality.values) (q, q.label)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Header('Calidad de audio'),
        ListTile(
          leading: const Icon(Icons.wifi),
          title: Text(isAndroid ? 'Con Wi-Fi' : 'Al reproducir por internet'),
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
        if (isAndroid)
          ListTile(
            leading: const Icon(Icons.signal_cellular_alt),
            title: const Text('Con datos móviles'),
            subtitle: Text(
              '${s.mobileQuality.label}. Nunca es mejor que la de Wi-Fi.',
            ),
            onTap: () async {
              final q = await _pick(
                context,
                'Calidad con datos móviles',
                qualities,
                s.mobileQuality,
              );
              if (q != null) s.setMobileQuality(q);
            },
          ),
        if (dl.supported) ...[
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
          SwitchListTile(
            secondary: const Icon(Icons.offline_pin_outlined),
            title: const Text('Guardar solas las más escuchadas'),
            subtitle: const Text(
              'En calidad máxima (m4a), para que suenen sin internet',
            ),
            value: s.autoDownload,
            onChanged: s.setAutoDownload,
          ),
          if (s.autoDownload) ...[
            if (isAndroid)
              SwitchListTile(
                secondary: const Icon(Icons.wifi),
                title: const Text('Guardar solo con Wi-Fi'),
                value: s.autoDownloadWifi,
                onChanged: s.setAutoDownloadWifi,
              ),
            ListTile(
              leading: const Icon(Icons.data_usage),
              title: const Text('Espacio para las automáticas'),
              subtitle: Text(
                '${fmtMb(s.autoDownloadMb)} (unas ${s.autoDownloadMb ~/ 4} canciones). '
                'Al llenarse, se borran las que menos escuchás.',
              ),
              onTap: () async {
                final mb = await _pick(
                  context,
                  'Espacio para las automáticas',
                  [for (final m in autoDownloadSizes) (m, fmtMb(m))],
                  s.autoDownloadMb,
                );
                if (mb != null) s.setAutoDownloadMb(mb);
              },
            ),
          ],
          const _Header('Almacenamiento'),
          const _CacheTile(),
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
                          title: Text(
                            '¿Borrar ${dl.tracks.length} descargas (${fmtBytes(dl.totalBytes)})?',
                          ),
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

/// Canciones ya escuchadas que quedan en el equipo (plan 2 · 05.41).
class _CacheTile extends StatelessWidget {
  const _CacheTile();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<AudioCache?>();
    if (c == null) return const SizedBox.shrink();
    final s = context.read<Settings>();
    return ListTile(
      leading: const Icon(Icons.replay_circle_filled_outlined),
      title: const Text('Recordar lo escuchado'),
      subtitle: Text(
        c.limitMb == 0
            ? 'Apagado: cada vez se baja de nuevo'
            : '${c.count} canciones · ${fmtBytes(c.totalBytes)} de '
                  '${fmtMb(c.limitMb)}. Al repetirlas suenan al instante.',
      ),
      onTap: () async {
        final mb = await _pick(context, 'Espacio para lo ya escuchado', [
          for (final m in AudioCache.sizes) (m, m == 0 ? 'Apagado' : fmtMb(m)),
        ], c.limitMb);
        if (mb == null) return;
        s.setAudioCacheMb(mb);
        await c.applyLimit();
      },
      trailing: c.count == 0
          ? null
          : TextButton(onPressed: c.clear, child: const Text('Vaciar')),
    );
  }
}

/// El modo fiesta, si esta pantalla lo tiene a mano (no en la web ni en
/// vistas sueltas).
PartyService? _party(BuildContext context) {
  if (kIsWeb) return null;
  try {
    return context.watch<PartyService>();
  } on ProviderNotFoundException {
    return null;
  }
}

class _DeviceSection extends StatelessWidget {
  const _DeviceSection();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ConnectService>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Header('Este dispositivo'),
        ListTile(
          leading: const Icon(Icons.badge_outlined),
          title: const Text('Nombre'),
          subtitle: Text(c.deviceName),
          onTap: () async {
            final n = await askName(
              context,
              'Nombre de este dispositivo',
              c.deviceName,
            );
            if (n != null) await c.rename(n);
          },
        ),
        if (isAndroid) const _FormTile(),
        const _Header('Conexión entre dispositivos'),
        if (_party(context) case final party?)
          ListTile(
            leading: const Icon(Icons.celebration_outlined),
            title: const Text('Modo fiesta'),
            subtitle: Text(
              party.on
                  ? 'Abierta: los invitados piden canciones con un QR'
                  : 'Los invitados piden canciones desde su celular con un QR',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => PartyPage.open(context),
          ),
        ListTile(
          leading: const Icon(Icons.lan_outlined),
          title: const Text('Dirección en la Wi-Fi'),
          subtitle: Text(
            c.myIp.isEmpty
                ? 'Sin Wi-Fi'
                : '${c.myIp} · si el celular no la ve, usá «Conectar por IP»',
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.how_to_reg_outlined),
          title: const Text('Aceptar equipos de mi Wi-Fi sin preguntar'),
          subtitle: const Text(
            'Recomendado en la TV: conectar el celular no pide el control remoto',
          ),
          value: c.autoAccept,
          onChanged: c.setAutoAccept,
        ),
        if (DeviceInfo.form != DeviceForm.tv && !kIsWeb)
          ValueListenableBuilder<bool>(
            valueListenable: Power.saving,
            builder: (_, on, _) => SwitchListTile(
              secondary: const Icon(Icons.battery_saver),
              title: const Text('Cuidar la batería'),
              subtitle: Text(
                on
                    ? 'Ahora está ahorrando: menos animaciones y sincroniza '
                          'más espaciado.'
                    : 'Con menos de 20 %, menos animaciones y tareas de fondo. '
                          'La música suena igual.',
              ),
              value: context.watch<Settings>().batterySaver,
              onChanged: context.read<Settings>().setBatterySaver,
            ),
          ),
        if (DeviceInfo.form == DeviceForm.tv)
          SwitchListTile(
            secondary: const Icon(Icons.bedtime_outlined),
            title: const Text('Pausar si nadie toca nada en 3 horas'),
            subtitle: const Text('Por si la TV quedó sonando sola'),
            value: context.watch<Settings>().idleStop,
            onChanged: context.read<Settings>().setIdleStop,
          ),
        SwitchListTile(
          secondary: const Icon(Icons.pin_outlined),
          title: const Text('Pedir un código a los equipos nuevos'),
          subtitle: Text(
            c.requireCode
                ? 'Cada equipo escribe una vez el código que aparece aquí y '
                      'después entra directo'
                : 'Para que en tu Wi-Fi solo se conecte quien ve esta pantalla. '
                      'Al activarlo, cada equipo escribe el código una vez',
          ),
          value: c.requireCode,
          onChanged: c.setRequireCode,
        ),
        if (c.trusted.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('Equipos con permiso'),
            subtitle: Text(
              '${c.trusted.length} pueden controlar este sin preguntar · tocá para ver',
            ),
            onTap: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              builder: (ctx) => ListenableBuilder(
                listenable: c,
                builder: (ctx, _) => ListView(
                  shrinkWrap: true,
                  children: [
                    for (final id in c.trusted)
                      ListTile(
                        leading: const Icon(Icons.devices_other),
                        title: Text(c.trustedNames[id] ?? 'Equipo sin nombre'),
                        subtitle: Text(
                          id.length > 8
                              ? 'ID ${id.substring(0, 8)}…'
                              : 'ID $id',
                        ),
                        trailing: TextButton(
                          onPressed: () => c.untrust(id),
                          child: const Text('Quitar permiso'),
                        ),
                      ),
                    if (c.trusted.isEmpty)
                      const ListTile(title: Text('Ningún equipo con permiso')),
                  ],
                ),
              ),
            ),
            trailing: TextButton(
              onPressed: c.forgetTrusted,
              child: const Text('Olvidar'),
            ),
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
          title: const Text('Dispositivos encontrados en tu Wi-Fi'),
          subtitle: Text(
            c.scanning
                ? 'Buscando en toda la red…'
                : c.visibleDevices.isEmpty
                ? 'Ninguno. Abrí Sonora en otro equipo de la misma red.'
                : c.visibleDevices.map((d) => d.name).join(', '),
          ),
          trailing: IconButton(
            tooltip: 'Buscar de nuevo',
            icon: const Icon(Icons.refresh),
            onPressed: c.scanning
                ? null
                : () {
                    c.announceNow();
                    c.scan();
                  },
          ),
        ),
        if (isWindows) ...[
          const _Header('Compartir por link (versión web)'),
          const _WebShareTile(),
        ],
      ],
    );
  }
}

/// Tipo de equipo: decide el diseño y qué versión baja al actualizar.
class _FormTile extends StatelessWidget {
  const _FormTile();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final f = DeviceInfo.form;
    return ListTile(
      leading: Icon(switch (f) {
        DeviceForm.tv => Icons.tv,
        DeviceForm.tablet => Icons.tablet_android,
        _ => Icons.smartphone,
      }),
      title: const Text('Tipo de equipo'),
      subtitle: Text(
        '${f.label}${s.deviceForm == 'auto' ? ' (detectado)' : ''} · '
        'se actualiza con la versión de ${f.label.toLowerCase()}'
        '${DeviceInfo.mismatch ? '. Instalada: la de ${DeviceInfo.built!.label.toLowerCase()}; la próxima búsqueda la cambia.' : ''}',
      ),
      onTap: () async {
        final v = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('Tipo de equipo'),
            children: [
              for (final (k, l) in [
                ('auto', 'Detectar solo (${DeviceInfo.detected.label})'),
                ('phone', 'Celular'),
                ('tablet', 'Tablet'),
                ('tv', 'TV'),
              ])
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, k),
                  child: Row(
                    children: [
                      Icon(
                        s.deviceForm == k
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Text(l),
                    ],
                  ),
                ),
            ],
          ),
        );
        if (v == null || !context.mounted) return;
        context.read<Settings>().setDeviceForm(v);
        if (DeviceInfo.mismatch) context.read<Updater>().check();
      },
    );
  }
}

class _ProfilesSection extends StatelessWidget {
  const _ProfilesSection();

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Header('Perfiles de este dispositivo'),
        for (final p in lib.profiles)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Color(p.color),
              child: Text(
                p.name.characters.first.toUpperCase(),
                style: const TextStyle(color: Colors.white),
              ),
            ),
            title: Text(p.name),
            subtitle: Text(
              p == lib.current ? 'Perfil actual' : 'Tocá para cambiar el color',
            ),
            onTap: () async {
              final c = await showDialog<int>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text('Color de ${p.name}'),
                  content: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final c in accentChoices)
                        InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => Navigator.pop(ctx, c),
                          child: CircleAvatar(
                            backgroundColor: Color(c),
                            radius: 22,
                          ),
                        ),
                    ],
                  ),
                ),
              );
              if (c != null) lib.setProfileColor(p, c);
            },
            trailing: IconButton(
              tooltip: 'Cambiar nombre',
              icon: const Icon(Icons.edit),
              onPressed: () async {
                final n = await askName(context, 'Cambiar nombre', p.name);
                if (n != null) lib.renameProfile(p, n);
              },
            ),
          ),
        ListTile(
          leading: const Icon(Icons.person_add_alt),
          title: const Text('Añadir perfil'),
          onTap: () async {
            final n = await askName(context, 'Nuevo perfil');
            if (n != null) lib.addProfile(n);
          },
        ),
        ListTile(
          leading: const Icon(Icons.switch_account),
          title: const Text('Cambiar de perfil'),
          onTap: () {
            Navigator.of(context).popUntil((r) => r.isFirst);
            lib.signOut();
          },
        ),
        if (lib.current case final p?)
          ListTile(
            leading: const Icon(Icons.delete_sweep_outlined),
            title: Text('Borrar los datos de ${p.name}'),
            subtitle: const Text(
              'Historial, favoritos, listas, estadísticas y podcasts',
            ),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text('¿Borrar los datos de ${p.name}?'),
                  content: const Text(
                    'Se borran su historial, favoritos, listas y estadísticas '
                    'de este equipo. No se puede deshacer.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Borrar datos'),
                    ),
                  ],
                ),
              );
              if (ok == true) lib.clearProfileData();
            },
          ),
        ListTile(
          leading: const Icon(Icons.privacy_tip_outlined),
          title: const Text('Privacidad'),
          subtitle: const Text('Qué guarda Sonora y con qué sale a internet'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => PrivacyPage.open(context),
        ),
        if (!kIsWeb) ...[
          ListTile(
            leading: const Icon(Icons.save_alt),
            title: const Text('Guardar copia de seguridad'),
            subtitle: const Text(
              'Perfiles, favoritos, listas, historial y ajustes en un archivo',
            ),
            onTap: () => _exportBackup(context),
          ),
          ListTile(
            leading: const Icon(Icons.settings_backup_restore),
            title: const Text('Restaurar una copia'),
            subtitle: const Text('Reemplaza lo de este equipo por la copia'),
            onTap: () => _restoreBackup(context),
          ),
          ListTile(
            leading: const Icon(Icons.table_view_outlined),
            title: const Text('Exportar a planilla (CSV)'),
            subtitle: const Text(
              'Historial, favoritas y listas de este perfil, para Excel u otra app',
            ),
            onTap: () => _exportCsv(context),
          ),
        ],
      ],
    );
  }
}

/// Guarda el registro completo, un JSON por renglón (plan 2 · 05.47).
Future<void> _exportLog(BuildContext context) async {
  final m = ScaffoldMessenger.of(context);
  try {
    final text = await Diag.exportJsonl();
    final d = DateTime.now().toIso8601String().substring(0, 10);
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Guardar registro de Sonora',
      fileName: 'sonora-registro-$d.jsonl',
      bytes: Uint8List.fromList(utf8.encode(text)),
      mimeType: 'application/x-ndjson',
    );
    if (uri == null) return;
    m.showSnackBar(const SnackBar(content: Text('Registro guardado')));
  } catch (e) {
    m.showSnackBar(SnackBar(content: Text('No se pudo guardar: $e')));
  }
}

Future<void> _exportBackup(BuildContext context) async {
  final m = ScaffoldMessenger.of(context);
  final db = context.read<Library>().db;
  try {
    final text = Backup.export(await SharedPreferences.getInstance(), db: db);
    final d = DateTime.now();
    final name =
        'sonora-copia-${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}.json';
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Guardar copia de Sonora',
      fileName: name,
      bytes: Uint8List.fromList(utf8.encode(text)),
      mimeType: 'application/json',
    );
    if (uri == null) return;
    m.showSnackBar(const SnackBar(content: Text('Copia guardada')));
  } catch (e) {
    m.showSnackBar(SnackBar(content: Text('No se pudo guardar la copia: $e')));
  }
}

/// Copia de la base para revisar fallas (plan 2 · 06.57).
Future<void> _exportDb(BuildContext context) async {
  final m = ScaffoldMessenger.of(context);
  final db = context.read<Library>().db;
  try {
    final bytes = await db.exportCopy();
    if (bytes == null) return;
    final d = DateTime.now().toIso8601String().substring(0, 10);
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Guardar la base de Sonora',
      fileName: 'sonora-base-$d.db',
      bytes: Uint8List.fromList(bytes),
    );
    if (uri == null) return;
    m.showSnackBar(const SnackBar(content: Text('Base guardada')));
  } catch (e) {
    m.showSnackBar(SnackBar(content: Text('No se pudo guardar: $e')));
  }
}

/// Planilla con lo del perfil actual (plan 2 · 06.46).
Future<void> _exportCsv(BuildContext context) async {
  final m = ScaffoldMessenger.of(context);
  final lib = context.read<Library>();
  final p = lib.current;
  if (p == null) return;
  try {
    final tags = lib.tagsById, notes = lib.notesById;
    final text = CsvExport.build(
      plays: lib.db.recentPlays(p.id, limit: 50000),
      favorites: lib.favorites,
      playlists: lib.playlists,
      tagsOf: (t) => tags[t.id] ?? const {},
      noteOf: (t) => notes[t.id],
    );
    final d = DateTime.now().toIso8601String().substring(0, 10);
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Guardar planilla de Sonora',
      fileName: 'sonora-${_fileSafe(p.name)}-$d.csv',
      bytes: Uint8List.fromList(utf8.encode(text)),
      mimeType: 'text/csv',
    );
    if (uri == null) return;
    m.showSnackBar(const SnackBar(content: Text('Planilla guardada')));
  } catch (e) {
    m.showSnackBar(SnackBar(content: Text('No se pudo guardar: $e')));
  }
}

/// Nombre de perfil apto para un nombre de archivo.
String _fileSafe(String s) {
  final t = s.trim().toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{N}]+', unicode: true),
    '-',
  );
  final c = t.replaceAll(RegExp(r'^-+|-+$'), '');
  return c.isEmpty ? 'perfil' : c;
}

Future<void> _restoreBackup(BuildContext context) async {
  final m = ScaffoldMessenger.of(context);
  final db = context.read<Library>().db;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('¿Restaurar una copia?'),
      content: const Text(
        'Los perfiles, listas y ajustes de este equipo se reemplazan por los '
        'de la copia. Después Sonora se cerrará para aplicarla.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Elegir archivo'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  try {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Elegí la copia de Sonora',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (files.isEmpty) return;
    final text = utf8.decode(await files.first.readAsBytes());
    final n = await Backup.restore(
      await SharedPreferences.getInstance(),
      text,
      db: db,
    );
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.check_circle_outline),
        title: const Text('Copia restaurada'),
        content: Text(
          'Se recuperaron $n datos. Abrí Sonora de nuevo para verlos.',
        ),
        actions: [
          const FilledButton(
            onPressed: Shutdown.exitApp,
            child: Text('Cerrar Sonora'),
          ),
        ],
      ),
    );
  } on FormatException catch (e) {
    m.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (e) {
    m.showSnackBar(SnackBar(content: Text('No se pudo restaurar: $e')));
  }
}

class _AboutSection extends StatelessWidget {
  const _AboutSection();

  String _updateText(Updater u) => switch (u.status) {
    UpdateStatus.idle => 'Busca nuevas versiones cada 6 horas',
    UpdateStatus.checking => 'Buscando…',
    UpdateStatus.upToDate => 'Estás en la última versión',
    UpdateStatus.downloading =>
      'Descargando build ${u.latestBuild}: ${u.progress}%',
    UpdateStatus.ready =>
      'Build ${u.latestBuild} descargada y verificada. Lista para instalar.',
    UpdateStatus.installing => 'Instalando build ${u.latestBuild}…',
    UpdateStatus.error => 'Error: ${u.message}',
  };

  @override
  Widget build(BuildContext context) {
    final u = context.watch<Updater>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Header('Actualizaciones'),
        ListTile(
          leading: const Icon(Icons.system_update),
          title: Text(
            'Versión $appVersion · build ${kBuild == 0 ? 'local' : kBuild}${kEnv == 'prod' ? '' : ' (desarrollo)'}',
          ),
          subtitle: Text(
            u.supported
                ? _updateText(u)
                : 'Compilación local: sin autoactualización',
          ),
          trailing: !u.supported
              ? null
              : u.status == UpdateStatus.ready
              ? FilledButton(
                  onPressed: u.installWindowsNow,
                  child: const Text('Instalar y reiniciar'),
                )
              : FilledButton.tonal(
                  onPressed: u.status == UpdateStatus.downloading
                      ? null
                      : u.check,
                  child: const Text('Buscar ahora'),
                ),
        ),
        if (u.status == UpdateStatus.downloading)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LinearProgressIndicator(value: u.progress / 100),
          ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('Acerca de Sonora'),
          subtitle: const Text('Versión, plataforma y licencias'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const AboutPage())),
        ),
        if (u.supported) ...[
          SwitchListTile(
            secondary: const Icon(Icons.science_outlined),
            title: const Text('Recibir versiones beta'),
            subtitle: const Text(
              'Te llegan las novedades antes, para probarlas. Pueden tener fallas.',
            ),
            value: context.watch<Settings>().betaChannel,
            onChanged: (v) {
              context.read<Settings>().setBetaChannel(v);
              u.beta = v;
              u.check();
            },
          ),
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('Volver a la versión anterior'),
            subtitle: Text(
              isWindows ? 'Si la nueva te da problemas, instala la anterior.' : 'Android no deja instalar una versión vieja encima. Se vuelve a publicar la anterior con un número nuevo y llega como actualización.',
            ),
            onTap: isWindows
                ? () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('¿Volver a la versión anterior?'),
                        content: const Text(
                          'Se descarga la versión estable anterior. Tus listas y ajustes se conservan.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancelar'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Descargar la anterior'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) await u.rollbackWindows();
                  }
                : () => launchUrl(
                    Uri.parse(
                      'https://github.com/$kRepo/actions/workflows/rollback.yml',
                    ),
                    mode: LaunchMode.externalApplication,
                  ),
          ),
        ],
        const _Header('Diagnóstico'),
        ListTile(
          leading: const Icon(Icons.speed),
          title: const Text('Calidad en este equipo'),
          subtitle: Text(QualityMetrics.summary()),
        ),
        ListTile(
          leading: const Icon(Icons.insights_outlined),
          title: const Text('Qué pantallas usás más'),
          subtitle: Text(
            QualityMetrics.topScreens().isEmpty
                ? 'Todavía sin datos. Solo se cuenta acá, nunca sale del equipo.'
                : QualityMetrics.topScreens()
                      .take(5)
                      .map((e) => '${e.$1} ${e.$2}')
                      .join(' · '),
          ),
          trailing: IconButton(
            tooltip: 'Copiar mis métricas',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () {
              Clipboard.setData(
                ClipboardData(text: QualityMetrics.exportJson()),
              );
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Métricas copiadas (JSON)')),
              );
            },
          ),
        ),
        ListTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: const Text('Última búsqueda'),
          subtitle: Text(context.read<MusicSource>().lastSearchInfo),
          onLongPress: () => Clipboard.setData(
            ClipboardData(text: context.read<MusicSource>().lastSearchInfo),
          ),
        ),
        if (!kIsWeb)
          ListTile(
            leading: const Icon(Icons.storage_outlined),
            title: const Text('Exportar la base de datos'),
            subtitle: const Text(
              'Copia de la biblioteca para revisar una falla (sin claves)',
            ),
            onTap: () => _exportDb(context),
          ),
        ListTile(
          leading: const Icon(Icons.receipt_long),
          title: const Text('Registro técnico'),
          subtitle: const Text(
            'Qué pasó al cargar cada canción. Copialo y enviámelo si algo falla.',
          ),
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const _DiagPage())),
        ),
        Builder(
          builder: (context) {
            final st = context.read<Library>().db.sourceStats();
            if (st.isEmpty) return const SizedBox.shrink();
            final rows = st.entries.toList()
              ..sort(
                (a, b) =>
                    MusicSource.score(b.value)
                        .compareTo(MusicSource.score(a.value)),
              );
            return ListTile(
              leading: const Icon(Icons.leaderboard_outlined),
              title: const Text('Fuentes de audio'),
              subtitle: Text(
                [
                  for (final e in rows)
                    '${e.key}: ${e.value.$1} bien · ${e.value.$2} mal'
                        '${e.value.$1 > 0 ? ' · ${(e.value.$3 / 1000).toStringAsFixed(1)} s' : ''}',
                ].join('\n'),
              ),
            );
          },
        ),
        const _Header('Ayuda'),
        ListTile(
          leading: const Icon(Icons.help_outline),
          title: const Text('Preguntas frecuentes'),
          onTap: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const _FaqPage())),
        ),
        if (!isAndroid)
          const ListTile(
            leading: Icon(Icons.keyboard),
            title: Text('Atajos de teclado'),
            subtitle: Text('Pulsá F1 o ? en cualquier pantalla'),
          ),
        ListTile(
          leading: const Icon(Icons.lightbulb_outline),
          title: const Text('Enviar una idea o un problema'),
          subtitle: const Text(
            'Abre un formulario en GitHub con tu versión y el registro técnico',
          ),
          onTap: () => launchUrl(
            Uri.https('github.com', '/$kRepo/issues/new', {
              'title': '',
              'body':
                  '**¿Qué pasó o qué te gustaría?**\n\n\n---\n'
                  'Versión: build $kBuild · ${isAndroid ? 'Android' : (isWindows ? 'Windows' : 'Web')}\n\n'
                  '<details><summary>Registro técnico (últimas líneas)</summary>\n\n'
                  '```\n${_lastLog()}\n```\n</details>',
            }),
            mode: LaunchMode.externalApplication,
          ),
        ),
        const _Header('Integraciones'),
        const _ListenBrainzTile(),
        const _Header('Privacidad'),
        const ListTile(
          leading: Icon(Icons.shield_outlined),
          title: Text('Sin cuentas, sin anuncios, sin analíticas'),
          subtitle: Text(
            'Tu historial, favoritos y descargas se guardan solo en este dispositivo.',
          ),
        ),
        const _BlockedTile(),
        ListTile(
          leading: const Icon(Icons.policy_outlined),
          title: const Text('Política de privacidad'),
          subtitle: const Text('Qué se guarda y qué se envía'),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const _PrivacyPage())),
        ),
        const ListTile(
          leading: Icon(Icons.code),
          title: Text('Código abierto'),
          subtitle: Text('github.com/JISB2812/sonora'),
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
                    : 'Usá la conexión de este PC; el link cambia cada vez que se activa'),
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

/// Configuración de la clave de Gemini (Google AI Studio, gratis).
class AssistantSettings extends StatefulWidget {
  const AssistantSettings({super.key});

  @override
  State<AssistantSettings> createState() => _AssistantSettingsState();
}

class _AssistantSettingsState extends State<AssistantSettings> {
  late final _ctrl = TextEditingController(
    text: context.read<Settings>().geminiKey,
  );
  bool _show = false;

  static const _url = 'https://aistudio.google.com/apikey';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Header('Asistente IA'),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Escribí lo que querés escuchar ("rock para manejar de noche", '
            '"lo que escuchaba en 2010") y Gemini arma la lista con tus gustos.\n\n'
            'Necesitás una clave gratuita de Google AI Studio:\n'
            '1. Abre $_url e inicia sesión con tu cuenta de Google.\n'
            '2. Pulsá "Create API key" y copiala.\n'
            '3. Pégala aquí abajo.\n\n'
            'La clave se guarda solo en este dispositivo y se usa solo para hablar con Gemini.',
          ),
        ),
        ListTile(
          leading: const Icon(Icons.link),
          title: const Text('Copiar enlace de AI Studio'),
          subtitle: const Text(_url),
          onTap: () {
            Clipboard.setData(const ClipboardData(text: _url));
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('Enlace copiado')));
          },
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _ctrl,
            obscureText: !_show,
            decoration: InputDecoration(
              labelText: 'Clave de Gemini (API key)',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: 'Mostrar u ocultar',
                icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _show = !_show),
              ),
            ),
            onSubmitted: s.setGeminiKey,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              FilledButton(
                onPressed: () {
                  s.setGeminiKey(_ctrl.text);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Clave guardada')),
                  );
                },
                child: const Text('Guardar'),
              ),
              const SizedBox(width: 8),
              if (s.geminiKey.isNotEmpty)
                TextButton(
                  onPressed: () {
                    _ctrl.clear();
                    s.setGeminiKey('');
                  },
                  child: const Text('Borrar clave'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DiagPage extends StatelessWidget {
  const _DiagPage();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Registro técnico'),
      actions: [
        IconButton(
          tooltip: 'Copiar',
          icon: const Icon(Icons.copy),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: Diag.dump()));
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Registro copiado')));
          },
        ),
        IconButton(
          tooltip: 'Exportar todo (.jsonl)',
          icon: const Icon(Icons.save_alt),
          onPressed: () => _exportLog(context),
        ),
      ],
    ),
    body: ValueListenableBuilder<int>(
      valueListenable: Diag.changes,
      builder: (_, _, _) => Diag.lines.isEmpty
          ? const Center(child: Text('Sin eventos todavía'))
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              reverse: true,
              itemCount: Diag.lines.length,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: SelectableText(
                  Diag.lines[Diag.lines.length - 1 - i],
                  style: const TextStyle(
                    fontFamily: 'ShareTechMono',
                    fontSize: 12,
                  ),
                ),
              ),
            ),
    ),
  );
}

class _ListenBrainzTile extends StatelessWidget {
  const _ListenBrainzTile();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final on = s.listenBrainzToken.isNotEmpty;
    return ListTile(
      leading: const Icon(Icons.podcasts),
      title: const Text('ListenBrainz (historial de escuchas)'),
      subtitle: Text(
        on
            ? 'Conectado: se envía cada canción tras 30 s de escucha'
            : 'Opcional y gratis. Pegá tu token de listenbrainz.org/settings',
      ),
      trailing: on
          ? TextButton(
              onPressed: () => s.setListenBrainzToken(''),
              child: const Text('Desconectar'),
            )
          : null,
      onTap: () async {
        final ctrl = TextEditingController(text: s.listenBrainzToken);
        final token = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Token de ListenBrainz'),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Pegá tu token'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                child: const Text('Guardar'),
              ),
            ],
          ),
        );
        if (token == null || !context.mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        if (token.isEmpty) return s.setListenBrainzToken('');
        final user = await ListenBrainz.validate(token);
        if (user == null) {
          messenger.showSnackBar(
            const SnackBar(content: Text('Ese token no es válido. Revísalo.')),
          );
          return;
        }
        s.setListenBrainzToken(token);
        messenger.showSnackBar(SnackBar(content: Text('Conectado como $user')));
      },
    );
  }
}

class _FaqPage extends StatelessWidget {
  const _FaqPage();

  static const _faq = [
    (
      '¿Sonora es gratis?',
      'Sí. No tiene anuncios, cuentas ni suscripciones. La música viene de '
          'fuentes públicas como YouTube Music.',
    ),
    (
      '¿Cómo descargo música para escuchar sin internet?',
      'Tocá ⋮ en una canción y elegí "Descargar". Verás la etiqueta '
          '"Offline" y la encontrarás en Biblioteca › Descargas. '
          'Las que más escuchás se guardan solas con Wi-Fi (se cambia en '
          'Ajustes).',
    ),
    (
      'Una canción no carga, ¿qué hago?',
      'Sonora prueba otra fuente y otra versión sola. Si sigue fallando, '
          'abrí Ajustes › Actualizaciones y acerca de › Registro técnico, '
          'cópialo y envíalo.',
    ),
    (
      '¿Cómo personalizo el Inicio?',
      'Tocá el botón de controles deslizantes arriba a la derecha del Inicio: podés '
          'ordenar u ocultar secciones, cambiar el tamaño y elegir géneros.',
    ),
    (
      '¿Para qué sirven los perfiles?',
      'Cada persona de la familia tiene su historial, favoritos y listas. '
          'Tocá tu avatar en Inicio para cambiar rápido.',
    ),
    (
      '¿Cómo uso Sonora en la TV o en otro equipo?',
      'Instalá Sonora en ambos equipos en la misma Wi-Fi y usá '
          'Ajustes › Dispositivo y conexión para controlar uno desde el otro.',
    ),
    (
      '¿Puedo enviar la música a un Chromecast?',
      'Sí, sin instalar nada en la TV: tocá el botón de dispositivos del '
          'reproductor y elegí tu Chromecast o Google TV. El audio sale de este '
          'equipo, así que tiene que seguir encendido y en la misma Wi-Fi. El '
          'ecualizador y los efectos no se aplican allí.',
    ),
    (
      '¿Cómo se actualiza?',
      'En Android se actualiza sola cada 6 horas (o con "Buscar ahora"). '
          'En Windows, descarga la última versión desde GitHub.',
    ),
    (
      '¿Qué datos guarda Sonora?',
      'Todo queda en tu equipo. Solo se envían las búsquedas a las fuentes '
          'de música y, si lo activas, tus pedidos a Gemini o tus escuchas a '
          'ListenBrainz.',
    ),
    (
      '¿Cómo traduzco una letra?',
      'Con la clave de Gemini guardada (Ajustes › Asistente IA), abrí la '
          'letra y tocá "Traducir".',
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Preguntas frecuentes')),
    body: ListView(
      padding: const EdgeInsets.all(8),
      children: [
        for (final (q, a) in _faq)
          ExpansionTile(
            title: Text(q, style: const TextStyle(fontWeight: FontWeight.w600)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(a)],
          ),
      ],
    ),
  );
}

/// Últimas líneas del registro (ya sin URLs ni claves), para reportes.
String _lastLog() {
  final l = Diag.lines;
  final tail = l.sublist(l.length > 15 ? l.length - 15 : 0).join('\n');
  return tail.length > 1800 ? tail.substring(tail.length - 1800) : tail;
}

class _PrivacyPage extends StatelessWidget {
  const _PrivacyPage();

  static const _sections = [
    (
      'Qué se guarda (solo en tu equipo)',
      [
        'Perfiles, favoritos, historial, listas, búsquedas recientes, estadísticas y ajustes.',
        'Portadas y canciones descargadas, y un registro técnico para resolver fallos.',
        'La clave de Gemini y el token de ListenBrainz, cifrados por el sistema.',
        'La copia de seguridad solo si tú la guardas; nunca incluye tus claves.',
      ],
    ),
    (
      'Qué se envía y a quién',
      [
        'YouTube / YouTube Music: lo que buscas y lo que reproduces, para obtener el audio y las sugerencias.',
        'LRCLIB: título y artista, para buscar la letra.',
        'Radio Browser e iTunes: tus búsquedas de radios y podcasts.',
        'Gemini (Google): solo si pones tu clave; lo que le pides al asistente y título y artista para el ecualizador automático.',
        'ListenBrainz: solo si pones tu token; las canciones que escuchas.',
        'GitHub: se consulta si hay versiones nuevas. Los reportes se abren en tu navegador y tú decides si enviarlos.',
        'Otros equipos de tu Wi-Fi (Connect): solo los que tú permites.',
      ],
    ),
    (
      'Borrar tus datos',
      [
        'Ajustes › Perfiles › Borrar los datos del perfil, o desinstalar la app.',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Política de privacidad')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Sonora no tiene cuentas, anuncios ni analíticas. No hay un servidor '
          'de Sonora que reciba tus datos.',
        ),
        for (final (title, items) in _sections) ...[
          const SizedBox(height: 20),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final t in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(child: Text(t)),
                ],
              ),
            ),
        ],
      ],
    ),
  );
}

/// Lo que se pidió no recomendar (plan 2 · 01.55), con opción de volver.
class _BlockedTile extends StatelessWidget {
  const _BlockedTile();

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final n = lib.blockedItems.length;
    return ListTile(
      leading: const Icon(Icons.visibility_off_outlined),
      title: const Text('No recomendar'),
      subtitle: Text(
        n == 0
            ? 'Desde el menú de una canción podés ocultarla o a su artista'
            : '$n ${n == 1 ? 'elemento oculto' : 'elementos ocultos'} de radios y sugerencias',
      ),
      enabled: n > 0,
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => Consumer<Library>(
          builder: (ctx, lib, _) => ListView(
            shrinkWrap: true,
            children: [
              for (final b in lib.blockedItems)
                ListTile(
                  leading: Icon(
                    b.$1 == 'artist' ? Icons.person_off : Icons.music_off,
                  ),
                  title: Text(b.$3),
                  trailing: TextButton(
                    onPressed: () => lib.block(b.$1, b.$2, on: false),
                    child: const Text('Volver a mostrar'),
                  ),
                ),
              if (lib.blockedItems.isEmpty)
                const ListTile(title: Text('No hay nada oculto')),
            ],
          ),
        ),
      ),
    );
  }
}
