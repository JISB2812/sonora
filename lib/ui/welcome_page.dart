import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/device_form.dart';
import '../core/library.dart';
import '../core/settings.dart';

/// Bienvenida de primer uso: perfil, color y géneros favoritos.
class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage>
    with SingleTickerProviderStateMixin {
  final _pages = PageController();
  final _name = TextEditingController();
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..repeat();
  int _page = 0;
  final Set<String> _genres = {};

  @override
  void initState() {
    super.initState();
    final lib = context.read<Library>();
    _name.text = lib.profiles.isNotEmpty ? lib.profiles.first.name : '';
    if (_name.text == 'Yo') _name.text = '';
  }

  @override
  void dispose() {
    _anim.dispose();
    _pages.dispose();
    _name.dispose();
    super.dispose();
  }

  void _next() {
    if (_page < 3) {
      _pages.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finish();
    }
  }

  void _finish() {
    final lib = context.read<Library>();
    final s = context.read<Settings>();
    final p = lib.profiles.first;
    if (_name.text.trim().isNotEmpty) lib.renameProfile(p, _name.text);
    lib.setProfileColor(p, s.accent);
    s.setGenres(_genres.toList());
    lib.selectProfile(p);
    s.finishOnboarding();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final accent = Color(s.accent);
    return Scaffold(
      body: AnimatedBuilder(
        animation: _anim,
        builder: (context, child) => Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-1 + _anim.value * 2, -1),
              end: Alignment(1 - _anim.value * 2, 1),
              colors: [
                accent.withValues(alpha: 0.45),
                Colors.black,
                Colors.black,
              ],
            ),
          ),
          child: child,
        ),
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: PageView(
                  controller: _pages,
                  physics: const NeverScrollableScrollPhysics(),
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    _intro(accent),
                    _profileStep(),
                    _colorStep(s),
                    _genresStep(accent),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: Row(
                  children: [
                    for (var i = 0; i < 4; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        margin: const EdgeInsets.only(right: 6),
                        width: i == _page ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == _page ? accent : Colors.white24,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    const Spacer(),
                    if (_page > 0)
                      TextButton(
                        onPressed: () => _pages.previousPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                        ),
                        child: const Text('Atrás'),
                      ),
                    const SizedBox(width: 8),
                    FilledButton(
                      autofocus: true,
                      onPressed: _next,
                      child: Text(
                        _page == 0
                            ? 'Empezar'
                            : _page == 3
                            ? 'Listo'
                            : 'Siguiente',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _step(String title, String subtitle, Widget child) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 16, color: Colors.white70),
            ),
            const SizedBox(height: 32),
            child,
          ],
        ),
      ),
    ),
  );

  Widget _intro(Color accent) => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.6, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.5),
                    blurRadius: 40,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(30),
                child: Image.asset('assets/logo.png', semanticLabel: 'Sonora'),
              ),
            ),
          ),
          const SizedBox(height: 32),
          const Text(
            'Sonora',
            style: TextStyle(fontSize: 48, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const Text(
            'Tu música. Sin anuncios, sin cuentas, sin rastreo.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, color: Colors.white70),
          ),
          const SizedBox(height: 24),
          // Bienvenida en 3 frases (plan 2 · 11.28): qué hace, para quién, dónde.
          // En la TV, en cambio, cómo se usa el control (11.46).
          for (final (icon, line)
              in DeviceInfo.form == DeviceForm.tv
                  ? tvRemoteHints
                  : const [
                      (
                        Icons.search,
                        'Buscá cualquier canción y suena al instante.',
                      ),
                      (
                        Icons.people_outline,
                        'Un perfil por persona, cada uno con su música.',
                      ),
                      (
                        Icons.cast,
                        'Pasá la música a la TV o la PC con un toque.',
                      ),
                    ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 24),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 20, color: accent),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(line, style: const TextStyle(fontSize: 15)),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  Widget _profileStep() => _step(
    '¿Cómo te llamás?',
    'Vamos a crear tu perfil. Después podés sumar uno para cada persona de la casa.',
    TextField(
      controller: _name,
      style: const TextStyle(fontSize: 24),
      decoration: const InputDecoration(
        hintText: 'Tu nombre',
        border: OutlineInputBorder(),
      ),
      onSubmitted: (_) => _next(),
    ),
  );

  Widget _colorStep(Settings s) => _step(
    'Elegí tu color',
    'Se usa en toda la app. Lo podés cambiar cuando quieras en Ajustes → Personalización.',
    Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        for (final c in accentChoices)
          InkWell(
            onTap: () => s.setAccent(c),
            customBorder: const CircleBorder(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: Color(c),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white,
                  width: s.accent == c ? 4 : 0,
                ),
              ),
              child: s.accent == c
                  ? const Icon(Icons.check, color: Colors.black)
                  : null,
            ),
          ),
      ],
    ),
  );

  Widget _genresStep(Color accent) => _step(
    '¿Qué te gusta escuchar?',
    'Elegí algunos géneros para armar tu Inicio.',
    Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final g in genreChoices)
          FilterChip(
            label: Text(g),
            selected: _genres.contains(g),
            selectedColor: accent.withValues(alpha: 0.35),
            onSelected: (v) =>
                setState(() => v ? _genres.add(g) : _genres.remove(g)),
          ),
      ],
    ),
  );
}

/// Cómo se usa el control remoto, para la bienvenida en la TV (11.46).
const tvRemoteHints = [
  (Icons.open_with, 'Moverte: las flechas del control.'),
  (Icons.radio_button_checked, 'Elegir: OK, el botón del centro.'),
  (Icons.arrow_back, 'Volver: el botón Atrás.'),
  (Icons.music_note, 'Ver lo que suena: Menú o Info.'),
];
