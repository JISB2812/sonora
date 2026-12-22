part of '../player_skins.dart';

// Barras que bailan y otros adornos.
/// Barras que bailan con la música (simuladas: el audio no se analiza).
class SkinBars extends StatelessWidget {
  const SkinBars(this.opts, {super.key, this.height = 36});
  final SkinOpts opts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final playing = context.select<PlayerController, bool>((p) => p.playing);
    return SkinClock(
      speed: _speed(opts) == 0 ? 0 : 1,
      fps: _fps(opts),
      builder: (context, t) => CustomPaint(
        size: Size(double.infinity, height),
        painter: _VizPainter(
          opts,
          Theme.of(context).colorScheme,
          playing ? t : 0,
          playing,
        ),
      ),
    );
  }
}

/// Galería para elegir el estilo del reproductor y personalizarlo.
Future<void> showSkinSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (ctx) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.8,
    maxChildSize: 0.95,
    builder: (ctx, scroll) => ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Text(
          'Estilo de la app y del reproductor',
          style: Theme.of(ctx).textTheme.titleLarge,
        ),
        const SkinPicker(),
      ],
    ),
  ),
);

/// Galería de estilos con sus opciones (color, variante, movimiento).
/// Se usa en Ajustes › Personalización y en el reproductor.
class SkinPicker extends StatelessWidget {
  const SkinPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final o = SkinOpts.of(s);
    final skin = o.skin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            'Diseño del reproductor',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(
              value: 'clasico',
              icon: Icon(Icons.crop_square),
              label: Text('Clásico'),
            ),
            ButtonSegment(
              value: 'disco',
              icon: Icon(Icons.album),
              label: Text('Disco'),
            ),
            ButtonSegment(
              value: 'letra',
              icon: Icon(Icons.lyrics_outlined),
              label: Text('Letra'),
            ),
          ],
          selected: {s.playerLayout},
          onSelectionChanged: (v) => s.setPlayerLayout(v.first),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.format_paint_outlined),
          title: const Text('Usar el estilo en toda la app'),
          subtitle: const Text('No solo en la pantalla de reproducción'),
          value: s.appSkin,
          onChanged: s.setAppSkin,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.blur_on),
          title: const Text('Modo inmersivo'),
          subtitle: const Text(
            'Fondo en movimiento con los colores de la portada',
          ),
          value: s.immersive,
          onChanged: s.setImmersive,
        ),
        const SizedBox(height: 4),
        // Lo que se puede ajustar del estilo elegido va antes de la galería,
        // que es larga.
        if (skin.id == 'original')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(skin.icon),
            title: Text(skin.name),
            subtitle: Text(skin.description),
          )
        else
          ExpansionTile(
            key: const ValueKey('personalizar'),
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            leading: Icon(skin.icon),
            title: Text('Personalizar ${skin.name}'),
            subtitle: Text(skin.description),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              const Text('Color'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 10,
                children: [
                  for (final c in skin.colors)
                    GestureDetector(
                      onTap: () => s.setSkinOpt(skin.id, 'color', c.toARGB32()),
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: c,
                        child: o.color == c
                            ? Icon(
                                Icons.check,
                                color: c.computeLuminance() > 0.5
                                    ? Colors.black
                                    : Colors.white,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
              if (skin.variants.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(skin.variantLabel),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var i = 0; i < skin.variants.length; i++)
                      ChoiceChip(
                        label: Text(skin.variants[i]),
                        selected: o.variant == i,
                        onSelected: (_) => s.setSkinOpt(skin.id, 'variant', i),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              const Text('Objeto central'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('El del estilo'),
                    selected: o.ownCore == null,
                    onSelected: (_) => s.setSkinOpt(skin.id, 'core', null),
                  ),
                  for (final k in SkinCore.selectable)
                    if (k != skin.fx.core)
                      ChoiceChip(
                        label: Text(k.label),
                        selected: o.ownCore == k,
                        onSelected: (_) =>
                            s.setSkinOpt(skin.id, 'core', k.name),
                      ),
                ],
              ),
              const SizedBox(height: 12),
              const Text('Movimiento'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  for (final (i, label) in const [
                    (0, 'Quieto'),
                    (1, 'Suave'),
                    (2, 'Mucho'),
                    (3, 'Cuadro a cuadro'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: o.motion == i,
                      onSelected: (_) => s.setSkinOpt(skin.id, 'motion', i),
                    ),
                ],
              ),
              if (skin.fx.amountLabel != null) ...[
                const SizedBox(height: 12),
                Text(skin.fx.amountLabel!),
                Slider(
                  value: o.amount,
                  max: 2,
                  divisions: 8,
                  label: switch (o.amount) {
                    0 => 'Nada',
                    < 1 => 'Poco',
                    1 => 'Normal',
                    _ => 'Mucho',
                  },
                  onChanged: (v) => s.setSkinOpt(skin.id, 'amount', v),
                ),
              ],
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.equalizer),
                title: Text('Sonido sugerido: ${skin.fx.eq}'),
                subtitle: const Text('Ecualizador que combina con este estilo'),
                trailing: s.eqPreset == skin.fx.eq
                    ? const Icon(Icons.check, semanticLabel: 'En uso')
                    : TextButton(
                        onPressed: () => s.setEq(skin.fx.eq),
                        child: const Text('Usar'),
                      ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Barras que bailan con la música'),
                value: o.viz,
                onChanged: (v) => s.setSkinOpt(skin.id, 'viz', v),
              ),
            ],
          ),
        for (final e in PlayerSkin.families.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Semantics(
              header: true,
              child: Text(e.key, style: Theme.of(context).textTheme.titleSmall),
            ),
          ),
          GridView.extent(
            maxCrossAxisExtent: 150,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.78,
            children: [
              for (final k in e.value)
                SkinTile(
                  k,
                  SkinOpts(k, s.skinOpts[k.id]),
                  selected: k.id == skin.id,
                  onTap: () => s.setPlayerSkin(k.id),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class SkinTile extends StatelessWidget {
  const SkinTile(
    this.skin,
    this.opts, {
    required this.selected,
    required this.onTap,
    super.key,
  });
  final PlayerSkin skin;
  final SkinOpts opts;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Column(
        children: [
          Expanded(
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                  width: selected ? 3 : 1,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (skin.id == 'original')
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [scheme.primary, Colors.black],
                        ),
                      ),
                    )
                  else
                    CustomPaint(painter: _BgPainter(opts, 12)),
                  Center(
                    child: Icon(
                      skin.icon,
                      size: 30,
                      color: opts.light ? Colors.black87 : Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            skin.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: selected ? FontWeight.bold : null),
          ),
        ],
      ),
    );
  }
}
