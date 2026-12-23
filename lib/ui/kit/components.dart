import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../player_skins.dart';
import 'surface.dart';
import 'tokens.dart';

/// Cabecera de sección única (02.36): título, subtítulo opcional y acción
/// («Ver todo») alineados a la grilla de 8.
class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.text, {
    super.key,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(
      SonoraTokens.s4,
      SonoraTokens.s5,
      SonoraTokens.s2,
      SonoraTokens.s3 - 2,
    ),
  });

  final String text;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // El botón va en la misma línea que el título, no centrado
          // contra título y subtítulo juntos.
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: FitTitle(
                    SkinLook.of(context)?.heading(text) ?? text,
                    semanticsLabel: text,
                    maxLines: 1,
                    minScale: 0.85,
                    style: t.textTheme.titleLarge,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(right: SonoraTokens.s2),
              child: Text(
                subtitle!,
                style: t.textTheme.bodySmall?.copyWith(
                  color: t.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// «Ver todo»: el texto termina justo en el margen de la pantalla.
class SeeAllButton extends StatelessWidget {
  const SeeAllButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    style: const ButtonStyle(
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: SonoraTokens.s2),
      ),
      minimumSize: WidgetStatePropertyAll(Size(48, 40)),
    ),
    onPressed: onPressed,
    child: const Text('Ver todo'),
  );
}

/// Insignia de estado uniforme (02.41): Descargada, Explícito, En vivo…
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.label, {super.key, this.icon, this.color});
  final String label;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = color ?? t.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(SonoraTokens.s1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: c),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: t.textTheme.labelSmall?.copyWith(
              color: c,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// Indicador de carga con la marca (03.25): tres barras de ecualizador
/// que laten, en lugar del círculo genérico. Quieto si se pidió reducir
/// movimiento.
class SonoraLoader extends StatefulWidget {
  const SonoraLoader({super.key, this.size = 28, this.label});
  final double size;

  /// Texto opcional debajo (por ejemplo «Buscando…»).
  final String? label;

  @override
  State<SonoraLoader> createState() => _SonoraLoaderState();
}

class _SonoraLoaderState extends State<SonoraLoader>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = context.reduceMotion;
    if (still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
    final color = Theme.of(context).colorScheme.primary;
    final s = widget.size;
    final bars = AnimatedBuilder(
      animation: _c,
      builder: (_, _) => SizedBox(
        width: s,
        height: s,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final ph in const [0.0, 0.2, 0.4, 0.6])
              Container(
                width: s / 6,
                height:
                    s *
                    (still
                        ? 0.3 + ph
                        : 0.25 +
                              0.75 *
                                  (0.5 +
                                      0.5 *
                                          math.sin(
                                            2 * math.pi * (_c.value - ph),
                                          ))),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(s / 12),
                ),
              ),
          ],
        ),
      ),
    );
    return Semantics(
      label: widget.label ?? 'Cargando',
      liveRegion: true,
      child: widget.label == null
          ? bars
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                bars,
                const SizedBox(height: SonoraTokens.s3),
                Text(
                  widget.label!,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
    );
  }
}

/// Bloque de esqueleto con brillo en el color del estilo (03.35).
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 14, this.radius});
  final double? width;
  final double height;
  final double? radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: 0.08);
    final hi = Theme.of(context).colorScheme.primary.withValues(alpha: 0.16);
    final r = BorderRadius.circular(widget.radius ?? context.tokens.radiusRow);
    if (context.reduceMotion) {
      _c.stop();
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(color: base, borderRadius: r),
      );
    }
    if (!_c.isAnimating) _c.repeat();
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: r,
          gradient: LinearGradient(
            begin: Alignment(-1 + 3 * _c.value - 1, 0),
            end: Alignment(3 * _c.value - 1, 0),
            colors: [base, hi, base],
          ),
        ),
      ),
    );
  }
}

/// Contador que sube hasta su valor (plan 2 · 03.34). Si [text] no es un
/// número entero se muestra tal cual. Respeta «reducir movimiento».
class CountUp extends StatelessWidget {
  const CountUp(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final n = int.tryParse(text);
    if (n == null || n == 0 || context.reduceMotion) {
      return Text(text, style: style);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: n.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => Text('${v.round()}', style: style),
    );
  }
}

/// Sacudida corta para errores (plan 2 · 03.40): llamá a
/// `ShakeController.shake()` y el hijo tiembla 400 ms.
class ShakeController extends ChangeNotifier {
  void shake() => notifyListeners();
}

class Shake extends StatefulWidget {
  const Shake({super.key, required this.controller, required this.child});
  final ShakeController controller;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );

  void _go() {
    if (!context.reduceMotion) _c.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_go);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_go);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) => Transform.translate(
      offset: Offset(10 * (1 - _c.value) * math.sin(_c.value * math.pi * 6), 0),
      child: child,
    ),
    child: widget.child,
  );
}

/// Lo que se ve en lugar de una parte de la pantalla que falló al dibujarse.
class SectionError extends StatelessWidget {
  const SectionError({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(SonoraTokens.s3),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.error_outline,
          size: 18,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: SonoraTokens.s2),
        Flexible(
          child: Text(
            'No se pudo mostrar esta parte',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    ),
  );
}

/// Ícono de reproducir/pausar que se transforma (plan 2 · 03.37). Con
/// «reducir movimiento» del sistema cambia sin animación.
class PlayPauseIcon extends StatefulWidget {
  const PlayPauseIcon({super.key, required this.playing, this.size});
  final bool playing;
  final double? size;

  @override
  State<PlayPauseIcon> createState() => _PlayPauseIconState();
}

class _PlayPauseIconState extends State<PlayPauseIcon>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: widget.playing ? 1 : 0,
  );

  @override
  void didUpdateWidget(PlayPauseIcon old) {
    super.didUpdateWidget(old);
    if (old.playing == widget.playing) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c.value = widget.playing ? 1 : 0;
    } else if (widget.playing) {
      _c.forward();
    } else {
      _c.reverse();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedIcon(
    icon: AnimatedIcons.play_pause,
    progress: CurvedAnimation(parent: _c, curve: Curves.easeInOut),
    size: widget.size,
    semanticLabel: widget.playing ? 'Pausa' : 'Reproducir',
  );
}
