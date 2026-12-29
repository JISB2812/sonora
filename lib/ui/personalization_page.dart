import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/device_form.dart';
import '../core/library.dart';
import '../core/settings.dart';
import 'kit/tokens.dart';
import 'kit/tv_focus.dart';
import 'kit/undo.dart';
import 'player_skins.dart';

/// Ajustes › Personalización: elegir un estilo, ajustarlo y decidir cómo se
/// usa en la app, siempre con la vista previa a la vista.
class PersonalizationPage extends StatelessWidget {
  const PersonalizationPage({super.key});

  @override
  Widget build(BuildContext context) => DpadNavigator(
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Personalización'),
        // Sin tinte al bajar: la vista previa queda pegada a la barra.
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: const SafeArea(top: false, child: SkinPicker(full: true)),
    ),
  );
}

enum _Tab { estilos, ajustar, general }

/// Vista previa fija, galería de estilos y opciones. Se usa en Ajustes y,
/// como hoja, en el reproductor.
class SkinPicker extends StatefulWidget {
  const SkinPicker({super.key, this.controller, this.full = false});

  /// Desplazamiento de la hoja que la contiene.
  final ScrollController? controller;

  /// Suma los ajustes que no son del reproductor (letra, géneros…).
  final bool full;

  @override
  State<SkinPicker> createState() => _SkinPickerState();
}

class _SkinPickerState extends State<SkinPicker> {
  static const _mine = 'Míos';
  final _own = ScrollController();
  ScrollController get _scroll => widget.controller ?? _own;
  _Tab _tab = _Tab.estilos;
  String? _family;

  /// Fila del estilo elegido y alto de cada fila de la galería.
  (int, double)? _grid;

  @override
  void initState() {
    super.initState();
    // En pantalla ancha la galería abre donde está el estilo elegido.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final g = _grid;
      if (!mounted || g == null || _collapse > 0 || !_scroll.hasClients) return;
      if (g.$1 > 0) {
        _scroll.jumpTo(math.min(g.$1 * g.$2, _scroll.position.maxScrollExtent));
      }
    });
  }

  /// Cuánto se puede achicar la vista previa antes de quedar fija.
  double _collapse = 0;

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  void _open(_Tab t) {
    if (t == _tab) return;
    setState(() => _tab = t);
    // Cada parte empieza desde arriba, sin volver a agrandar la vista previa.
    if (_scroll.hasClients && _scroll.offset > _collapse) {
      _scroll.jumpTo(_collapse);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Pantalla ancha: teléfono de muestra a la izquierda, siempre a la vista.
      if (box.maxWidth >= 760) {
        _collapse = 0;
        final frameH = box.maxHeight.isFinite ? box.maxHeight : 700.0;
        final w = (frameH * 0.46).clamp(230.0, 340.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: w + 48,
              child: _PhonePane(tab: _tab, width: w),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 24, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: _TabBar(_tab, _open),
                      ),
                    ),
                  ),
                  Expanded(child: _scrollView(context, const [], 8, 24)),
                ],
              ),
            ),
          ],
        );
      }
      final text = MediaQuery.textScalerOf(context);
      final caption = 18 + text.scale(20) * 1.3 + text.scale(14) * 1.35 * 2;
      final tabs = math.max(48.0, text.scale(14) + 28) + 16;
      const small = SkinPreview.minHeight;
      final big = box.maxHeight >= 640 ? SkinPreview.maxHeight : small;
      _collapse = big + caption - small;
      return _scrollView(
        context,
        [
          SliverPersistentHeader(
            pinned: true,
            delegate: _PreviewHeader(
              tab: _tab,
              onTab: _open,
              min: 8 + small + tabs,
              max: 8 + big + caption + tabs,
              caption: caption,
              tabs: tabs,
              color: widget.controller == null
                  ? Theme.of(context).scaffoldBackgroundColor
                  : Theme.of(context).bottomSheetTheme.backgroundColor ??
                        Theme.of(context).colorScheme.surfaceContainerLow,
            ),
          ),
        ],
        16,
        16,
      );
    },
  );

  Widget _scrollView(
    BuildContext context,
    List<Widget> header,
    double left,
    double right,
  ) => CustomScrollView(
    controller: _scroll,
    slivers: [
      ...header,
      ...switch (_tab) {
        _Tab.estilos => _gallery(context, left, right),
        _Tab.ajustar => [
          _Groups(left: left, right: right, children: [const _StyleOptions()]),
        ],
        _Tab.general => [
          _Groups(
            left: left,
            right: right,
            children: [_GeneralOptions(full: widget.full)],
          ),
        ],
      },
      const SliverToBoxAdapter(child: SizedBox(height: 32)),
    ],
  );

  List<Widget> _gallery(BuildContext context, double left, double right) {
    final s = context.watch<Settings>();
    final families = PlayerSkin.families;
    final tv = DeviceInfo.form == DeviceForm.tv;
    // Agrupados por familia aunque se vean todos juntos: sin huecos.
    final own = context.watch<Library>().ownSkins;
    final mine = _family == null || _family == _mine ? own : const <OwnSkin>[];
    final skins = _family == null
        ? [for (final f in families.values) ...f]
        : families[_family] ?? const <PlayerSkin>[];
    final chips = [
      for (final f in <String?>[
        null,
        if (own.isNotEmpty) _mine,
        ...families.keys.where((k) => k != 'Sonora'),
      ])
        ChoiceChip(
          showCheckmark: false,
          label: Text(f ?? 'Todos'),
          selected: _family == f,
          onSelected: (_) => setState(() => _family = f),
        ),
    ];
    return [
      SliverToBoxAdapter(
        // En la PC entran todos en renglones; en celular y TV, una fila.
        child: DeviceInfo.form != DeviceForm.tv && _collapse == 0
            ? Padding(
                padding: EdgeInsets.fromLTRB(left, 4, right, 8),
                child: Wrap(spacing: 8, runSpacing: 8, children: chips),
              )
            : ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  scrollbars: false,
                  dragDevices: PointerDeviceKind.values.toSet(),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.fromLTRB(left, 4, right, 8),
                  child: Row(spacing: 8, children: chips),
                ),
              ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(left - 5, 0, right - 5, 0),
        sliver: SliverLayoutBuilder(
          builder: (context, c) {
            const gap = 6.0;
            final want = tv || c.crossAxisExtent > 900 ? 150.0 : 132.0;
            final n = math.max(3, ((c.crossAxisExtent + gap) / want).floor());
            final w = (c.crossAxisExtent - gap * (n - 1)) / n;
            final extent =
                (w - SkinPick.gap * 2) * 1.62 +
                SkinPick.gap * 2 +
                SkinPick.labelHeight(context);
            final at = s.ownSkin.isEmpty
                ? mine.length + skins.indexWhere((k) => k.id == s.playerSkin)
                : mine.indexWhere((k) => k.id == s.ownSkin);
            _grid = (math.max(0, at) ~/ n, extent + 2);
            return SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: n,
                crossAxisSpacing: gap,
                mainAxisSpacing: 2,
                mainAxisExtent: extent,
              ),
              itemCount: mine.length + skins.length,
              itemBuilder: (_, i) {
                if (i < mine.length) {
                  final k = mine[i], on = mine[i].id == s.ownSkin;
                  return SkinPick(
                    key: ValueKey(k.id),
                    label: k.name,
                    hint: 'Estilo tuyo',
                    selected: on,
                    autofocus: tv && on,
                    onTap: () => on
                        ? _open(_Tab.ajustar)
                        : s.useOwnSkin(k.id, k.base, k.opts),
                    child: SkinThumb(SkinOpts(PlayerSkin.byId(k.base), k.opts)),
                  );
                }
                final k = skins[i - mine.length];
                final on = s.ownSkin.isEmpty && k.id == s.playerSkin;
                return SkinTile(
                  k,
                  SkinOpts(k, s.skinOpts[k.id]),
                  key: ValueKey(k.id),
                  selected: on,
                  autofocus: tv && on,
                  // Tocar el elegido lleva a sus opciones.
                  onTap: () => on ? _open(_Tab.ajustar) : s.setPlayerSkin(k.id),
                );
              },
            );
          },
        ),
      ),
    ];
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar(this.tab, this.onTab);
  final _Tab tab;
  final ValueChanged<_Tab> onTab;

  @override
  Widget build(BuildContext context) => SegmentedButton<_Tab>(
    showSelectedIcon: false,
    expandedInsets: EdgeInsets.zero,
    segments: const [
      ButtonSegment(value: _Tab.estilos, label: _TabText('Estilos')),
      ButtonSegment(value: _Tab.ajustar, label: _TabText('Ajustar')),
      ButtonSegment(value: _Tab.general, label: _TabText('General')),
    ],
    selected: {tab},
    onSelectionChanged: (v) => onTab(v.first),
  );
}

class _TabText extends StatelessWidget {
  const _TabText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, maxLines: 1, softWrap: false),
  );
}

/// Vista previa del estilo elegido; se actualiza sola con cada opción.
class _Live extends StatelessWidget {
  const _Live(this.tab, this.radius);
  final _Tab tab;
  final double radius;

  @override
  Widget build(BuildContext context) => SkinPreview(
    SkinOpts.of(context.watch<Settings>()),
    radius: radius,
    mode: tab == _Tab.general ? SkinPreviewMode.app : SkinPreviewMode.estilo,
  );
}

/// Nombre y frase del estilo elegido, con su propia letra.
class _Caption extends StatelessWidget {
  const _Caption({this.center = false});
  final bool center;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final o = SkinOpts.of(s);
    final cs = Theme.of(context).colorScheme;
    final look = SkinSample.of(context, o, s);
    final own = _ownInUse(context);
    return AnimatedSwitcher(
      duration: SonoraTokens.medium,
      layoutBuilder: (child, old) => Stack(
        alignment: center ? Alignment.topCenter : Alignment.topLeft,
        children: [...old, ?child],
      ),
      child: Column(
        key: ValueKey(s.optsKey),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: center
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              own?.name ?? o.skin.name,
              maxLines: 1,
              style: look
                  .title(20)
                  .copyWith(color: cs.onSurface, height: 1.3, letterSpacing: 0),
            ),
          ),
          Text(
            own == null
                ? o.skin.description
                : 'Tu estilo, a partir de ${o.skin.name}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: center ? TextAlign.center : null,
            style: TextStyle(
              fontSize: 14,
              height: 1.35,
              letterSpacing: 0,
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Teléfono de muestra para TV y PC.
class _PhonePane extends StatelessWidget {
  const _PhonePane({required this.tab, required this.width});
  final _Tab tab;
  final double width;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
    child: Column(
      children: [
        Flexible(child: AspectRatio(aspectRatio: 0.56, child: _Live(tab, 26))),
        const SizedBox(height: 14),
        const _Caption(center: true),
      ],
    ),
  );
}

/// Encabezado del celular: la vista previa se achica al bajar y queda fija
/// junto con las pestañas.
class _PreviewHeader extends SliverPersistentHeaderDelegate {
  _PreviewHeader({
    required this.tab,
    required this.onTab,
    required this.min,
    required this.max,
    required this.caption,
    required this.tabs,
    required this.color,
  });
  final _Tab tab;
  final ValueChanged<_Tab> onTab;
  final double min, max, caption, tabs;
  final Color color;

  @override
  double get minExtent => min;
  @override
  double get maxExtent => max;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) {
    // Primero se va el nombre; después se achica la tarjeta.
    final lost = shrink.clamp(0.0, max - min);
    final cap = (caption - lost).clamp(0.0, caption);
    final h = max - 8 - tabs - caption - (lost - (caption - cap));
    return ColoredBox(
      color: color,
      child: Stack(
        children: [
          Positioned(
            left: 16,
            right: 16,
            top: 8,
            height: h,
            child: _Live(tab, 22),
          ),
          if (cap > 0)
            Positioned(
              left: 18,
              right: 18,
              top: 8 + h,
              height: cap,
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minHeight: caption,
                  maxHeight: caption,
                  child: Opacity(
                    opacity: (cap / caption * 2 - 1).clamp(0.0, 1.0),
                    child: const Align(
                      alignment: Alignment.centerLeft,
                      child: _Caption(),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 8,
            height: tabs - 16,
            child: _TabBar(tab, onTab),
          ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(_PreviewHeader old) =>
      old.tab != tab || old.min != min || old.max != max || old.color != color;
}

// ── Grupos de opciones ──

class _Groups extends StatelessWidget {
  const _Groups({
    required this.left,
    required this.right,
    required this.children,
  });
  final double left, right;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: EdgeInsets.fromLTRB(left, 4, right, 0),
    sliver: SliverToBoxAdapter(
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}

/// Título y tarjeta con las opciones que van juntas.
class _Group extends StatelessWidget {
  const _Group(this.title, this.children, {this.pad = true});
  final String title;
  final List<Widget> children;

  /// Con margen a los costados (los interruptores ya traen el suyo).
  final bool pad;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          // La tarjeta es translúcida: una sombra se vería sucia por detrás.
          elevation: 0,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: pad ? 11 : 0,
              vertical: pad ? 11 : 4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Regulador con sus dos extremos nombrados.
class _Level extends StatelessWidget {
  const _Level({
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.label,
    required this.low,
    required this.high,
    required this.onChanged,
  });
  final double value, min, max;
  final int divisions;
  final String label;
  final Widget low, high;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const SizedBox(width: 5),
      ExcludeSemantics(child: low),
      Expanded(
        child: Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          label: label,
          onChanged: onChanged,
        ),
      ),
      ExcludeSemantics(child: high),
      const SizedBox(width: 5),
    ],
  );
}

/// Nombre sencillo de un color, para el lector de pantalla.
String colorName(Color c) {
  final h = HSLColor.fromColor(c);
  if (h.lightness > 0.92) return 'Blanco';
  if (h.lightness < 0.12) return 'Negro';
  if (h.saturation < 0.14) return 'Gris';
  return switch (h.hue) {
    < 14 => 'Rojo',
    < 42 => 'Naranja',
    < 68 => 'Amarillo',
    < 165 => 'Verde',
    < 200 => 'Celeste',
    < 250 => 'Azul',
    < 290 => 'Violeta',
    < 345 => 'Rosa',
    _ => 'Rojo',
  };
}

class _Swatches extends StatelessWidget {
  const _Swatches(this.colors, this.current, this.onPick);
  final List<Color> colors;
  final Color current;
  final ValueChanged<Color> onPick;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    children: [
      for (final c in colors)
        Tooltip(
          message: colorName(c),
          excludeFromSemantics: true,
          child: SkinPick(
            label: colorName(c),
            showLabel: false,
            width: 40,
            height: 40,
            radius: 20,
            on: c,
            selected: current == c,
            onTap: () => onPick(c),
            child: ColoredBox(color: c),
          ),
        ),
    ],
  );
}

/// Muestras cuadradas en columnas que llenan el ancho, sin huecos.
class _Fill extends StatelessWidget {
  const _Fill({required this.min, required this.items});
  final double min;
  final List<Widget Function(double size)> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 4.0, ring = SkinPick.gap * 2;
      final n = ((box.maxWidth + gap) / (min + ring + gap)).floor().clamp(
        1,
        12,
      );
      // Un pelo menos, para que el redondeo no mande la última abajo.
      final w = (box.maxWidth + gap) / n - ring - gap - 0.1;
      return Wrap(
        spacing: gap,
        runSpacing: 8,
        children: [for (final i in items) i(w)],
      );
    },
  );
}

/// El estilo propio en uso, o null si es uno de Sonora.
OwnSkin? _ownInUse(BuildContext context) {
  final id = context.watch<Settings>().ownSkin;
  if (id.isEmpty) return null;
  return context.watch<Library>().ownSkins.where((k) => k.id == id).firstOrNull;
}

Future<String?> _askName(BuildContext context, String title, String name) =>
    showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(title, name),
    );

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.title, this.name);
  final String title, name;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(
    text: widget.name,
  )..selection = TextSelection(baseOffset: 0, extentOffset: widget.name.length);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _ok() {
    final v = _c.text.trim();
    if (v.isNotEmpty) Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _c,
      autofocus: true,
      maxLength: 30,
      decoration: const InputDecoration(labelText: 'Nombre'),
      onSubmitted: (_) => _ok(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _ok, child: const Text('Guardar')),
    ],
  );
}

/// Opciones propias del estilo elegido.
class _StyleOptions extends StatelessWidget {
  const _StyleOptions();

  static const _keys = ['color', 'variant', 'core', 'motion', 'amount', 'viz'];

  /// Vuelve a los valores de fábrica o, en un estilo propio, a lo guardado.
  void _reset(BuildContext context, Settings s, String name, OwnSkin? own) {
    final key = s.optsKey;
    final before = {...?s.skinOpts[key]};
    for (final k in _keys) {
      s.setSkinOpt(key, k, own?.opts[k]);
    }
    Undo.push('$name volvió a sus valores', () {
      before.forEach((k, v) => s.setSkinOpt(key, k, v));
    }, messenger: ScaffoldMessenger.maybeOf(context));
  }

  Future<void> _saveNew(BuildContext context, Settings s, SkinOpts o) async {
    final lib = context.read<Library>();
    final used = {for (final k in lib.ownSkins) k.name};
    var name = 'Mi ${o.skin.name}';
    for (var i = 2; used.contains(name); i++) {
      name = 'Mi ${o.skin.name} $i';
    }
    final v = await _askName(context, 'Guardar como estilo mío', name);
    if (v == null) return;
    final own = lib.newOwnSkin(v, o.skin.id, {...?s.skinOpts[s.optsKey]});
    s.useOwnSkin(own.id, own.base, own.opts);
  }

  void _delete(BuildContext context, Settings s, OwnSkin own) {
    final lib = context.read<Library>();
    lib.deleteOwnSkin(own.id);
    s.setPlayerSkin(own.base);
    s.forgetOwnSkin(own.id);
    Undo.push('Borraste «${own.name}»', () {
      lib.saveOwnSkin(own);
      s.useOwnSkin(own.id, own.base, own.opts);
    }, messenger: ScaffoldMessenger.maybeOf(context));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final o = SkinOpts.of(s);
    final skin = o.skin;
    if (skin.id == 'original') return const _BaseLook();
    final own = _ownInUse(context);
    final name = own?.name ?? skin.name;
    // Lo que tiene guardado, para saber si hay cambios.
    final saved = SkinOpts(skin, own?.opts);
    void set(String k, Object? v) => s.setSkinOpt(s.optsKey, k, v);

    // El mismo estilo con una sola opción cambiada, para las muestras.
    SkinOpts having(String k, Object? v) =>
        SkinOpts(skin, {...?s.skinOpts[s.optsKey], k: v});

    Widget samples(List<Widget> children) =>
        Wrap(spacing: 4, runSpacing: 8, children: children);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 0, 8),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Personalizar $name',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: o == saved
                    ? null
                    : () => _reset(context, s, name, own),
                icon: const Icon(Icons.restart_alt, size: 18),
                label: const Text('Restablecer'),
              ),
              if (own != null)
                PopupMenuButton<VoidCallback>(
                  tooltip: 'Más opciones',
                  onSelected: (f) => f(),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: () async {
                        final v = await _askName(
                          context,
                          'Cambiar nombre',
                          own.name,
                        );
                        if (v != null && context.mounted) {
                          context.read<Library>().saveOwnSkin(
                            own.copyWith(name: v),
                          );
                        }
                      },
                      child: const Text('Cambiar nombre'),
                    ),
                    PopupMenuItem(
                      value: () => _saveNew(context, s, o),
                      child: const Text('Guardar como otro'),
                    ),
                    PopupMenuItem(
                      value: () => _delete(context, s, own),
                      child: const Text('Borrar'),
                    ),
                  ],
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: own == null
                ? FilledButton.tonalIcon(
                    onPressed: () => _saveNew(context, s, o),
                    icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                    label: const Text('Guardar como estilo mío'),
                  )
                : FilledButton.tonalIcon(
                    onPressed: o == saved
                        ? null
                        : () => context.read<Library>().saveOwnSkin(
                            own.copyWith(opts: {...?s.skinOpts[own.id]}),
                          ),
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: Text(o == saved ? 'Guardado' : 'Guardar cambios'),
                  ),
          ),
        ),
        _Group('Color', [
          _Swatches(skin.colors, o.color, (c) => set('color', c.toARGB32())),
        ]),
        if (skin.variants.isNotEmpty)
          _Group(skin.variantLabel, [
            samples([
              for (final (i, name) in skin.variants.indexed)
                SkinPick(
                  label: name,
                  width: 72,
                  height: 108,
                  radius: 12,
                  selected: o.variant == i,
                  onTap: () => set('variant', i),
                  child: SkinThumb(
                    having('variant', i),
                    // En estos la variante cambia la portada, no el fondo.
                    kind: const {'pixel', 'retro80'}.contains(skin.id)
                        ? SkinThumbKind.objeto
                        : SkinThumbKind.fondo,
                  ),
                ),
            ]),
          ]),
        _Group('Objeto central', [
          _Fill(
            min: 70,
            items: [
              for (final k in [
                null,
                ...SkinCore.selectable.where((k) => k != skin.fx.core),
              ])
                (w) => SkinPick(
                  label: k?.label ?? 'El del estilo',
                  width: w,
                  height: w,
                  radius: 12,
                  selected: o.ownCore == k,
                  onTap: () => set('core', k?.name),
                  child: SkinThumb(
                    having('core', k?.name),
                    kind: SkinThumbKind.objeto,
                  ),
                ),
            ],
          ),
        ]),
        _Group('Movimiento', [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (i, label) in const [
                (0, 'Quieto'),
                (1, 'Suave'),
                (2, 'Mucho'),
                (3, 'Cuadro a cuadro'),
              ])
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(label),
                  selected: o.motion == i,
                  onSelected: (_) => set('motion', i),
                ),
            ],
          ),
          if (skin.fx.amountLabel != null) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Text(skin.fx.amountLabel!),
            ),
            _Level(
              value: o.amount,
              min: 0,
              max: 2,
              divisions: 8,
              label: switch (o.amount) {
                0 => 'Nada',
                < 1 => 'Poco',
                1 => 'Normal',
                _ => 'Mucho',
              },
              low: const Text('Nada'),
              high: const Text('Mucho'),
              onChanged: (v) => set('amount', v),
            ),
          ],
        ]),
        _Group('Sonido', [
          SwitchListTile(
            secondary: SizedBox(width: 44, height: 24, child: SkinVizSample(o)),
            title: const Text('Visualizador'),
            subtitle: const Text('Barras que bailan con la música'),
            value: o.viz,
            onChanged: (v) => set('viz', v),
          ),
          ListTile(
            leading: const SizedBox(width: 44, child: Icon(Icons.equalizer)),
            title: Text('Sonido sugerido: ${skin.fx.eq}'),
            subtitle: const Text('Ecualizador que combina con este estilo'),
            trailing: s.eqPreset == skin.fx.eq
                ? const Icon(Icons.check, semanticLabel: 'En uso')
                : FilledButton.tonal(
                    onPressed: () => s.setEq(skin.fx.eq),
                    child: const Text('Usar'),
                  ),
          ),
        ], pad: false),
      ],
    );
  }
}

/// Aspecto base: lo que se ajusta con «Original» o cuando el estilo queda
/// solo en el reproductor.
class _BaseLook extends StatelessWidget {
  const _BaseLook();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Group('Color', [
          _Swatches(
            [for (final c in accentChoices) Color(c)],
            Color(s.accent),
            (c) => s.setAccent(c.toARGB32()),
          ),
        ]),
        _Group('Modo', [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (m, icon, label) in const [
                (ThemeMode.dark, Icons.dark_mode_outlined, 'Oscuro'),
                (ThemeMode.light, Icons.light_mode_outlined, 'Claro'),
                (
                  ThemeMode.system,
                  Icons.brightness_auto_outlined,
                  'Según el sistema',
                ),
              ])
                ChoiceChip(
                  showCheckmark: false,
                  avatar: Icon(icon, size: 18),
                  label: Text(label),
                  selected: s.themeMode == m,
                  onSelected: (_) => s.setTheme(m),
                ),
            ],
          ),
        ]),
        _Group('Acabado', [
          Wrap(
            spacing: 4,
            runSpacing: 8,
            children: [
              for (final st in AppStyle.values)
                SkinPick(
                  label: st.label,
                  width: 92,
                  height: 68,
                  radius: 12,
                  selected: s.style == st,
                  onTap: () => s.setStyle(st),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: switch (st) {
                          AppStyle.clasico => const [
                            Color(0xFF34343A),
                            Color(0xFF121214),
                          ],
                          AppStyle.neon => const [
                            Color(0xFF7B2FF7),
                            Color(0xFFF107A3),
                          ],
                          AppStyle.minimal => const [
                            Colors.white,
                            Color(0xFFDCDCE3),
                          ],
                        },
                      ),
                    ),
                    child: Center(
                      child: Text(
                        'Aa',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: st == AppStyle.minimal
                              ? Colors.black87
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ]),
      ],
    );
  }
}

/// Lo que vale para cualquier estilo.
class _GeneralOptions extends StatelessWidget {
  const _GeneralOptions({required this.full});
  final bool full;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final o = SkinOpts.of(s);
    final original = o.skin.id == 'original';
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Group('Diseño del reproductor', [
          Wrap(
            spacing: 4,
            runSpacing: 8,
            children: [
              for (final (id, label) in const [
                ('clasico', 'Clásico'),
                ('disco', 'Disco'),
                ('letra', 'Letra'),
              ])
                SkinPick(
                  label: label,
                  width: 84,
                  height: 100,
                  radius: 12,
                  selected: s.playerLayout == id,
                  onTap: () => s.setPlayerLayout(id),
                  child: CustomPaint(painter: _LayoutPainter(id, cs)),
                ),
            ],
          ),
        ]),
        _Group('Reproductor', [
          SwitchListTile(
            secondary: const Icon(Icons.blur_on),
            title: const Text('Modo inmersivo'),
            subtitle: const Text(
              'Fondo en movimiento con los colores de la portada',
            ),
            value: s.immersive,
            onChanged: s.setImmersive,
          ),
          if (full) ...[
            SwitchListTile(
              secondary: const Icon(Icons.auto_awesome),
              title: const Text('Color dinámico en el reproductor'),
              subtitle: const Text('El fondo toma el color de la carátula'),
              value: s.dynamicColor,
              onChanged: s.setDynamicColor,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.lyrics_outlined),
              title: const Text('Mostrar letra al abrir el reproductor'),
              subtitle: const Text('Letras sincronizadas de LRCLIB'),
              value: s.showLyrics,
              onChanged: s.setShowLyrics,
            ),
          ],
        ], pad: false),
        _Group('Toda la app', [
          SwitchListTile(
            secondary: const Icon(Icons.format_paint_outlined),
            title: const Text('Usar el estilo en toda la app'),
            subtitle: const Text('No solo en la pantalla de reproducción'),
            value: s.appSkin,
            onChanged: s.setAppSkin,
          ),
          if (s.appSkin && !original)
            ListTile(
              leading: const Icon(Icons.gradient),
              title: const Text('Fondo animado detrás de la app'),
              subtitle: _Level(
                value: s.skinDim,
                min: 0.2,
                max: 0.85,
                divisions: 13,
                label: s.skinDim < 0.4
                    ? 'Más visible'
                    : s.skinDim > 0.65
                    ? 'Más suave'
                    : 'Normal',
                low: const Text('Visible'),
                high: const Text('Suave'),
                onChanged: s.setSkinDim,
              ),
            ),
          if (full)
            SwitchListTile(
              secondary: const Icon(Icons.contrast),
              title: const Text('Negro puro (AMOLED)'),
              subtitle: const Text(
                'Ahorra batería en pantallas OLED y se ve mejor en la TV',
              ),
              value: s.pureBlack,
              onChanged: s.setPureBlack,
            ),
        ], pad: false),
        if (full) ...[
          _Group('Tamaño de la letra', [
            _Level(
              value: s.textScale,
              min: 0.85,
              max: 1.4,
              divisions: 11,
              label: '${(s.textScale * 100).round()} %',
              low: const Text(
                'A',
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              high: const Text(
                'A',
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
              ),
              onChanged: s.setTextScale,
            ),
          ]),
          if (!s.appSkin && !original) const _BaseLook(),
          _Group('Tus géneros (para Inicio)', [
            Wrap(
              spacing: 8,
              runSpacing: 4,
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
          ]),
          _Group('Tacto', [
            SwitchListTile(
              secondary: const Icon(Icons.vibration),
              title: const Text('Vibración al tocar'),
              subtitle: const Text(
                'Al dar favorito o añadir a la cola (Android)',
              ),
              value: s.haptics,
              onChanged: s.setHaptics,
            ),
          ], pad: false),
        ],
      ],
    );
  }
}

/// Esquema de cada diseño del reproductor.
class _LayoutPainter extends CustomPainter {
  _LayoutPainter(this.id, this.cs);
  final String id;
  final ColorScheme cs;

  @override
  void paint(Canvas c, Size s) {
    Paint fill(Color v) => Paint()..color = v;
    final soft = cs.onSurface.withValues(alpha: 0.35);
    c.drawRect(Offset.zero & s, fill(cs.surfaceContainerHighest));
    final m = Offset(s.width / 2, s.height * 0.36);
    void bar(double y, double w, Color color, [double h = 4]) => c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(s.width / 2, y), width: w, height: h),
        Radius.circular(h / 2),
      ),
      fill(color),
    );
    switch (id) {
      case 'disco':
        c.drawCircle(m, 25, fill(const Color(0xFF111113)));
        c.drawCircle(
          m,
          18,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = Colors.white24,
        );
        c.drawCircle(m, 9, fill(cs.primary));
        c.drawCircle(m, 1.6, fill(const Color(0xFF111113)));
      case 'letra':
        bar(m.dy - 17, 40, soft, 5);
        bar(m.dy - 4, 56, cs.primary, 6);
        bar(m.dy + 9, 46, soft, 5);
        bar(m.dy + 21, 34, soft, 5);
      default:
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCircle(center: m, radius: 24),
            const Radius.circular(6),
          ),
          fill(cs.primary),
        );
    }
    bar(s.height * 0.7, 44, soft, 3);
    c.drawCircle(Offset(s.width / 2, s.height * 0.85), 6, fill(cs.onSurface));
  }

  @override
  bool shouldRepaint(_LayoutPainter old) => old.id != id || old.cs != cs;
}
