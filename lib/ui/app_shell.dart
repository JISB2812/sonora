import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/windows_media.dart';
import '../core/device_form.dart';
import '../core/connect_service.dart';
import '../core/deep_link.dart';
import '../core/diag.dart';
import '../core/library.dart';
import '../core/metrics.dart';
import '../core/para_ahora.dart';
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
import 'pair_code_dialog.dart';
import 'player_bar.dart';
import 'queue_page.dart' show QueuePanel;
import 'playlists_page.dart' show ImportPage;
import 'radio_podcasts_page.dart';
import 'search_page.dart';
import 'settings_page.dart';
import 'kit/surface.dart';
import 'kit/tv_focus.dart';
import 'widgets.dart';
import 'kit/undo.dart';
import 'kit/components.dart';
import 'kit/breakpoints.dart';
import 'kit/watch_player.dart';

/// Pestaña activa; otras pantallas (como Inicio) pueden cambiarla.
final shellTab = ValueNotifier<int>(0);

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int get _tab => shellTab.value;

  void _onTab() {
    QualityMetrics.recordScreen(_dests[_tab].$2);
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellTab.addListener(_onTab);
    _connect = context.read<ConnectService>()
      ..pending.addListener(_onConnectRequest)
      ..showCode.addListener(_onCode);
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

  /// Enlace abierto con Sonora (plan 2 · 07.39): YouTube / YouTube Music
  /// (canción o lista pública) o `sonora://…`, también desde los atajos del
  /// ícono (01.50).
  Future<void> _openLink(Uri u) async {
    final l = DeepLink.parse(u);
    if (l == null || !mounted) return;
    Diag.log('enlace entrante: ${l.kind.name} ${l.arg ?? ''}');
    final player = context.read<PlayerController>();
    final lib = context.read<Library>();
    switch (l.kind) {
      case LinkKind.play:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Abriendo la canción compartida…')),
        );
        final t = await context.read<MusicSource>().trackById(l.arg!);
        if (!mounted) return;
        await player.playTrack(t, from: 'enlace');
      case LinkKind.search:
        shellTab.value = 1;
        if (l.arg != null) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('Buscar')),
                body: SearchPage(initialQuery: l.arg),
              ),
            ),
          );
        }
      case LinkKind.tab:
        shellTab.value = int.parse(l.arg!);
      case LinkKind.paraAhora:
        final now = ParaAhora.of(DateTime.now(), lib);
        if (now != null) {
          await player.playTrack(now.seed, from: now.title);
        } else {
          shellTab.value = 0;
        }
      case LinkKind.favorites:
        if (lib.favorites.isEmpty) {
          shellTab.value = 2;
          return;
        }
        await player.playList(
          [...lib.favorites]..shuffle(),
          from: 'Tus favoritos',
        );
      case LinkKind.importList:
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ImportPage(initial: u.toString())),
        );
    }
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
        content: ReleaseNotes(notes),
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

  /// Otro equipo quiere entrar: se muestra el código hasta que lo escriba.
  bool _codeOpen = false;
  void _onCode() {
    if (!mounted || _codeOpen || _connect.showCode.value == null) return;
    _codeOpen = true;
    showDialog<void>(
      context: context,
      builder: (_) => ShowCodeDialog(_connect),
    ).then((_) {
      _codeOpen = false;
      // Cerrado a mano: el código deja de valer.
      if (_connect.showCode.value != null) _connect.hideCode();
    });
  }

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
              ? 'Los dos equipos tendrán el mismo historial, favoritos, listas y artistas que seguís. Se actualizan solos cuando están en la misma Wi-Fi.'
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
    _connect.showCode.removeListener(_onCode);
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
            (form == DeviceForm.tablet
                ? Breakpoints.medium
                : Breakpoints.railPhone);

    // Teclas multimedia (teclado de PC y control remoto de TV).
    // En Windows pasan por MediaCommands: la misma tecla también llega por
    // los controles del sistema y no tiene que actuar dos veces.
    VoidCallback media(String name, VoidCallback direct) => () {
      final c = MediaCommands.current;
      c == null ? direct() : c.run(name);
    };
    final shortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.mediaPlayPause): media(
        'toggle',
        player.togglePlay,
      ),
      const SingleActivator(LogicalKeyboardKey.mediaPlay): media(
        'play',
        player.play,
      ),
      const SingleActivator(LogicalKeyboardKey.mediaPause): media(
        'pause',
        player.pause,
      ),
      const SingleActivator(LogicalKeyboardKey.mediaTrackNext): media(
        'next',
        player.next,
      ),
      const SingleActivator(LogicalKeyboardKey.mediaTrackPrevious): media(
        'previous',
        player.previous,
      ),
      const SingleActivator(LogicalKeyboardKey.mediaFastForward): () =>
          player.seekRelative(10),
      const SingleActivator(LogicalKeyboardKey.mediaRewind): () =>
          player.seekRelative(-10),
      // Teclado de PC.
      const SingleActivator(LogicalKeyboardKey.space): player.togglePlay,
      const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () =>
          Undo.undoLast(),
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
      // Botón de búsqueda del control remoto (plan 2 · 01.25).
      const SingleActivator(LogicalKeyboardKey.browserSearch): () =>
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
        Expanded(
          child: Row(
            children: [
              Expanded(child: FocusTraversalGroup(child: _page())),
              const QueuePanel(),
            ],
          ),
        ),
        const PlayerBar(),
      ],
    );

    final tv = DeviceInfo.form == DeviceForm.tv;
    return PopScope(
      // TV (plan 2 · 01.39): Atrás vuelve al Inicio y, desde ahí, pide
      // pulsar otra vez para salir (evita cerrar sin querer con el control).
      canPop: !tv,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_tab != 0) {
          shellTab.value = 0;
          return;
        }
        final now = DateTime.now();
        final last = _backAt;
        _backAt = now;
        if (last != null && now.difference(last) < const Duration(seconds: 2)) {
          SystemNavigator.pop();
          return;
        }
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Pulsá Atrás otra vez para salir'),
              duration: Duration(seconds: 2),
            ),
          );
      },
      child: _shellBody(context, shortcuts, body, wide),
    );
  }

  DateTime? _backAt;

  Widget _shellBody(
    BuildContext context,
    Map<ShortcutActivator, VoidCallback> shortcuts,
    Widget body,
    bool wide,
  ) {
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
        // Muchas TV recortan los bordes de la imagen.
        minimum: DeviceInfo.form == DeviceForm.tv
            ? const EdgeInsets.symmetric(horizontal: 24, vertical: 12)
            : EdgeInsets.zero,
        child: wide
            ? Row(
                children: [
                  FocusTraversalGroup(
                    child: NavigationRail(
                      // En la TV no llega al borde: sin color propio.
                      backgroundColor: DeviceInfo.form == DeviceForm.tv
                          ? Colors.transparent
                          : null,
                      selectedIndex: _tab,
                      onDestinationSelected: (i) => shellTab.value = i,
                      labelType: NavigationRailLabelType.all,
                      leading: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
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
          : DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: context.surface.hairline),
                ),
              ),
              child: NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: (i) => shellTab.value = i,
                destinations: [
                  for (final d in _dests)
                    NavigationDestination(icon: Icon(d.$1), label: d.$2),
                ],
              ),
            ),
    );
    return CallbackShortcuts(
      bindings: shortcuts,
      child: DpadNavigator(child: _skinned(scaffold, skin, dim)),
    );
  }

  Widget _skinned(Widget scaffold, SkinOpts? skin, double dim) {
    return skin == null
        ? scaffold
        : Stack(
            fit: StackFit.expand,
            children: [
              // Fondo del estilo, tranquilo y velado con su propio color.
              RepaintBoundary(
                child: SkinBackground(
                  skin.calm,
                  calm: true,
                  key: ValueKey(skin.skin.id),
                ),
              ),
              _Veil(dim),
              scaffold,
            ],
          );
  }
}

/// Notas de la versión: el texto y, si trae, sus capturas (plan 2 · 10.24).
class ReleaseNotes extends StatelessWidget {
  const ReleaseNotes(this.notes, {super.key});
  final String notes;

  static final _image = RegExp(r'!\[([^\]]*)\]\((https://[^)\s]+)\)');

  @override
  Widget build(BuildContext context) {
    final shots = _image.allMatches(notes).toList();
    final text = notes
        .replaceAll(_image, '')
        .replaceAll(RegExp(r'^#+\s*', multiLine: true), '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    return SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (shots.isNotEmpty) ...[
              SizedBox(
                height: 220,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: shots.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      shots[i][2]!,
                      semanticLabel: shots[i][1],
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(text),
          ],
        ),
      ),
    );
  }
}

/// Velo entre el fondo y el contenido: pleno donde se lee, más abierto en
/// los bordes para que el fondo respire.
class _Veil extends StatelessWidget {
  const _Veil(this.dim);
  final double dim;

  @override
  Widget build(BuildContext context) {
    final bg = context.surface.bg;
    final edge = bg.withValues(alpha: dim * 0.55);
    final mid = bg.withValues(alpha: (dim * 1.3).clamp(0, 0.95));
    return LayoutBuilder(
      builder: (_, box) {
        // 16 px de margen a cada lado: el texto empieza con el velo pleno.
        final m = (16 / box.maxWidth).clamp(0.0, 0.5);
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [edge, mid, mid, edge],
              stops: [0, m, 1 - m, 1],
            ),
          ),
        );
      },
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
              color: context.surface.high,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                child: Row(
                  children: [
                    Icon(Icons.cloud_off, color: cs.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Sin conexión. Podés escuchar tus descargas.',
                        style: TextStyle(color: cs.onSurface),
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
    final p = watchPlayer(context);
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
                        icon: PlayPauseIcon(playing: p.playing),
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
      bottomNavigationBar: PlayerProgress(
        (_, v) => LinearProgressIndicator(minHeight: 3, value: v),
      ),
    );
  }
}

/// Botón "Sonando" de la barra lateral (TV y pantallas anchas).
class _RailNowPlaying extends StatelessWidget {
  const _RailNowPlaying();

  @override
  Widget build(BuildContext context) {
    final p = watchPlayer(context);
    if (p.current == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: InkWell(
        customBorder: context.surface.shape(context.surface.tileRadius),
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
                decoration: ShapeDecoration(
                  color: scheme.primaryContainer,
                  shape: context.surface.button,
                ),
                child: Icon(
                  p.playing ? Icons.graphic_eq : Icons.play_circle_outline,
                  color: scheme.primary,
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
