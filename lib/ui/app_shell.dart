import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/device_form.dart';
import '../core/connect_service.dart';
import '../core/diag.dart';
import '../core/music_source.dart';
import '../core/platform.dart';
import '../core/mini_window.dart';
import '../core/net_status.dart';
import '../core/settings.dart';
import 'player_skins.dart' show SkinOpts, SkinBackground;
import '../core/updater.dart';
import '../core/player_controller.dart';
import 'home_page.dart';
import 'library_tabs.dart';
import 'player_bar.dart';
import 'radio_podcasts_page.dart';
import 'search_page.dart';
import 'settings_page.dart';
import 'widgets.dart';

/// Pestaña activa; otras pantallas (como Inicio) pueden cambiarla.
final shellTab = ValueNotifier<int>(0);

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int get _tab => shellTab.value;

  void _onTab() => setState(() {});

  @override
  void initState() {
    super.initState();
    shellTab.addListener(_onTab);
    _connect = context.read<ConnectService>()
      ..pending.addListener(_onConnectRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) => _whatsNew());
    _updater = context.read<Updater>()..addListener(_onUpdate);
    if (!kIsWeb && isAndroid) {
      _links = AppLinks().uriLinkStream.listen(_openLink, onError: (_) {});
    }
  }

  StreamSubscription<Uri>? _links;
  late final Updater _updater;
  bool _updateShown = false;

  /// Windows: avisar una vez cuando la nueva versión está lista.
  void _onUpdate() {
    if (_updater.status != UpdateStatus.ready || _updateShown || !mounted) {
      return;
    }
    _updateShown = true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 20),
        content: Text('Hay una versión nueva (build ${_updater.latestBuild}).'),
        action: SnackBarAction(
          label: 'Instalar y reiniciar',
          onPressed: _updater.installWindowsNow,
        ),
      ),
    );
  }

  /// Enlace de YouTube / YouTube Music abierto con Sonora: lo reproduce.
  Future<void> _openLink(Uri u) async {
    final id = MusicSource.videoIdFromLink(u);
    if (id == null) return;
    Diag.log('enlace entrante: $id');
    final m = ScaffoldMessenger.of(context);
    m.showSnackBar(
      const SnackBar(content: Text('Abriendo la canción compartida…')),
    );
    final t = await context.read<MusicSource>().trackById(id);
    if (!mounted) return;
    await context.read<PlayerController>().playTrack(t);
  }

  /// "Novedades": una vez por versión nueva, con las notas de la Release.
  Future<void> _whatsNew() async {
    final s = context.read<Settings>();
    if (kBuild <= 0 || s.lastSeenBuild >= kBuild) return;
    // Instalación nueva (primer uso hace menos de 1 h): nada que contar.
    final fresh =
        DateTime.now().millisecondsSinceEpoch - s.firstRun <
        const Duration(hours: 1).inMilliseconds;
    s.markBuildSeen(kBuild);
    if (fresh) return;
    final notes = await Updater.notesFor(kBuild);
    if (notes == null || !mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.celebration_outlined),
        title: const Text('Novedades de esta versión'),
        content: SingleChildScrollView(
          child: Text(notes.replaceAll(RegExp(r'^#+\s*', multiLine: true), '')),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('¡Genial!'),
          ),
        ],
      ),
    );
  }

  late final ConnectService _connect;

  /// Otro equipo pide controlar este: preguntar (se niega solo a los 30 s).
  bool _askOpen = false;

  void _onConnectRequest() {
    final r = _connect.pending.value;
    if (!mounted) return;
    if (r == null) {
      // Venció el plazo con el diálogo abierto: cerrarlo.
      if (_askOpen) Navigator.of(context).pop();
      return;
    }
    _askOpen = true;
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(r.purpose == 'sync' ? Icons.sync : Icons.cast_connected),
        title: Text(
          r.purpose == 'sync'
              ? '¿Vincular con ${r.name}?'
              : '¿Permitir que ${r.name} controle este equipo?',
        ),
        content: Text(
          r.purpose == 'sync'
              ? 'Los dos equipos tendrán el mismo historial, favoritos, listas y artistas que sigues. Se actualizan solos cuando están en la misma Wi-Fi.'
              : 'Podrá elegir qué suena aquí. Solo se pregunta la primera vez.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No permitir'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(r.purpose == 'sync' ? 'Vincular' : 'Permitir'),
          ),
        ],
      ),
    ).then((ok) {
      _askOpen = false;
      r.reply(ok ?? false);
    });
  }

  @override
  void dispose() {
    _links?.cancel();
    _updater.removeListener(_onUpdate);
    _connect.pending.removeListener(_onConnectRequest);
    shellTab.removeListener(_onTab);
    super.dispose();
  }

  static const _dests = [
    (Icons.home_outlined, 'Inicio'),
    (Icons.search, 'Buscar'),
    (Icons.library_music_outlined, 'Biblioteca'),
    (Icons.radio, 'Radio'),
    (Icons.settings_outlined, 'Ajustes'),
  ];

  Widget _page() => switch (_tab) {
    0 => const HomePage(),
    1 => const SearchPage(),
    2 => const LibraryTabs(),
    3 => const RadioPodcastsPage(),
    _ => const SettingsPage(),
  };

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    // TV y tablet: barra lateral (más cómoda con el control remoto y en
    // pantallas grandes); celular: barra inferior.
    context.select<Settings, String>((s) => s.deviceForm);
    final form = DeviceInfo.form;
    final wide =
        form == DeviceForm.tv ||
        MediaQuery.sizeOf(context).width >=
            (form == DeviceForm.tablet ? 600 : 760);

    // Teclas multimedia (teclado de PC y control remoto de TV).
    final shortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.mediaPlayPause):
          player.togglePlay,
      const SingleActivator(LogicalKeyboardKey.mediaPlay): player.play,
      const SingleActivator(LogicalKeyboardKey.mediaPause): player.pause,
      const SingleActivator(LogicalKeyboardKey.mediaTrackNext): player.next,
      const SingleActivator(LogicalKeyboardKey.mediaTrackPrevious):
          player.previous,
      const SingleActivator(LogicalKeyboardKey.mediaFastForward): () =>
          player.seekRelative(10),
      const SingleActivator(LogicalKeyboardKey.mediaRewind): () =>
          player.seekRelative(-10),
      // Teclado de PC.
      const SingleActivator(LogicalKeyboardKey.space): player.togglePlay,
      const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
          player.next,
      const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
          player.previous,
      const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true): () =>
          player.seekRelative(10),
      const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true): () =>
          player.seekRelative(-10),
      const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
          shellTab.value = 1,
      const SingleActivator(LogicalKeyboardKey.keyL, control: true): () =>
          shellTab.value = 2,
      // Control remoto: Info / Menú / Guía abren lo que está sonando.
      const SingleActivator(LogicalKeyboardKey.info): () =>
          _openPlaying(context),
      const SingleActivator(LogicalKeyboardKey.contextMenu): () =>
          _openPlaying(context),
      const SingleActivator(LogicalKeyboardKey.guide): () =>
          _openPlaying(context),
      const SingleActivator(LogicalKeyboardKey.keyP, control: true): () =>
          _openPlaying(context),
      const SingleActivator(LogicalKeyboardKey.f1): () =>
          _shortcutsHelp(context),
      const CharacterActivator('?'): () => _shortcutsHelp(context),
      for (final (i, k) in const [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit5,
      ].indexed)
        SingleActivator(k, alt: true): () => shellTab.value = i,
    };

    final body = Column(
      children: [
        const OfflineBanner(),
        Expanded(child: FocusTraversalGroup(child: _page())),
        const PlayerBar(),
      ],
    );

    return ValueListenableBuilder<bool>(
      valueListenable: MiniWindow.active,
      builder: (context, mini, child) => mini
          ? CallbackShortcuts(
              bindings: shortcuts,
              child: const Focus(autofocus: true, child: MiniPlayerView()),
            )
          : child!,
      child: _full(context, shortcuts, body, wide),
    );
  }

  void _openPlaying(BuildContext context) {
    if (context.read<PlayerController>().current != null) {
      openNowPlaying(context);
    }
  }

  Widget _full(
    BuildContext context,
    Map<ShortcutActivator, VoidCallback> shortcuts,
    Widget body,
    bool wide,
  ) {
    final skin = context.select<Settings, SkinOpts?>(
      (s) => s.appSkin && s.playerSkin != 'original' ? SkinOpts.of(s) : null,
    );
    final dim = context.select<Settings, double>((s) => s.skinDim);
    final scaffold = Scaffold(
      backgroundColor: skin == null ? null : Colors.transparent,
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  FocusTraversalGroup(
                    child: NavigationRail(
                      selectedIndex: _tab,
                      onDestinationSelected: (i) => shellTab.value = i,
                      labelType: NavigationRailLabelType.all,
                      leading: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: SonoraLogo(size: 40),
                      ),
                      destinations: [
                        for (final d in _dests)
                          NavigationRailDestination(
                            icon: Icon(d.$1),
                            label: Text(d.$2),
                          ),
                      ],
                      // Con el control remoto la barra de abajo queda lejos:
                      // "Sonando" en la barra lateral abre el reproductor.
                      trailing: const _RailNowPlaying(),
                    ),
                  ),
                  Expanded(child: body),
                ],
              )
            : body,
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => shellTab.value = i,
              destinations: [
                for (final d in _dests)
                  NavigationDestination(icon: Icon(d.$1), label: d.$2),
              ],
            ),
    );
    return CallbackShortcuts(
      bindings: shortcuts,
      child: Focus(
        skipTraversal: true,
        canRequestFocus: false,
        onKeyEvent: _dpad,
        child: _skinned(scaffold, skin, dim),
      ),
    );
  }

  /// Control remoto: si la flecha no encuentra a dónde ir dentro de la
  /// sección (pasa al cruzar la barra lateral, el contenido y el
  /// reproductor de abajo), se elige el elemento más cercano en esa
  /// dirección en toda la pantalla.
  KeyEventResult _dpad(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final dir = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => TraversalDirection.left,
      LogicalKeyboardKey.arrowRight => TraversalDirection.right,
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      _ => null,
    };
    final cur = FocusManager.instance.primaryFocus;
    if (dir == null || cur == null || cur.context == null) {
      return KeyEventResult.ignored;
    }
    // Campos de texto y deslizadores usan las flechas para sí mismos.
    if (cur.context!.widget is EditableText) return KeyEventResult.ignored;
    if (cur.focusInDirection(dir)) return KeyEventResult.handled;
    final scope = cur.nearestScope;
    if (scope == null) return KeyEventResult.ignored;
    final from = cur.rect;
    FocusNode? best;
    var bestScore = double.infinity;
    for (final n in scope.traversalDescendants) {
      if (n == cur || !n.canRequestFocus || n.context == null) continue;
      final r = n.rect;
      if (r.isEmpty) continue;
      final (gap, off) = switch (dir) {
        TraversalDirection.left => (
          from.left - r.right,
          r.center.dy - from.center.dy,
        ),
        TraversalDirection.right => (
          r.left - from.right,
          r.center.dy - from.center.dy,
        ),
        TraversalDirection.up => (
          from.top - r.bottom,
          r.center.dx - from.center.dx,
        ),
        TraversalDirection.down => (
          r.top - from.bottom,
          r.center.dx - from.center.dx,
        ),
      };
      if (gap < -4) continue; // no está en esa dirección
      final score = gap + off.abs() * 2;
      if (score < bestScore) {
        bestScore = score;
        best = n;
      }
    }
    if (best == null) return KeyEventResult.ignored;
    best.requestFocus();
    Scrollable.maybeOf(best.context!)?.position.ensureVisible(
      best.context!.findRenderObject()!,
      alignment: 0.5,
      duration: const Duration(milliseconds: 200),
    );
    return KeyEventResult.handled;
  }

  Widget _skinned(Widget scaffold, SkinOpts? skin, double dim) {
    return skin == null
        ? scaffold
        : Stack(
            fit: StackFit.expand,
            children: [
              // Fondo animado del estilo, más tranquilo y oscurecido
              // para que se lea bien todo encima.
              RepaintBoundary(
                child: SkinBackground(skin.calm, key: ValueKey(skin.skin.id)),
              ),
              ColoredBox(
                color: (skin.light ? Colors.white : Colors.black).withValues(
                  alpha: skin.light ? dim * 0.7 : dim,
                ),
              ),
              scaffold,
            ],
          );
  }
}

/// Aviso fijo cuando no hay internet, con acceso a las descargas.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final net = context.watch<NetStatus>();
    final cs = Theme.of(context).colorScheme;
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      child: net.online
          ? const SizedBox(width: double.infinity)
          : Material(
              color: cs.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                child: Row(
                  children: [
                    Icon(Icons.cloud_off, color: cs.onTertiaryContainer),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Sin conexión. Puedes escuchar tus descargas.',
                        style: TextStyle(color: cs.onTertiaryContainer),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        LibraryTabs.jump.value = 3;
                        shellTab.value = 2;
                      },
                      child: const Text('Descargas'),
                    ),
                    TextButton(
                      onPressed: net.checking ? null : net.check,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

void _shortcutsHelp(BuildContext context) {
  const keys = [
    ('Espacio', 'Reproducir / pausar'),
    ('Ctrl + → / ←', 'Siguiente / anterior'),
    ('Shift + → / ←', 'Adelantar / retroceder 10 s'),
    ('Ctrl + F', 'Buscar'),
    ('Ctrl + L', 'Biblioteca'),
    ('Alt + 1…5', 'Ir a cada pestaña'),
    ('F1 o ?', 'Ver esta ayuda'),
  ];
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Atajos de teclado'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (k, v) in keys)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: SizedBox(
                width: 110,
                child: Text(
                  k,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              title: Text(v),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Listo'),
        ),
      ],
    ),
  );
}

/// Logo de la app (audífonos hechos de notas).
class SonoraLogo extends StatelessWidget {
  const SonoraLogo({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.22),
    child: Image.asset(
      'assets/logo.png',
      width: size,
      height: size,
      semanticLabel: 'Sonora',
    ),
  );
}

/// Vista compacta para la ventana mini de Windows.
class MiniPlayerView extends StatelessWidget {
  const MiniPlayerView({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerController>();
    final t = p.current;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: GestureDetector(
        onDoubleTap: MiniWindow.exit,
        child: Row(
          children: [
            if (t != null)
              Padding(
                padding: const EdgeInsets.all(10),
                child: Artwork(t, size: 96),
              )
            else
              const Padding(
                padding: EdgeInsets.all(10),
                child: SonoraLogo(size: 96),
              ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t?.title ?? 'Nada en reproducción',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    p.error ?? t?.artist ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Anterior',
                        onPressed: t == null ? null : p.previous,
                        icon: const Icon(Icons.skip_previous_rounded),
                      ),
                      IconButton.filled(
                        tooltip: p.playing ? 'Pausa' : 'Reproducir',
                        onPressed: t == null ? null : p.togglePlay,
                        icon: Icon(
                          p.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Siguiente',
                        onPressed: t == null ? null : p.next,
                        icon: const Icon(Icons.skip_next_rounded),
                      ),
                      const Spacer(),
                      const IconButton(
                        tooltip: 'Volver a la ventana completa',
                        onPressed: MiniWindow.exit,
                        icon: Icon(Icons.open_in_full),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: LinearProgressIndicator(
        minHeight: 3,
        value: p.duration.inMilliseconds > 0
            ? (p.position.inMilliseconds / p.duration.inMilliseconds).clamp(
                0.0,
                1.0,
              )
            : 0,
      ),
    );
  }
}

/// Botón "Sonando" de la barra lateral (TV y pantallas anchas).
class _RailNowPlaying extends StatelessWidget {
  const _RailNowPlaying();

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlayerController>();
    if (p.current == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => openNowPlaying(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  p.playing ? Icons.graphic_eq : Icons.play_circle_outline,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 4),
              Text('Sonando', style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
        ),
      ),
    );
  }
}
