import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/connect_service.dart';
import '../core/downloads.dart';
import '../core/library.dart';
import '../core/platform.dart';
import '../core/settings.dart';
import '../core/updater.dart';
import '../core/web_share.dart';
import 'downloads_page.dart' show fmtBytes;
import 'profiles_page.dart' show askName;

/// Ajustes agrupados por categorías; cada una abre su propia página.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final p = lib.current;
    final cats = <(IconData, String, String, Widget)>[
      (
        Icons.palette_outlined,
        'Personalización',
        'Tema, color, negro puro, color dinámico, letras',
        const _AppearanceSection(),
      ),
      (
        Icons.tune,
        'Reproducción y sonido',
        'Ecualizador, volumen extra, nivelación, modo noche',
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
        'Pídele música con tus palabras (Gemini de Google)',
        const AssistantSettings(),
      ),
      (
        Icons.devices_other,
        'Dispositivo y conexión',
        'Nombre, conectar con otros equipos${isWindows ? ', compartir por link' : ''}',
        const _DeviceSection(),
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
        Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Color(p?.color ?? 0xFF888888),
              child: Text(
                p?.name.characters.first.toUpperCase() ?? '?',
                style: const TextStyle(color: Colors.white),
              ),
            ),
            title: Text(p?.name ?? ''),
            subtitle: Text(
              '${lib.totalPlays} reproducciones · ${lib.favorites.length} favoritas',
            ),
            trailing: FilledButton.tonal(
              onPressed: lib.signOut,
              child: const Text('Cambiar perfil'),
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (final (i, (icon, title, sub, page)) in cats.indexed)
          ListTile(
            autofocus: i == 0,
            leading: CircleAvatar(
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Icon(
                icon,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
            title: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(sub),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => Scaffold(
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
    );
  }
}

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

class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    const themes = [
      (ThemeMode.dark, 'Oscuro'),
      (ThemeMode.light, 'Claro'),
      (ThemeMode.system, 'Según el sistema'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Header('Estilo'),
        SizedBox(
          height: 128,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final st in AppStyle.values)
                _StyleCard(
                  style: st,
                  selected: s.style == st,
                  onTap: () => s.setStyle(st),
                ),
            ],
          ),
        ),
        const _Header('Tema'),
        ListTile(
          leading: const Icon(Icons.dark_mode_outlined),
          title: const Text('Modo'),
          subtitle: Text(themes.firstWhere((t) => t.$1 == s.themeMode).$2),
          onTap: () async {
            final m = await _pick(context, 'Tema', themes, s.themeMode);
            if (m != null) s.setTheme(m);
          },
        ),
        SwitchListTile(
          secondary: const Icon(Icons.contrast),
          title: const Text('Negro puro (AMOLED)'),
          subtitle: const Text(
            'Ahorra batería en pantallas OLED y se ve mejor en la TV',
          ),
          value: s.pureBlack,
          onChanged: s.setPureBlack,
        ),
        const _Header('Color de acento'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final c in accentChoices)
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => s.setAccent(c),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Theme.of(context).colorScheme.onSurface,
                        width: s.accent == c ? 3 : 0,
                      ),
                    ),
                    child: s.accent == c
                        ? const Icon(Icons.check, color: Colors.black, size: 20)
                        : null,
                  ),
                ),
            ],
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.auto_awesome),
          title: const Text('Color dinámico en el reproductor'),
          subtitle: const Text('El fondo toma el color de la carátula'),
          value: s.dynamicColor,
          onChanged: s.setDynamicColor,
        ),
        const _Header('Letras'),
        SwitchListTile(
          secondary: const Icon(Icons.lyrics_outlined),
          title: const Text('Mostrar letra al abrir el reproductor'),
          subtitle: const Text('Letras sincronizadas de LRCLIB'),
          value: s.showLyrics,
          onChanged: s.setShowLyrics,
        ),
        const _Header('Tus géneros (para Inicio)'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in genreChoices)
                FilterChip(
                  label: Text(g),
                  selected: s.genres.contains(g),
                  onSelected: (v) => s.setGenres(
                    v ? [...s.genres, g] : (s.genres.toList()..remove(g)),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SoundSection extends StatelessWidget {
  const _SoundSection();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    if (kIsWeb)
      return const ListTile(title: Text('No disponible en la versión web'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.diamond_outlined),
          title: const Text('Modo puro'),
          subtitle: const Text(
            'Audio original sin ecualizador ni efectos (ignora todo lo de abajo)',
          ),
          value: s.pureMode,
          onChanged: s.setPureMode,
        ),
        const _Header('Volumen extra'),
        ListTile(
          leading: const Icon(Icons.volume_up),
          title: Text('Preamplificador: +${s.boostDb.toStringAsFixed(0)} dB'),
          subtitle: const Text(
            'Sube el volumen por encima del máximo. Un limitador evita la distorsión (sin "clipping").',
          ),
        ),
        Slider(
          value: s.boostDb,
          max: 12,
          divisions: 12,
          label: '+${s.boostDb.toStringAsFixed(0)} dB',
          onChanged: s.setBoost,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.graphic_eq),
          title: const Text('Nivelar volumen'),
          subtitle: const Text(
            'Todas las canciones suenan a un volumen parecido',
          ),
          value: s.normalize,
          onChanged: s.setNormalize,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.nightlight_outlined),
          title: const Text('Modo noche'),
          subtitle: const Text(
            'Comprime la dinámica: voces claras sin golpes fuertes',
          ),
          value: s.nightMode,
          onChanged: s.setNightMode,
        ),
        const _Header('Velocidad y tono'),
        ListTile(
          leading: const Icon(Icons.speed),
          title: Text('Velocidad: ${s.speed.toStringAsFixed(2)}x'),
          subtitle: const Text('Mantiene el tono original'),
          trailing: s.speed == 1
              ? null
              : TextButton(
                  onPressed: () => s.setSpeed(1),
                  child: const Text('Restablecer'),
                ),
        ),
        Slider(
          value: s.speed,
          min: 0.5,
          max: 2,
          divisions: 30,
          label: '${s.speed.toStringAsFixed(2)}x',
          onChanged: (v) => s.setSpeed(double.parse(v.toStringAsFixed(2))),
        ),
        ListTile(
          leading: const Icon(Icons.piano),
          title: Text(
            'Tono: ${s.pitch > 0 ? '+' : ''}${s.pitch.toStringAsFixed(0)} semitonos',
          ),
          subtitle: const Text('Para karaoke o practicar un instrumento'),
          trailing: s.pitch == 0
              ? null
              : TextButton(
                  onPressed: () => s.setPitch(0),
                  child: const Text('Restablecer'),
                ),
        ),
        Slider(
          value: s.pitch,
          min: -6,
          max: 6,
          divisions: 12,
          label: s.pitch.toStringAsFixed(0),
          onChanged: s.setPitch,
        ),
        const _Header('Espacialidad'),
        ListTile(
          leading: const Icon(Icons.surround_sound_outlined),
          title: Text('Escenario estéreo: ${(s.width * 100).round()}%'),
          subtitle: const Text('Ensancha la imagen estéreo (más "sala")'),
        ),
        Slider(
          value: s.width,
          divisions: 10,
          label: '${(s.width * 100).round()}%',
          onChanged: s.setWidth,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.headphones),
          title: const Text('Crossfeed para auriculares'),
          subtitle: const Text(
            'Mezcla suave entre canales: menos fatiga, sonido más natural',
          ),
          value: s.crossfeed,
          onChanged: s.setCrossfeed,
        ),
        const _Header('Ecualizador'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in eqPresets.keys)
                ChoiceChip(
                  label: Text(k),
                  selected: s.eqPreset == k,
                  onSelected: (_) => s.setEq(k),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, g) in eqPresets[s.eqPreset]!.indexed)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          width: 18,
                          height: 50 + g * 6,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          eqBands[i] >= 1000
                              ? '${eqBands[i] ~/ 1000}k'
                              : '${eqBands[i]}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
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
        const _Header('Conexión entre dispositivos'),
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
            c.visibleDevices.isEmpty
                ? 'Ninguno. Abre Sonora en otro equipo de la misma red.'
                : c.visibleDevices.map((d) => d.name).join(', '),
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
              p == lib.current ? 'Perfil actual' : 'Toca para cambiar el color',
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
      ],
    );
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
        const _Header('Privacidad'),
        const ListTile(
          leading: Icon(Icons.shield_outlined),
          title: Text('Sin cuentas, sin anuncios, sin analíticas'),
          subtitle: Text(
            'Tu historial, favoritos y descargas se guardan solo en este dispositivo.',
          ),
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

class _StyleCard extends StatelessWidget {
  const _StyleCard({
    required this.style,
    required this.selected,
    required this.onTap,
  });
  final AppStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, colors) = switch (style) {
      AppStyle.clasico => (
        const Color(0xFF121214),
        Colors.white,
        [const Color(0xFF2A2A2E), const Color(0xFF121214)],
      ),
      AppStyle.neon => (
        const Color(0xFF140B2E),
        Colors.white,
        [const Color(0xFF7B2FF7), const Color(0xFFF107A3)],
      ),
      AppStyle.minimal => (
        const Color(0xFFF7F7F9),
        Colors.black87,
        [Colors.white, const Color(0xFFE9E9EE)],
      ),
    };
    return Padding(
      padding: const EdgeInsets.all(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 150,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bg,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              width: selected ? 3 : 1,
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : Colors.white24,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.music_note, color: fg),
              const Spacer(),
              Text(
                style.label,
                style: TextStyle(color: fg, fontWeight: FontWeight.bold),
              ),
              if (selected)
                Text('Activo', style: TextStyle(color: fg.withValues(alpha: 0.7))),
            ],
          ),
        ),
      ),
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
            'Escribe lo que quieres escuchar ("rock para manejar de noche", '
            '"lo que escuchaba en 2010") y Gemini arma la lista con tus gustos.\n\n'
            'Necesitas una clave gratuita de Google AI Studio:\n'
            '1. Abre $_url e inicia sesión con tu cuenta de Google.\n'
            '2. Pulsa "Create API key" y cópiala.\n'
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
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Enlace copiado')));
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
