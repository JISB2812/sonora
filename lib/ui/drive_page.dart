import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/platform.dart';
import '../core/player_controller.dart';
import 'kit/components.dart';

/// Modo auto (plan 2 · 01.35): texto grande, tres botones gigantes y la
/// pantalla siempre encendida.
class DrivePage extends StatefulWidget {
  const DrivePage({super.key});

  @override
  State<DrivePage> createState() => _DrivePageState();
}

class _DrivePageState extends State<DrivePage> {
  static const _ch = MethodChannel('sonora/platform');

  Future<void> _keepOn(bool on) async {
    if (!isAndroid) return;
    try {
      await _ch.invokeMethod('keepScreenOn', {'on': on});
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    unawaited(_keepOn(true));
  }

  @override
  void dispose() {
    unawaited(_keepOn(false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerController>();
    final t = p.current;
    final busy = p.loading || p.buffering;
    return Theme(
      data: ThemeData.dark(useMaterial3: true),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close, size: 32),
                    label: const Text('Salir', style: TextStyle(fontSize: 20)),
                  ),
                ),
                Expanded(
                  child: Center(
                    // Achica solo si no entra (pantalla girada, letra grande).
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: 520,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              t?.title ?? 'Nada en reproducción',
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 48,
                                height: 1.15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              t?.artist ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 34,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 144,
                  child: Row(
                    children: [
                      _BigButton(
                        label: 'Anterior',
                        onTap: t == null ? null : p.previous,
                        child: const Icon(Icons.skip_previous_rounded),
                      ),
                      const SizedBox(width: 12),
                      _BigButton(
                        label: p.playing ? 'Pausar' : 'Reproducir',
                        filled: true,
                        onTap: t == null ? null : p.togglePlay,
                        child: busy
                            ? const SizedBox.square(
                                dimension: 56,
                                child: CircularProgressIndicator(
                                  color: Colors.black,
                                ),
                              )
                            : PlayPauseIcon(playing: p.playing, size: 80),
                      ),
                      const SizedBox(width: 12),
                      _BigButton(
                        label: 'Siguiente',
                        onTap: t == null ? null : p.next,
                        child: const Icon(Icons.skip_next_rounded),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.label,
    required this.onTap,
    required this.child,
    this.filled = false,
  });
  final String label;
  final VoidCallback? onTap;
  final Widget child;
  final bool filled;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: filled ? Colors.white : Colors.white12,
        borderRadius: BorderRadius.circular(32),
        child: InkWell(
          borderRadius: BorderRadius.circular(32),
          onTap: onTap,
          child: SizedBox.expand(
            child: Center(
              child: IconTheme(
                data: IconThemeData(
                  size: 80,
                  color: filled ? Colors.black : Colors.white,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
