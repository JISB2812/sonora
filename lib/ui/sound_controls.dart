import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/settings.dart';

/// Abre los controles de sonido como hoja inferior (desde el reproductor).
void showSoundSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.75,
    maxChildSize: 0.95,
    builder: (_, ctrl) => ListView(
      controller: ctrl,
      children: const [SoundControls(compact: true)],
    ),
  ),
);

/// Calidad, ecualizador y efectos. Se usa en Ajustes y en el reproductor.
class SoundControls extends StatelessWidget {
  const SoundControls({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _H('Calidad de streaming'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedButton<AudioQuality>(
            segments: const [
              ButtonSegment(value: AudioQuality.high, label: Text('Alta')),
              ButtonSegment(value: AudioQuality.normal, label: Text('Normal')),
              ButtonSegment(value: AudioQuality.low, label: Text('Ahorro')),
            ],
            selected: {s.quality},
            onSelectionChanged: (v) => s.setQuality(v.first),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Text(
            '${s.quality.label}. Se aplica desde la próxima canción.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        if (!kIsWeb) ...[
          SwitchListTile(
            secondary: const Icon(Icons.diamond_outlined),
            title: const Text('Modo puro'),
            subtitle: const Text('Audio original, sin ecualizador ni efectos'),
            value: s.pureMode,
            onChanged: s.setPureMode,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.auto_fix_high),
            title: const Text('Realce de sonido'),
            subtitle: const Text(
              'Más cuerpo en graves y brillo en agudos, ideal a volumen bajo',
            ),
            value: s.enhance,
            onChanged: s.pureMode ? null : s.setEnhance,
          ),
          const _H('Ecualizador'),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final k in eqPresets.keys)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(k),
                      selected: s.eqPreset == k,
                      onSelected: s.pureMode ? null : (_) => s.setEq(k),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: SizedBox(
              height: 190,
              child: Row(
                children: [
                  for (final (i, g) in s.eqGains.indexed)
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            '${g > 0 ? '+' : ''}${g.toStringAsFixed(0)}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          Expanded(
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 6,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 7,
                                  ),
                                  overlayShape: SliderComponentShape.noOverlay,
                                  activeTrackColor: scheme.primary,
                                ),
                                child: Slider(
                                  value: g.clamp(-12, 12),
                                  min: -12,
                                  max: 12,
                                  divisions: 24,
                                  onChanged: s.pureMode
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
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              'Mueve cualquier banda para crear tu ecualización personalizada.',
            ),
          ),
          const _H('Volumen extra'),
          ListTile(
            leading: const Icon(Icons.volume_up),
            title: Text('Preamplificador: +${s.boostDb.toStringAsFixed(0)} dB'),
            subtitle: const Text(
              'Sube el volumen por encima del máximo (hasta +6 dB). Si notas distorsión, bájalo un punto.',
            ),
          ),
          Slider(
            value: s.boostDb,
            max: 6,
            divisions: 6,
            label: '+${s.boostDb.toStringAsFixed(0)} dB',
            onChanged: s.pureMode ? null : s.setBoost,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.nightlight_outlined),
            title: const Text('Modo noche'),
            subtitle: const Text(
              'Menos graves retumbantes y agudos punzantes, voces al frente',
            ),
            value: s.nightMode,
            onChanged: s.pureMode ? null : s.setNightMode,
          ),
          const _H('Velocidad y tono'),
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
            onChanged: s.pureMode
                ? null
                : (v) => s.setSpeed(double.parse(v.toStringAsFixed(2))),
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
            onChanged: s.pureMode ? null : s.setPitch,
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}

class _H extends StatelessWidget {
  const _H(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}
