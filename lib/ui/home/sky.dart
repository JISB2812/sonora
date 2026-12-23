part of '../home_page.dart';

// Cielo del Inicio según la hora.

/// Encabezado del Inicio. El estilo Original lleva una luz tenue que sigue
/// la hora del día; los demás dejan ver su propio fondo.
class SkyHeader extends StatelessWidget {
  const SkyHeader({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = context.surface;
    final own = SkinLook.of(context) != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 20, 8, 8),
      decoration: own
          ? null
          : BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.7, -1.6),
                radius: 1,
                colors: [
                  skyColor(
                    DateTime.now(),
                    s.accent,
                  ).withValues(alpha: s.light ? 0.14 : 0.3),
                  skyColor(DateTime.now(), s.accent).withValues(alpha: 0),
                ],
              ),
            ),
      child: child,
    );
  }
}
