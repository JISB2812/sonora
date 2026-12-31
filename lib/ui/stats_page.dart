import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'kit/components.dart';

import '../core/library.dart';
import '../core/session_summary.dart';
import '../core/story.dart';
import 'artist_page.dart';

class StatsPage extends StatelessWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<Library>();
    final top = lib.topArtists.take(10).toList();
    final max = top.isEmpty ? 1 : lib.artistPlays[top.first]!;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            _Stat('Reproducciones', '${lib.totalPlays}'),
            const SizedBox(width: 12),
            _Stat('Artistas', '${lib.artistPlays.length}'),
            const SizedBox(width: 12),
            _Stat('Favoritas', '${lib.favorites.length}'),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _Stat('Tiempo escuchado', fmtListen(lib.listenSec)),
            const SizedBox(width: 12),
            _Stat('Saltadas', '${lib.skips}'),
            const SizedBox(width: 12),
            _Stat('No cargaron', '${lib.loadErrors}'),
          ],
        ),
        if (lib.current case final p?)
          if (ListenSession.last(lib.db.recentPlays(p.id, limit: 300))
              case final s?)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.timelapse),
                title: const Text('Tu última sesión'),
                subtitle: Text(s.describe(DateTime.now())),
              ),
            ),
        const SizedBox(height: 16),
        _Story(lib),
        _Achievements(lib.totalPlays),
        const SizedBox(height: 24),
        _YearChart(lib),
        const SizedBox(height: 24),
        Text(
          'Tus artistas más escuchados',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        if (top.isEmpty)
          const Text('Todavía no hay datos: escuchá algo de música.'),
        for (final (i, a) in top.indexed)
          InkWell(
            onTap: () => openArtist(context, a),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: lib.artistPlays[a]! / max,
                            minHeight: 6,
                            color: scheme.primary,
                            backgroundColor: scheme.surfaceContainerHighest,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('${lib.artistPlays[a]}'),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Tus números contados en frases (plan 2 · 11.39).
class _Story extends StatelessWidget {
  const _Story(this.lib);
  final Library lib;

  @override
  Widget build(BuildContext context) {
    final lines = Story.statsLines(
      plays: lib.totalPlays,
      listenSec: lib.listenSec,
      topArtists: [
        for (final a in lib.topArtists.take(10)) (a, lib.artistPlays[a] ?? 0),
      ],
      favorites: lib.favorites.length,
      skips: lib.skips,
    );
    if (lines.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tu música en frases', style: t.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      size: 16,
                      color: t.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(l)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: CountUp(
                value,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    ),
  );
}

/// Logros por cantidad de canciones escuchadas.
class _Achievements extends StatelessWidget {
  const _Achievements(this.plays);
  final int plays;

  static const _goals = [
    (10, '🎧', 'Primeros pasos'),
    (100, '🎶', 'Oído fino'),
    (500, '🔥', 'Fan de verdad'),
    (1000, '🏆', 'Mil canciones'),
    (5000, '💎', 'Leyenda de Sonora'),
  ];

  @override
  Widget build(BuildContext context) {
    final next = _goals.where((g) => plays < g.$1).firstOrNull;
    final got = _goals.where((g) => plays >= g.$1).toList();
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              got.isEmpty
                  ? 'Tu primer logro llega a las 10 canciones'
                  : '¡Ya escuchaste ${got.last.$1 >= 1000 ? '${got.last.$1 ~/ 1000}.000' : got.last.$1} canciones! ${got.last.$2}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final g in _goals)
                  Chip(
                    avatar: Text(plays >= g.$1 ? g.$2 : '🔒'),
                    label: Text(g.$3),
                    backgroundColor: plays >= g.$1
                        ? scheme.primaryContainer
                        : null,
                  ),
              ],
            ),
            if (next != null) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(value: plays / next.$1),
              const SizedBox(height: 4),
              Text(
                'Faltan ${next.$1 - plays} para "${next.$3}"',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Tu año en música: reproducciones por mes del año actual.
class _YearChart extends StatelessWidget {
  const _YearChart(this.lib);
  final Library lib;

  static const _months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  static const _m = [
    'E',
    'F',
    'M',
    'A',
    'M',
    'J',
    'J',
    'A',
    'S',
    'O',
    'N',
    'D',
  ];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final data = lib.playsByMonth(now.year);
    final total = data.fold<int>(0, (a, b) => a + b);
    final max = data.fold<int>(1, (a, b) => b > a ? b : a);
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tu ${now.year} en música',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          total == 0
              ? 'Desde esta versión contamos tus escuchas de cada mes.'
              : '$total canciones · ${fmtListen(lib.yearSec['${now.year}'] ?? 0)} escuchando',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
        if (total > 0) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (lib.topArtistOf(now.year) case final a?)
                Chip(
                  avatar: const Icon(Icons.star, size: 18),
                  label: Text('Tu artista del año: $a'),
                ),
              Chip(
                avatar: const Icon(Icons.calendar_month, size: 18),
                label: Text('Tu mejor mes: ${_months[data.indexOf(max)]}'),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        SizedBox(
          height: 120,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, v) in data.indexed)
                Expanded(
                  child: Tooltip(
                    message: '$v',
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: v / max),
                          duration: Duration(milliseconds: 500 + 40 * i),
                          curve: Curves.easeOutCubic,
                          builder: (_, f, _) => Container(
                            height: 4 + 90 * f,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: i == now.month - 1
                                  ? scheme.primary
                                  : scheme.primary.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _m[i],
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "3 h 25 min" / "12 min".
String fmtListen(int sec) {
  final h = sec ~/ 3600, m = (sec % 3600) ~/ 60;
  if (h == 0) return '$m min';
  return '$h h $m min';
}
