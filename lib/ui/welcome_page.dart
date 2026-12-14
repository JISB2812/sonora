import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.6, end: 1),
          duration: const Duration(milliseconds: 900),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [accent, accent.withValues(alpha: 0.4)],
              ),
              boxShadow: [
                BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 40),
              ],
            ),
            child: const Icon(Icons.graphic_eq, size: 64, color: Colors.white),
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
      ],
    ),
  );

  Widget _profileStep() => _step(
    '¿Cómo te llamas?',
    'Crearemos tu perfil. Luego puedes añadir uno para cada persona de la casa.',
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
    'Elige tu color',
    'Se usa en toda la app. Lo puedes cambiar cuando quieras en Ajustes → Personalización.',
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
    'Elige algunos géneros para armar tu Inicio.',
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
