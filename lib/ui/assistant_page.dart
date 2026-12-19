import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/assistant.dart';
import '../core/library.dart';
import '../core/music_source.dart';
import '../core/player_controller.dart';
import '../core/settings.dart';
import 'settings_page.dart' show AssistantSettings;
import 'widgets.dart';

void openAssistant(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const AssistantPage()));

/// "Pedile a la IA": describe lo que quieres escuchar y Gemini arma la lista.
class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key});

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;
  String _status = 'Armando tu lista…';
  AssistantResult? _result;

  static const _ideas = [
    'Algo para entrenar con mucha energía',
    'Baladas en español de los 90',
    'Música tranquila para estudiar',
    'Lo mejor del reggaetón viejo',
    'Canciones para un asado con la familia',
    'Rock en inglés para manejar de noche',
    'Poné mis favoritos',
    'Pausa y apágate en 20 minutos',
    'Arma una lista para cocinar y guárdala',
  ];

  Future<void> _ask([String? text]) async {
    final q = (text ?? _ctrl.text).trim();
    if (q.isEmpty || _busy) return;
    _ctrl.text = q;
    final s = context.read<Settings>();
    final lib = context.read<Library>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final src = context.read<MusicSource>();
      final r = await MusicAssistant(src).ask(
        q,
        apiKey: s.geminiKey,
        host: AppAssistantHost(context.read<PlayerController>(), lib, src),
        playlists: [for (final p in lib.playlists) p.name],
        topArtists: lib.topArtists,
        genres: s.genres,
        recent: lib.history.take(10).toList(),
        onStatus: (st) {
          if (mounted) setState(() => _status = st);
        },
      );
      if (!mounted) return;
      setState(() => _result = r);
      if (r.tracks.isNotEmpty) {
        context.read<PlayerController>().playList(r.tracks);
      } else if (r.done.isEmpty && r.message.isEmpty) {
        setState(() => _error = 'No encontré esas canciones. Probá otra idea.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Pedile a la IA')),
      body: s.geminiKey.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: const [AssistantSettings()],
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: _ctrl,
                  autofocus: true,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _ask,
                  decoration: InputDecoration(
                    hintText: '¿Qué querés escuchar?',
                    prefixIcon: const Icon(Icons.auto_awesome),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    suffixIcon: _busy
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : IconButton(
                            tooltip: 'Enviar',
                            icon: const Icon(Icons.send),
                            onPressed: _ask,
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final i in _ideas)
                      ActionChip(label: Text(i), onPressed: () => _ask(i)),
                  ],
                ),
                if (_busy) ...[
                  const SizedBox(height: 24),
                  Center(child: Text(_status)),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(_error!, style: TextStyle(color: scheme.error)),
                ],
                if (_result != null &&
                    _result!.tracks.isEmpty &&
                    (_result!.done.isNotEmpty ||
                        _result!.message.isNotEmpty)) ...[
                  const SizedBox(height: 20),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.auto_awesome),
                      title: Text(
                        [
                          ..._result!.done,
                          _result!.message,
                        ].where((x) => x.isNotEmpty).join('\n'),
                      ),
                    ),
                  ),
                ],
                if (_result != null && _result!.tracks.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _result!.title,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            if (_result!.message.isNotEmpty)
                              Text(_result!.message),
                            for (final d in _result!.done) Text(d),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () => context
                            .read<PlayerController>()
                            .playList(_result!.tracks),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Reproducir'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final (i, t) in _result!.tracks.indexed)
                    TrackTile(
                      track: t,
                      onTap: () => context.read<PlayerController>().playList(
                        _result!.tracks,
                        start: i,
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}
