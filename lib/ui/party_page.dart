import 'package:flutter/material.dart';

import 'kit/help.dart';

import 'package:provider/provider.dart';

import '../core/connect_service.dart';
import '../core/party.dart';
import '../core/qr.dart';

/// Modo fiesta (plan 2 · 01.29): QR para los invitados y lo que van pidiendo.
class PartyPage extends StatelessWidget {
  const PartyPage({super.key});

  static void open(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const PartyPage()));

  @override
  Widget build(BuildContext context) {
    final party = context.watch<PartyService>();
    final connect = context.watch<ConnectService>();
    final ip = connect.myIp;
    final port = connect.serverPort;
    final ready = ip.isNotEmpty && port > 0;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Modo fiesta'),
        actions: const [Helps.party],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Tus invitados suman canciones a la cola desde su celular, sin '
            'instalar nada. Tienen que estar en la misma Wi-Fi.',
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            title: const Text('Recibir pedidos'),
            subtitle: Text(
              party.on
                  ? 'Abierta: cada vez que la abrís cambia el código'
                  : 'Cerrada',
            ),
            value: party.on,
            onChanged: (v) => v ? party.start() : party.stop(),
          ),
          if (party.on && !ready)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Conectá este equipo a la Wi-Fi para mostrar el código.',
              ),
            ),
          if (party.on && ready) ...[
            const SizedBox(height: 8),
            Center(
              child: ColoredBox(
                color: Colors.white,
                child: SizedBox.square(
                  dimension: 260,
                  child: QrView(
                    text: party.url(ip, port),
                    semanticLabel:
                        'Código para pedir canciones: ${party.url(ip, port)}',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                'Escaneá con la cámara del celular',
                style: theme.textTheme.titleMedium,
              ),
            ),
            Center(
              child: SelectableText(
                party.url(ip, port),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
          if (party.requests.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Pedidos (${party.requests.length})',
              style: theme.textTheme.titleMedium,
            ),
            for (final r in party.requests)
              ListTile(
                leading: const Icon(Icons.celebration_outlined),
                title: Text(r.track.title),
                subtitle: Text('${r.track.artist} · pidió ${r.who}'),
              ),
          ],
        ],
      ),
    );
  }
}

/// Dibuja un código QR con su margen (negro sobre el fondo que tenga atrás,
/// que tiene que ser blanco).
class QrView extends StatelessWidget {
  const QrView({super.key, required this.text, this.semanticLabel});

  final String text;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticLabel,
    image: true,
    child: CustomPaint(
      painter: _QrPainter(QrCode.encode(text)),
      size: Size.infinite,
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.qr);
  final QrCode qr;

  @override
  void paint(Canvas canvas, Size size) {
    // Con el margen blanco de 4 módulos que piden los lectores.
    final cell = size.shortestSide / (qr.size + 8);
    final pad = 4 * cell;
    final paint = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var y = 0; y < qr.size; y++) {
      for (var x = 0; x < qr.size; x++) {
        if (qr.dark(x, y)) {
          canvas.drawRect(
            Rect.fromLTWH(
              pad + x * cell,
              pad + y * cell,
              cell + 0.5,
              cell + 0.5,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) =>
      old.qr.size != qr.size || !identical(old.qr, qr);
}
