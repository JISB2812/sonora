import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

/// Capa de foco de TV unificada (plan 2 · 04.24).
///
/// Envuelve toda la app: las flechas primero usan el recorrido normal de
/// Flutter y, si no hay destino dentro del grupo (barra lateral, contenido,
/// reproductor), saltan al elemento más cercano en esa dirección.
class DpadNavigator extends StatelessWidget {
  const DpadNavigator({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    skipTraversal: true,
    canRequestFocus: false,
    onKeyEvent: dpadFallback,
    child: child,
  );
}

/// Control remoto: si la flecha no encuentra a dónde ir dentro de la
/// sección (pasa al cruzar la barra lateral, el contenido y el
/// reproductor de abajo), se elige el elemento más cercano en esa
/// dirección en toda la pantalla.
KeyEventResult dpadFallback(FocusNode _, KeyEvent e) {
  if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
    return KeyEventResult.ignored;
  }
  final dir = switch (e.logicalKey) {
    LogicalKeyboardKey.arrowLeft => TraversalDirection.left,
    LogicalKeyboardKey.arrowRight => TraversalDirection.right,
    LogicalKeyboardKey.arrowUp => TraversalDirection.up,
    LogicalKeyboardKey.arrowDown => TraversalDirection.down,
    _ => null,
  };
  final cur = FocusManager.instance.primaryFocus;
  if (dir == null || cur == null || cur.context == null) {
    return KeyEventResult.ignored;
  }
  // Campos de texto y deslizadores usan las flechas para sí mismos.
  if (cur.context!.widget is EditableText) return KeyEventResult.ignored;
  if (cur.focusInDirection(dir)) return KeyEventResult.handled;
  final scope = cur.nearestScope;
  if (scope == null) return KeyEventResult.ignored;
  final from = cur.rect;
  FocusNode? best;
  var bestScore = double.infinity;
  for (final n in scope.traversalDescendants) {
    if (n == cur || !n.canRequestFocus || n.context == null) continue;
    final r = n.rect;
    if (r.isEmpty) continue;
    final (gap, off) = switch (dir) {
      TraversalDirection.left => (
        from.left - r.right,
        r.center.dy - from.center.dy,
      ),
      TraversalDirection.right => (
        r.left - from.right,
        r.center.dy - from.center.dy,
      ),
      TraversalDirection.up => (
        from.top - r.bottom,
        r.center.dx - from.center.dx,
      ),
      TraversalDirection.down => (
        r.top - from.bottom,
        r.center.dx - from.center.dx,
      ),
    };
    if (gap < -4) continue; // no está en esa dirección
    final score = gap + off.abs() * 2;
    if (score < bestScore) {
      bestScore = score;
      best = n;
    }
  }
  if (best == null) return KeyEventResult.ignored;
  best.requestFocus();
  Scrollable.maybeOf(best.context!)?.position.ensureVisible(
    best.context!.findRenderObject()!,
    alignment: 0.5,
    duration: SonoraTokens.fast,
  );
  return KeyEventResult.handled;
}
