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
      icon: active
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.bedtime,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 4),
                Text(
                  p.sleepAfterTrack
                      ? 'fin'
                      : '${(p.sleepAt!.difference(DateTime.now()).inSeconds / 60).ceil().clamp(0, 999)} min',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            )
          : const Icon(Icons.bedtime_outlined),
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
