import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'kit/help.dart';

import 'package:provider/provider.dart';

import '../core/player_controller.dart';
import '../core/platform.dart';
import '../core/settings.dart';
import 'kit/breakpoints.dart';

/// Abre los controles de sonido como hoja inferior (desde el reproductor).
void showSoundSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.8,
    maxChildSize: 0.95,
    builder: (_, ctrl) => ListView(
      controller: ctrl,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: const [SoundControls(compact: true)],
    ),
  ),
);

/// Presets visibles como tarjetas (icono + nombre).
const _presetIcons = <String, IconData>{
  'Plano': Icons.horizontal_rule,
  'Hi-Fi claro': Icons.high_quality,
  'Graves+': Icons.speaker,
  'Graves extremos': Icons.surround_sound,
  'Agudos+': Icons.graphic_eq,
  'Voz': Icons.record_voice_over,
  'Podcast': Icons.mic,
  'Rock': Icons.electric_bolt,
  'Pop': Icons.star,
  'Reggaetón': Icons.local_fire_department,
  'Electrónica': Icons.blur_on,
  'Hip hop': Icons.headset_mic,
  'Acústico': Icons.music_note,
  'Jazz': Icons.nightlife,
  'Clásica': Icons.piano,
  'Auriculares': Icons.headphones,
  'Parlante de celular': Icons.smartphone,
};

/// Panel de sonido: simple arriba (automático, presets) y avanzado plegado.
class SoundControls extends StatelessWidget {
  const SoundControls({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final auto = s.eqPreset == 'Automático';
    final off = s.pureMode;

    void pick(String p) {
      s.setEq(p);
      if (p == 'Automático') context.read<PlayerController>().refreshAutoEq();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Sonido',
                style: text.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Helps.sound,
          ],
        ),
        const SizedBox(height: 12),
        if (!kIsWeb) ...[
          // 1. Sonido inteligente (lo principal, en grande).
          _Card(
            gradient: auto && !off,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_awesome, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sonido inteligente',
                            style: text.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            auto && !off
                                ? (s.autoLabel.isEmpty
                                      ? 'Se ajusta con la próxima canción'
                                      : 'Ajustado para: ${s.autoLabel}')
                                : 'Ajusta el ecualizador solo, según cada canción y dónde escuchas',
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: auto && !off,
                      onChanged: off
                          ? null
                          : (v) => pick(v ? 'Automático' : 'Hi-Fi claro'),
                    ),
                  ],
                ),
                if (auto && !off)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Afinar con IA (Gemini)'),
                    subtitle: Text(
                      s.geminiKey.isEmpty
                          ? 'Necesita tu clave en Ajustes › Asistente IA'
                          : 'Analiza cada canción y propone su curva',
                    ),
                    value: s.autoEqAi && s.geminiKey.isNotEmpty,
                    onChanged: s.geminiKey.isEmpty
                        ? null
                        : (v) {
                            s.setAutoEqAi(v);
                            context.read<PlayerController>().refreshAutoEq();
                          },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // 2. Dónde escuchas.
          const _Label('¿Dónde escuchas?'),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: 'auto',
                icon: Icon(Icons.sensors),
                label: Text('Auto'),
              ),
              ButtonSegment(
                value: 'headphones',
                icon: Icon(Icons.headphones),
                label: Text('Audífonos'),
              ),
              ButtonSegment(
                value: 'speaker',
                icon: Icon(Icons.smartphone),
                label: Text('Parlante'),
              ),
              ButtonSegment(
                value: 'tv',
                icon: Icon(Icons.tv),
                label: Text('TV'),
              ),
            ],
            selected: {s.output},
            onSelectionChanged: (v) {
              s.setOutput(v.first);
              context.read<PlayerController>().refreshAutoEq();
            },
          ),
          const SizedBox(height: 16),
          // 3. Estilos (presets) como tarjetas.
          _Label(auto ? 'O elegí un estilo' : 'Estilo de sonido'),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: Breakpoints.ofContext(context) == WindowSize.compact
                ? 3
                : 6,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.25,
            children: [
              for (final e in _presetIcons.entries)
                _PresetTile(
                  icon: e.value,
                  label: e.key,
                  selected: s.eqPreset == e.key && !off,
                  onTap: off ? null : () => pick(e.key),
                ),
            ],
          ),
          // Qué hace el estilo elegido, en palabras simples (plan 2 · 11.32).
          if (presetHelp[s.eqPreset] != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                presetHelp[s.eqPreset]!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 16),
          // 4. Efectos rápidos.
          _Card(
            child: Column(
              children: [
                _Toggle(
                  icon: Icons.auto_fix_high,
                  title: 'Realce',
                  subtitle: 'Más cuerpo y brillo a volumen bajo',
                  value: s.enhance,
                  onChanged: off ? null : s.setEnhance,
                ),
                _Toggle(
                  icon: Icons.nightlight_outlined,
                  title: 'Modo noche',
                  subtitle: 'Voces al frente, sin golpes fuertes',
                  value: s.nightMode,
                  onChanged: off ? null : s.setNightMode,
                ),
                _Toggle(
                  icon: Icons.graphic_eq,
                  title: 'Volumen uniforme',
                  subtitle: 'Todas las canciones suenan igual de fuerte',
                  value: s.normalize,
                  onChanged: off ? null : s.setNormalize,
                ),
                _Toggle(
                  icon: Icons.diamond_outlined,
                  title: 'Modo puro',
                  subtitle: 'Audio original, sin ningún ajuste',
                  value: s.pureMode,
                  onChanged: s.setPureMode,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Fundido entre canciones.
          _Card(
            child: Row(
              children: [
                const Icon(Icons.swap_horiz),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.crossfadeSec == 0
                            ? 'Fundido entre canciones: apagado'
                            : 'Fundido entre canciones: ${s.crossfadeSec.toStringAsFixed(0)} s',
                      ),
                      Slider(
                        value: s.crossfadeSec,
                        max: 12,
                        divisions: 12,
                        label: '${s.crossfadeSec.toStringAsFixed(0)} s',
                        onChanged: s.setCrossfade,
                      ),
                      Text(
                        s.crossfadeSec > 0
                            ? 'La canción que termina baja mientras la nueva sube.'
                            : 'Con 0 s cambian de golpe.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Sin silencio entre canciones'),
                        subtitle: const Text(
                          'Prepara la siguiente mientras termina la actual.',
                        ),
                        value: s.gapless,
                        onChanged: s.setGapless,
                      ),
                      if (s.crossfadeSec > 0)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Fundido según la canción'),
                          subtitle: const Text(
                            'Sin fundido dentro del mismo disco, y más corto '
                            'entre estilos distintos.',
                          ),
                          value: s.smartFade,
                          onChanged: s.setSmartFade,
                        ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Saltar el silencio del final'),
                        subtitle: const Text(
                          'Si una canción termina con más de 4 segundos en '
                          'silencio, pasa a la siguiente.',
                        ),
                        value: s.skipSilence,
                        onChanged: s.setSkipSilence,
                      ),
                      if (s.normalize)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Volumen parejo por disco'),
                          subtitle: const Text(
                            'En un disco entero se respeta la diferencia entre '
                            'las canciones suaves y las fuertes.',
                          ),
                          value: s.albumGain,
                          onChanged: s.setAlbumGain,
                        ),
                      if (isAndroid)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Motor ExoPlayer (beta)'),
                          subtitle: Text(
                            s.audioEngine == 'exo'
                                ? 'Usa el reproductor de Android, con más audio '
                                      'por adelantado. Si no puede con una '
                                      'canción, sigue el motor de siempre.'
                                : s.engineLearned == 'exo'
                                ? 'En este equipo anduvo mejor: Sonora ya lo usa '
                                      'sola. El de siempre queda de respaldo.'
                                : 'Probalo si las canciones se cortan. Sonora ya '
                                      'lo usa sola cuando el motor de siempre no '
                                      'puede con una canción.',
                          ),
                          value: s.audioEngine == 'exo',
                          onChanged: (v) => s.setAudioEngine(v ? 'exo' : 'mpv'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // 5. Volumen extra.
          _Card(
            child: Row(
              children: [
                const Icon(Icons.volume_up),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Volumen extra  +${s.boostDb.toStringAsFixed(0)} dB',
                      ),
                      Slider(
                        value: s.boostDb,
                        max: 6,
                        divisions: 6,
                        label: '+${s.boostDb.toStringAsFixed(0)} dB',
                        onChanged: off ? null : s.setBoost,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        // 6. Calidad.
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Calidad de streaming'),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<AudioQuality>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: AudioQuality.high,
                      label: Text('Alta'),
                    ),
                    ButtonSegment(
                      value: AudioQuality.normal,
                      label: Text('Normal'),
                    ),
                    ButtonSegment(
                      value: AudioQuality.low,
                      label: Text('Ahorro'),
                    ),
                  ],
                  selected: {s.quality},
                  onSelectionChanged: (v) => s.setQuality(v.first),
                ),
              ),
              const SizedBox(height: 4),
              Text(s.quality.label, style: text.bodySmall),
            ],
          ),
        ),
        if (!kIsWeb) ...[
          const SizedBox(height: 8),
          // 7. Avanzado (plegado).
          _Card(
            padding: EdgeInsets.zero,
            child: ExpansionTile(
              shape: const Border(),
              leading: const Icon(Icons.tune),
              title: const Text('Ajuste fino (10 bandas)'),
              subtitle: Text(
                auto
                    ? 'Muestra la curva automática; si movés una banda pasa a Personalizado'
                    : s.eqPreset,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                  child: SizedBox(
                    height: 210,
                    child: Row(
                      children: [
                        for (final (i, g) in s.eqGains.indexed)
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  '${g > 0 ? '+' : ''}${g.toStringAsFixed(0)}',
                                  style: text.labelSmall,
                                ),
                                Expanded(
                                  child: RotatedBox(
                                    quarterTurns: 3,
                                    child: SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 10,
                                        thumbShape: const RoundSliderThumbShape(
                                          enabledThumbRadius: 9,
                                        ),
                                        overlayShape:
                                            SliderComponentShape.noOverlay,
                                        activeTrackColor: scheme.primary,
                                      ),
                                      child: Slider(
                                        value: g.clamp(-12, 12),
                                        min: -12,
                                        max: 12,
                                        divisions: 24,
                                        onChanged: off
                                            ? null
                                            : (v) => s.setCustomBand(i, v),
                                      ),
                                    ),
                                  ),
                                ),
                                Text(
                                  eqBands[i] >= 1000
                                      ? '${eqBands[i] ~/ 1000}k'
                                      : '${eqBands[i]}',
                                  style: text.labelSmall,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Graves', style: text.bodySmall),
                      Text('Medios', style: text.bodySmall),
                      Text('Agudos', style: text.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _Card(
            padding: EdgeInsets.zero,
            child: ExpansionTile(
              shape: const Border(),
              leading: const Icon(Icons.speed),
              title: const Text('Velocidad y tono'),
              subtitle: Text(
                '${s.speed.toStringAsFixed(2)}x · ${s.pitch > 0 ? '+' : ''}${s.pitch.toStringAsFixed(0)} semitonos',
              ),
              children: [
                ListTile(
                  title: Text('Velocidad ${s.speed.toStringAsFixed(2)}x'),
                  trailing: s.speed == 1
                      ? null
                      : TextButton(
                          onPressed: () => s.setSpeed(1),
                          child: const Text('Normal'),
                        ),
                ),
                Slider(
                  value: s.speed,
                  min: 0.5,
                  max: 2,
                  divisions: 30,
                  label: '${s.speed.toStringAsFixed(2)}x',
                  onChanged: off
                      ? null
                      : (v) => s.setSpeed(double.parse(v.toStringAsFixed(2))),
                ),
                ListTile(
                  title: Text(
                    'Tono ${s.pitch > 0 ? '+' : ''}${s.pitch.toStringAsFixed(0)} (karaoke, instrumentos)',
                  ),
                  trailing: s.pitch == 0
                      ? null
                      : TextButton(
                          onPressed: () => s.setPitch(0),
                          child: const Text('Normal'),
                        ),
                ),
                Slider(
                  value: s.pitch,
                  min: -6,
                  max: 6,
                  divisions: 12,
                  label: s.pitch.toStringAsFixed(0),
                  onChanged: off ? null : s.setPitch,
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8, left: 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({
    required this.child,
    this.gradient = false,
    this.padding = const EdgeInsets.all(14),
  });
  final Widget child;
  final bool gradient;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: padding,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        gradient: gradient
            ? LinearGradient(
                colors: [
                  scheme.primary.withValues(alpha: 0.45),
                  scheme.tertiary.withValues(alpha: 0.30),
                ],
              )
            : null,
        borderRadius: BorderRadius.circular(18),
      ),
      child: child,
    );
  }
}

/// Qué hace cada estilo de sonido, sin tecnicismos.
const presetHelp = <String, String>{
  'Automático': 'Sonora elige según lo que suena y cómo lo escuchás.',
  'Plano': 'Tal como viene la grabación, sin cambios.',
  'Hi-Fi claro': 'Un poco más de detalle y brillo, sin exagerar.',
  'Graves+': 'Más bajo y bombo, para sentir el ritmo.',
  'Graves extremos': 'Mucho bajo. Ideal con auriculares o parlantes grandes.',
  'Agudos+': 'Platillos y voces más brillantes.',
  'Voz': 'Las voces adelante; ideal para cantar o escuchar letras.',
  'Podcast': 'Voces claras y sin retumbe, para charlas.',
  'Rock': 'Guitarras con fuerza y batería presente.',
  'Pop': 'Voces y medios cálidos, sonido de radio.',
  'Reggaetón': 'Bajo potente y percusión marcada.',
  'Electrónica': 'Bajos profundos y agudos brillantes.',
  'Hip hop': 'Bajo grueso y voces al frente.',
  'Acústico': 'Natural y cálido, para guitarras y piano.',
  'Jazz': 'Abierto y suave, con aire.',
  'Clásica': 'Amplio, para orquestas.',
  'Auriculares': 'Compensa auriculares comunes: más cuerpo y claridad.',
  'Parlante de celular': 'Saca el retumbe que el parlante chico no puede dar.',
  'Personalizado': 'Tus ajustes, en el ecualizador de abajo.',
};

class _PresetTile extends StatelessWidget {
  const _PresetTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tile = Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: selected ? scheme.onPrimaryContainer : scheme.primary,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  color: selected ? scheme.onPrimaryContainer : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final help = presetHelp[label];
    return help == null ? tile : Tooltip(message: help, child: tile);
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    secondary: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    value: value,
    onChanged: onChanged,
  );
}
