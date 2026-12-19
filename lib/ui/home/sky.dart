part of '../home_page.dart';

// Cielo del Inicio según la hora.

/// Encabezado del Inicio con un degradado que sigue la hora del día y se
/// mueve despacio (quieto si el sistema pide quitar animaciones).
class SkyHeader extends StatefulWidget {
  const SkyHeader({super.key, required this.child});
  final Widget child;

  @override
  State<SkyHeader> createState() => _SkyHeaderState();
}

class _SkyHeaderState extends State<SkyHeader>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) _c.stop();
    final color = skyColor(
      DateTime.now(),
      Theme.of(context).colorScheme.primary,
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Container(
        padding: const EdgeInsets.fromLTRB(16, 20, 8, 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.8 + 1.6 * _c.value, -1),
            end: const Alignment(0, 1),
            colors: [color.withValues(alpha: 0.34), Colors.transparent],
          ),
        ),
        child: child,
      ),
      child: widget.child,
    );
  }
}
