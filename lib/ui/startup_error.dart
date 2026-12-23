import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/diag.dart';

/// Se muestra si Sonora no pudo arrancar: antes quedaba abierta sin ventana.
class StartupErrorApp extends StatefulWidget {
  const StartupErrorApp({
    required this.error,
    required this.onRetry,
    this.onReset,
    super.key,
  });

  final Object error;
  final Future<void> Function() onRetry;

  /// Aparta los datos guardados y vuelve a intentar.
  final Future<void> Function()? onReset;

  @override
  State<StartupErrorApp> createState() => _StartupErrorAppState();
}

class _StartupErrorAppState extends State<StartupErrorApp> {
  bool _busy = false;
  bool _copied = false;

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    await f();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFFF5A5F),
          brightness: Brightness.dark,
        ),
      ),
      home: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.build_circle_outlined, size: 56),
                  const SizedBox(height: 16),
                  const Text(
                    'Sonora no pudo arrancar',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Probá de nuevo. Si sigue igual, podés abrirla como '
                    'recién instalada: tus datos se apartan, no se borran.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  SelectableText(
                    Diag.sanitize('${widget.error}'),
                    maxLines: 6,
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (_busy)
                    const CircularProgressIndicator()
                  else
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton(
                          autofocus: true,
                          onPressed: () => _run(widget.onRetry),
                          child: const Text('Reintentar'),
                        ),
                        if (widget.onReset != null)
                          OutlinedButton(
                            onPressed: () => _run(widget.onReset!),
                            child: const Text('Abrir como nueva'),
                          ),
                        TextButton(
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(
                                text: '${widget.error}\n\n${Diag.dump()}',
                              ),
                            );
                            if (mounted) setState(() => _copied = true);
                          },
                          child: Text(_copied ? 'Copiado' : 'Copiar detalle'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
