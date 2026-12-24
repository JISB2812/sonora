import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../core/player_controller.dart';

/// El reproductor, redibujando solo cuando cambia algo de verdad (canción,
/// pausa, cola, volumen…) y no con cada avance de la posición.
///
/// Quien muestra el tiempo usa `context.watch` o [PlayerProgress].
PlayerController watchPlayer(BuildContext context) {
  context.select<PlayerController, int>((p) => p.changes);
  return context.read<PlayerController>();
}

/// Avance de la canción de 0 a 1, para barras finas.
class PlayerProgress extends StatelessWidget {
  const PlayerProgress(this.builder, {super.key});
  final Widget Function(BuildContext context, double value) builder;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerController>();
    final total = p.duration.inMilliseconds;
    return builder(
      context,
      total > 0 ? (p.position.inMilliseconds / total).clamp(0.0, 1.0) : 0,
    );
  }
}
