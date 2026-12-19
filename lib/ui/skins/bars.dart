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
      builder: (context, t) => CustomPaint(
        size: Size(double.infinity, height),
        painter: _BarsPainter(opts, playing ? t : 0, playing),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.o, this.t, this.playing);
  final SkinOpts o;
  final double t;
  final bool playing;

  @override
  void paint(Canvas c, Size s) {
    const n = 28;
    final w = s.width / n;
    final blocks = o.skin.id == 'pixel' || o.skin.id == 'retro80';
    for (var i = 0; i < n; i++) {
      final v = playing
          ? (0.25 +
                    0.75 *
                        ((math.sin(t * (3 + i % 5) + i * 1.3) +
                                math.sin(t * 1.7 + i * 0.4) +
                                2) /
                            4))
                .clamp(0.08, 1.0)
          : 0.08;
      final h = s.height * v;
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [o.color, o.color.withValues(alpha: 0.35)],
        ).createShader(Rect.fromLTWH(0, 0, s.width, s.height));
      if (blocks) {
        for (var y = 0.0; y < h; y += 6) {
          c.drawRect(
            Rect.fromLTWH(i * w + 1, s.height - y - 5, w - 2, 4),
            paint,
          );
        }
      } else {
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(i * w + w * 0.2, s.height - h, w * 0.6, h),
            Radius.circular(w * 0.3),
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.t != t || old.playing != playing;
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
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.78,
          children: [
            for (final k in PlayerSkin.all)
              SkinTile(
                k,
                SkinOpts(k, s.skinOpts[k.id]),
                selected: k.id == skin.id,
                onTap: () => s.setPlayerSkin(k.id),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(skin.name, style: Theme.of(context).textTheme.titleMedium),
        Text(skin.description),
        if (skin.id != 'original') ...[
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
          const Text('Movimiento'),
          const SizedBox(height: 6),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Quieto')),
              ButtonSegment(value: 1, label: Text('Suave')),
              ButtonSegment(value: 2, label: Text('Mucho')),
            ],
            selected: {o.motion},
            onSelectionChanged: (v) => s.setSkinOpt(skin.id, 'motion', v.first),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Barras que bailan con la música'),
            value: o.viz,
            onChanged: (v) => s.setSkinOpt(skin.id, 'viz', v),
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
                    CustomPaint(
                      painter: _BgPainter(
                        SkinOpts(skin, {
                          ...?context.read<Settings>().skinOpts[skin.id],
                        }),
                        12,
                      ),
                    ),
                  Center(
                    child: Icon(
                      skin.icon,
                      size: 30,
                      color: skin.light ? Colors.black87 : Colors.white,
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
