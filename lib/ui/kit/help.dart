import 'package:flutter/material.dart';

/// Botón «?» con una ayuda corta (plan 2 · 01.51): hasta tres renglones
/// para pantallas con muchos controles, sin salir de ellas.
class HelpButton extends StatelessWidget {
  const HelpButton(this.title, this.lines, {super.key});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Ayuda: $title',
    icon: const Icon(Icons.help_outline),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(l),
              ),
          ],
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Entendido'),
          ),
        ],
      ),
    ),
  );
}

/// Ayudas de cada pantalla, en un solo lugar para revisarlas juntas.
abstract final class Helps {
  static const sound = HelpButton('Sonido', [
    'Automático ajusta el ecualizador a cada canción; elegí un estilo si '
        'preferís uno fijo.',
    'Dónde escuchás (audífonos, parlante, auto) corrige el sonido para ese '
        'equipo.',
    'El ajuste fino de 10 bandas pasa a Personalizado en cuanto movés una.',
  ]);

  static const party = HelpButton('Modo fiesta', [
    'Tus invitados escanean el código con la cámara del celular, sin '
        'instalar nada.',
    'Tienen que estar en tu misma Wi-Fi; desde internet no se puede entrar.',
    'Cada uno puede pedir una canción cada 15 segundos y entran a la cola '
        'en orden.',
  ]);
}
