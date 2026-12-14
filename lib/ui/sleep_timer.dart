import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/player_controller.dart';

class SleepTimerButton extends StatelessWidget {
  const SleepTimerButton({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerController>();
    final active = p.sleepAt != null || p.sleepAfterTrack;
    return PopupMenuButton<int>(
      tooltip: active
          ? (p.sleepAfterTrack
                ? 'Se detendrá al terminar la canción'
                : 'Se detendrá a las ${TimeOfDay.fromDateTime(p.sleepAt!).format(context)}')
          : 'Temporizador para dormir',
      icon: Icon(
        Icons.bedtime_outlined,
        color: active ? Theme.of(context).colorScheme.primary : null,
      ),
      onSelected: (m) => p.setSleepTimer(m < 0 ? null : m),
      itemBuilder: (_) => [
        for (final m in [15, 30, 45, 60, 90])
          PopupMenuItem(value: m, child: Text('$m minutos')),
        const PopupMenuItem(value: 0, child: Text('Al terminar la canción')),
        if (active) const PopupMenuItem(value: -1, child: Text('Desactivar')),
      ],
    );
  }
}
