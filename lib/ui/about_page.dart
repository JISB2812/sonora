import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/updater.dart' show appVersion, kBuild;

/// Plataforma en palabras, para «Acerca de».
String platformName() {
  if (kIsWeb) return 'Web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'Android',
    TargetPlatform.windows => 'Windows',
    TargetPlatform.iOS => 'iOS',
    TargetPlatform.macOS => 'macOS',
    TargetPlatform.linux => 'Linux',
    TargetPlatform.fuchsia => 'Fuchsia',
  };
}

/// Pantalla «Acerca de» con la marca (plan 2 · 02.60).
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final version = [
      if (appVersion.isNotEmpty) 'Versión $appVersion',
      kBuild == 0 ? 'compilación local' : 'build $kBuild',
      platformName(),
    ].join(' · ');
    return Scaffold(
      appBar: AppBar(title: const Text('Acerca de Sonora')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Image.asset(
                'assets/logo.png',
                width: 128,
                height: 128,
                semanticLabel: 'Logo de Sonora',
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Sonora',
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            version,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: muted),
          ),
          const SizedBox(height: 24),
          const Text(
            'Tu música en el celular, la TV y la PC, con tus listas, tu '
            'historial y tus favoritas en todos lados, sin crear cuentas.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          Center(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.article_outlined),
              label: const Text('Licencias de código abierto'),
              onPressed: () => showLicensePage(
                context: context,
                applicationName: 'Sonora',
                applicationVersion: version,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
