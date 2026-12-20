import 'package:flutter/widgets.dart';

/// Tamaños de pantalla de Sonora (plan 2 · 04.29), en dp de ancho, como
/// las clases de ventana de Material 3: celular, celular girado/tablet
/// chica, tablet y PC/TV.
enum WindowSize { compact, medium, expanded, large }

class Breakpoints {
  static const double medium = 600, expanded = 840, large = 1200;

  /// Barra lateral en lugar de la inferior (en celulares, recién al girar
  /// con pantalla ancha).
  static const double railPhone = 760;

  /// Reproductor de abajo con controles completos.
  static const double wideBar = 900;

  static WindowSize of(double width) => width >= large
      ? WindowSize.large
      : width >= expanded
      ? WindowSize.expanded
      : width >= medium
      ? WindowSize.medium
      : WindowSize.compact;

  static WindowSize ofContext(BuildContext context) =>
      of(MediaQuery.sizeOf(context).width);
}
