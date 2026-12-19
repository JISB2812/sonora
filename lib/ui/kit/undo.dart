import 'package:flutter/material.dart';

import '../notices.dart';

/// Deshacer universal (plan 2 · 01.24): cada acción destructiva registra su
/// inversa acá. Se muestra un aviso con «Deshacer» y Ctrl+Z deshace la última.
class Undo {
  Undo._();

  static const max = 10;
  static final List<(String, VoidCallback)> _stack = [];

  /// Acciones pendientes de deshacer (la última al final).
  static List<String> get labels => [for (final e in _stack) e.$1];

  /// Registra [label] con su [inverse] y avisa. [messenger] permite usar el
  /// del contexto actual (p. ej. dentro de una hoja); si no, el global.
  static void push(
    String label,
    VoidCallback inverse, {
    ScaffoldMessengerState? messenger,
    bool notify = true,
  }) {
    _stack.add((label, inverse));
    if (_stack.length > max) _stack.removeAt(0);
    if (!notify) return;
    final m = messenger ?? messengerKey.currentState;
    if (m == null) return;
    m.hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        content: Text(label),
        action: const SnackBarAction(label: 'Deshacer', onPressed: undoLast),
      ),
    );
  }

  /// Deshace la última acción; devuelve su texto o null si no había.
  static String? undoLast() {
    if (_stack.isEmpty) return null;
    final (label, inverse) = _stack.removeLast();
    inverse();
    return label;
  }

  static void clear() => _stack.clear();
}
