import 'package:flutter/material.dart';

import 'tokens.dart';

/// Teclado en pantalla para la TV (plan 2 · 01.26): letras en orden
/// alfabético, cómodo con las flechas del control y sin tapar resultados.
class TvKeyboard extends StatelessWidget {
  const TvKeyboard({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
    this.onVoice,
    this.onSystemKeyboard,
  });

  final TextEditingController controller;

  /// Se llama después de cada tecla con el texto completo.
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback? onVoice;

  /// Pasar al teclado del sistema (tildes, símbolos o teclado físico).
  final VoidCallback? onSystemKeyboard;

  static const columns = 7;
  static const keys = 'ABCDEFGHIJKLMNÑOPQRSTUVWXYZ0123456789';

  void _set(String text) {
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    onChanged(text);
  }

  void _erase() {
    final t = controller.text;
    if (t.isNotEmpty) _set(t.characters.skipLast(1).toString());
  }

  @override
  Widget build(BuildContext context) {
    final rows = <List<String>>[
      for (var i = 0; i < keys.length; i += columns)
        keys.substring(i, (i + columns).clamp(0, keys.length)).split(''),
    ];
    final scheme = Theme.of(context).colorScheme;
    return FocusTraversalGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ValueListenableBuilder(
            valueListenable: controller,
            builder: (_, v, _) => Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: SonoraTokens.s4,
                  vertical: SonoraTokens.s3,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Text(
                  v.text.isEmpty ? 'Canciones, artistas…' : v.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: v.text.isEmpty ? scheme.onSurfaceVariant : null,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: SonoraTokens.s2),
          for (final (r, row) in rows.indexed)
            Row(
              children: [
                for (final k in row)
                  _Key(
                    label: k,
                    onTap: () => _set('${controller.text}${k.toLowerCase()}'),
                    child: Text(k),
                  ),
                // La última fila se completa con el espacio.
                if (r == rows.length - 1 && row.length < columns)
                  _Key(
                    label: 'Espacio',
                    flex: columns - row.length,
                    onTap: () => _set('${controller.text} '),
                    child: const Icon(Icons.space_bar),
                  ),
              ],
            ),
          Row(
            children: [
              _Key(
                label: 'Borrar letra',
                onTap: _erase,
                child: const Icon(Icons.backspace_outlined),
              ),
              _Key(
                label: 'Borrar todo',
                onTap: () => _set(''),
                child: const Icon(Icons.clear),
              ),
              if (onVoice != null)
                _Key(
                  label: 'Buscar por voz',
                  onTap: onVoice!,
                  child: const Icon(Icons.mic_none),
                ),
              if (onSystemKeyboard != null)
                _Key(
                  label: 'Usar el teclado del sistema',
                  onTap: onSystemKeyboard!,
                  child: const Icon(Icons.keyboard_outlined),
                ),
              _Key(
                label: 'Buscar',
                flex: 2,
                filled: true,
                onTap: () => onSubmitted(controller.text),
                child: const Icon(Icons.search),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Key extends StatefulWidget {
  const _Key({
    required this.label,
    required this.onTap,
    required this.child,
    this.flex = 1,
    this.filled = false,
  });
  final String label;
  final VoidCallback onTap;
  final Widget child;
  final int flex;
  final bool filled;

  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = _focus
        ? scheme.onPrimary
        : widget.filled
        ? scheme.onPrimaryContainer
        : scheme.onSurface;
    return Expanded(
      flex: widget.flex,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Semantics(
          button: true,
          label: widget.label,
          excludeSemantics: true,
          onTap: widget.onTap,
          child: Material(
            color: _focus
                ? scheme.primary
                : widget.filled
                ? scheme.primaryContainer
                : scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(SonoraTokens.s2),
            child: InkWell(
              borderRadius: BorderRadius.circular(SonoraTokens.s2),
              onTap: widget.onTap,
              onFocusChange: (f) => setState(() => _focus = f),
              child: SizedBox(
                height: 44,
                child: Center(
                  child: IconTheme(
                    data: IconThemeData(color: fg, size: 20),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        color: fg,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
