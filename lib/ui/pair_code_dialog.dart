import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/connect_service.dart';
import '../core/pair_code.dart';

/// Si [d] pide un código, lo pregunta. Falso si la persona desiste.
Future<bool> enterCode(BuildContext context, RemoteDevice d) async {
  final c = context.read<ConnectService>();
  if (!await c.needsCode(d)) return true;
  if (!context.mounted) return false;
  return await showDialog<bool>(
        context: context,
        builder: (_) => _EnterCodeDialog(c, d),
      ) ??
      false;
}

class _EnterCodeDialog extends StatefulWidget {
  const _EnterCodeDialog(this.connect, this.device);
  final ConnectService connect;
  final RemoteDevice device;

  @override
  State<_EnterCodeDialog> createState() => _EnterCodeDialogState();
}

class _EnterCodeDialogState extends State<_EnterCodeDialog> {
  final _text = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy || _text.text.length != 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      if (await widget.connect.sendCode(widget.device, _text.text)) {
        if (mounted) Navigator.pop(context, true);
        return;
      }
      error =
          'No es ese código. Fijate en la pantalla de ${widget.device.name}';
    } catch (e) {
      error = '$e'.replaceFirst('Exception: ', '');
    }
    if (!mounted) return;
    _text.clear();
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const Icon(Icons.pin_outlined),
    title: Text('Código de ${widget.device.name}'),
    content: TextField(
      controller: _text,
      autofocus: true,
      enabled: !_busy,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      maxLength: 6,
      style: const TextStyle(fontSize: 28, letterSpacing: 8),
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        counterText: '',
        helperText: 'Escribí el código que aparece allí. Se pide una sola vez',
        helperMaxLines: 2,
        errorText: _error,
        errorMaxLines: 3,
      ),
      onChanged: (_) => _send(),
      onSubmitted: (_) => _send(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancelar'),
      ),
    ],
  );
}

/// El código, grande, en el equipo al que se quiere entrar.
class ShowCodeDialog extends StatefulWidget {
  const ShowCodeDialog(this.connect, {super.key});
  final ConnectService connect;

  @override
  State<ShowCodeDialog> createState() => _ShowCodeDialogState();
}

class _ShowCodeDialogState extends State<ShowCodeDialog> {
  late PairCode _code = widget.connect.showCode.value!;

  @override
  void initState() {
    super.initState();
    widget.connect.showCode.addListener(_changed);
  }

  @override
  void dispose() {
    widget.connect.showCode.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final c = widget.connect.showCode.value;
    if (c != null) {
      setState(() => _code = c);
    } else if (ModalRoute.of(context)?.isCurrent ?? false) {
      // Ya lo escribieron, o venció.
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const Icon(Icons.pin_outlined),
    title: Text('${_code.name} quiere conectarse'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Escribí este código en ese equipo:'),
        const SizedBox(height: 12),
        FittedBox(
          child: Text(
            _code.spaced,
            semanticsLabel: _code.code.split('').join(' '),
            style: TextStyle(
              fontSize: 56,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.primary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        autofocus: true,
        onPressed: () => Navigator.pop(context),
        child: const Text('No permitir'),
      ),
    ],
  );
}
