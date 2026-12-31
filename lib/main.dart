import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' show AppExitResponse;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/gestures.dart' show GestureBinding;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:media_kit/media_kit.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'core/audio_handler.dart';
import 'core/audio_focus.dart';
import 'core/auto_backup.dart';
import 'core/cast/cast_service.dart';
import 'core/connect_service.dart';
import 'core/device_form.dart';
import 'core/diag.dart';
import 'core/metrics.dart';
import 'core/perf_probe.dart';
import 'core/power.dart';
import 'core/scheduler.dart';
import 'core/profile_settings.dart';
import 'core/android_extras.dart';
import 'core/cleanup.dart';
import 'core/test_hook.dart'
    if (dart.library.js_interop) 'core/test_hook_web.dart';
import 'core/audio_cache.dart';
import 'core/audio_proxy.dart';
import 'core/auto_downloads.dart';
import 'core/net_pool.dart';
import 'core/jank.dart';
import 'core/weekly_discovery.dart';
import 'core/shutdown.dart';
import 'core/downloads.dart';
import 'core/image_cache.dart';
import 'core/net_status.dart';
import 'core/listenbrainz.dart';
import 'core/lyrics.dart';
import 'core/outbox.dart';
import 'core/party.dart';
import 'core/settings.dart';
import 'core/startup_guard.dart';
import 'core/sync_service.dart';
import 'core/library.dart';
import 'core/mini_window.dart';
import 'core/music_source.dart';
import 'core/platform.dart';
import 'core/player_controller.dart';
import 'core/updater.dart';
import 'core/web_share.dart';
import 'core/windows_media.dart';
import 'core/ytdlp.dart';
import 'ui/app_shell.dart';
import 'ui/kit/components.dart';
import 'ui/notices.dart';
import 'ui/profiles_page.dart';
import 'ui/player_skins.dart' show SkinOpts;
import 'ui/startup_error.dart';
import 'ui/theme.dart';
import 'ui/welcome_page.dart';

// Todos los pedidos http de la app pasan por el tope de NetPool (05.54).
void main() => unawaited(http.runWithClient(_main, PooledClient.create));

Future<void> _main() async {
  final launch = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  await Diag.attachFile();
  // Errores no capturados: quedan en el registro técnico en vez de perderse.
  FlutterError.onError = (d) {
    Diag.log('error de interfaz: ${d.exceptionAsString()}');
    FlutterError.presentError(d);
  };
  // Límite de error por sección (plan 2 · 04.43): si una parte de la
  // pantalla falla, se muestra un aviso chico ahí y el resto sigue andando.
  if (kReleaseMode) ErrorWidget.builder = (d) => const SectionError();
  PlatformDispatcher.instance.onError = (e, st) {
    Diag.log('error no capturado: $e');
    return true;
  };
  await _boot(launch);
}

/// Arranque en curso. Lo que dejó pendiente un intento que falló (avisos
/// después del primer cuadro) mira este número y no hace nada.
int _bootGen = 0;

/// Deshace lo que un intento de arranque dejó enganchado fuera de lo que
/// cierra [Shutdown] (teclado, toques, escuchas del ciclo de vida).
final List<void Function()> _undo = [];

/// Arranca la app. Si algo falla muestra el motivo con opciones, en vez de
/// quedar abierta sin ventana (pasaba en la PC con ajustes dañados).
Future<void> _boot(Stopwatch launch) async {
  final gen = ++_bootGen;
  try {
    await _start(launch, gen);
  } catch (e, st) {
    Diag.log(
      'no se pudo arrancar: $e\n${'$st'.split('\n').take(6).join('\n')}',
    );
    await _abandon();
    runApp(
      StartupErrorApp(
        key: UniqueKey(),
        error: e,
        onRetry: () => _boot(launch),
        onReset: kIsWeb
            ? null
            : () async {
                final to = await StartupGuard.setAside();
                Diag.log('datos apartados en $to');
                await _boot(launch);
              },
      ),
    );
  }
}

/// Cierra lo que alcanzó a abrir un arranque que falló: la base, los puertos
/// y el proxy. Sin esto, «Reintentar» chocaba con el puerto ya ocupado y
/// «Empezar de cero» no podía apartar la base en Windows (estaba abierta).
Future<void> _abandon() async {
  _bootGen++;
  if (!kIsWeb) await Shutdown.run();
  for (final u in _undo.reversed) {
    try {
      u();
    } catch (_) {}
  }
  _undo.clear();
}

Future<void> _start(Stopwatch launch, int gen) async {
  MediaKit.ensureInitialized();
  if (!kIsWeb) {
    // Cada recurso se anota para cerrarse apenas se abre, así un arranque
    // que falla a la mitad también lo suelta.
    Shutdown.reset();
    Scheduler.instance.restart();
  }
  await StartupGuard.repairPrefs();
  await QualityMetrics.load();
  await ImageDiskCache.init();
  await MiniWindow.init();
  try {
    appVersion = (await PackageInfo.fromPlatform()).version;
  } catch (_) {}

  final library = Library();
  await library.load();
  if (!kIsWeb) {
    JankMeter.instance.start();
    Shutdown.add('fluidez', JankMeter.instance.stop);
    Shutdown.add('tareas', Scheduler.instance.stop);
    Shutdown.add('proxy de audio', AudioProxy.instance.close);
    Shutdown.add('base de datos', library.db.close);
  }
  final settings = Settings();
  await settings.load();
  bindProfileSettings(library, settings);
  await DeviceInfo.init();
  if (!kIsWeb) {
    Diag.about =
        'Sonora $appVersion (b$kBuild) · ${DeviceInfo.form.name} · '
        '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
    Diag.log(Diag.about);
  }
  // La TV es de todos: pregunta «¿Quién escucha?». En los equipos personales
  // se entra directo con el último perfil.
  if (DeviceInfo.form != DeviceForm.tv) library.resumeLast();
  final source = MusicSource()..stats = library.db;
  final downloads = Downloads(source, settings, library.db);
  await downloads.load();
  final cache = AudioCache(settings);
  await cache.load();
  final player = PlayerController(
    source,
    library,
    settings,
    downloads,
    cache: cache,
  );
  final tv = DeviceInfo.form == DeviceForm.tv;
  if (tv) {
    NetPool.instance.limit = 6;
    // Nadie toca nada en 3 horas: se pausa (05.56).
    player.idleLimit = const Duration(hours: 3);
    bool onKey(KeyEvent _) {
      player.touch();
      return false;
    }

    void onPointer(PointerEvent _) => player.touch();
    HardwareKeyboard.instance.addHandler(onKey);
    GestureBinding.instance.pointerRouter.addGlobalRoute(onPointer);
    _undo.add(() {
      HardwareKeyboard.instance.removeHandler(onKey);
      GestureBinding.instance.pointerRouter.removeGlobalRoute(onPointer);
    });
  }
  attachNotices(player);
  if (WindowsMedia.supported) {
    final commands = MediaCommands.current = MediaCommands(player);
    final media = WindowsMedia(player, commands)..start();
    _undo.add(() {
      media.stop();
      MediaCommands.current = null;
    });
  }
  if (const bool.fromEnvironment('SONORA_TEST')) installTestHook(player);

  final connect = ConnectService(player);
  // Modo fiesta: los invitados piden canciones desde su celular (01.29).
  final party = PartyService(player, source);
  connect.extraHandlers.add(party.handle);
  final cast = CastService(player);
  source.helper = connect.resolveViaController;
  source.preferHelper = tv;
  final outbox = Outbox(library.db);
  ListenBrainz.outbox = outbox;
  outbox.handlers['escucha'] = (p) =>
      ListenBrainz.resend(settings.listenBrainzToken, p);
  final sync = SyncService(connect, library, outbox: outbox);
  if (!kIsWeb) {
    // Arranque diferido (plan 2 · 04.27): la red local (Connect y
    // sincronización) empieza después del primer cuadro, no lo demora.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Este arranque falló y otro tomó su lugar: no se abre nada.
      if (gen != _bootGen) return;
      if (isWindows) {
        unawaited(
          YtDlp.ready().catchError((Object e) {
            Diag.log('yt-dlp: preparación pendiente ($e)');
          }),
        );
      }
      // Cada parte por su cuenta: si la sincronización falla, igual se ven
      // los otros equipos.
      try {
        await sync.start();
      } catch (e) {
        Diag.log('sincronización: no arrancó ($e)');
      }
      if (gen != _bootGen) return;
      try {
        await connect.start();
      } catch (e) {
        Diag.log('Connect: no arrancó ($e)');
      }
    });
  }
  if (!kIsWeb) {
    // Antes que la base y el proxy (anotados arriba): se cierran en orden.
    const before = 'proxy de audio';
    Shutdown.addBefore(before, 'reproductor', player.pause);
    Shutdown.addBefore(before, 'descargas', downloads.handOver);
    Shutdown.addBefore(before, 'Connect', connect.close);
    final exitListener = AppLifecycleListener(
      // Windows: la ventana espera a que se cierre todo.
      onExitRequested: () async {
        await Shutdown.run();
        return AppExitResponse.exit;
      },
      // Android: la música puede seguir sin pantalla, no se cierra nada.
      onDetach: Diag.flush,
    );
    _undo.add(exitListener.dispose);
  }
  if (!kIsWeb) {
    // Todo lo periódico pasa por el planificador (05.31).
    outbox.schedule();
    Scheduler.instance
      ..add(
        'batería',
        const Duration(minutes: 2),
        Power.check,
        first: Duration.zero,
        light: true,
        priority: TaskPriority.high,
      )
      ..add(
        'descargas pendientes',
        const Duration(minutes: 10),
        downloads.resumePending,
        first: const Duration(seconds: 40),
        needsNet: true,
      )
      ..add(
        'limpieza',
        const Duration(days: 1),
        () => Cleanup.run(kBuild),
        first: const Duration(seconds: 30),
        priority: TaskPriority.low,
      )
      ..add(
        'base de datos',
        const Duration(days: 1),
        library.db.maintain,
        first: const Duration(minutes: 3),
        priority: TaskPriority.low,
        pauseWhenSaving: true,
      )
      // Respaldo semanal: la función mira si ya toca.
      ..add(
        'respaldo',
        const Duration(hours: 12),
        () async =>
            AutoBackup.run(await SharedPreferences.getInstance(), library.db),
        first: const Duration(seconds: 20),
        priority: TaskPriority.low,
      );
    final powerListener = AppLifecycleListener(
      onResume: Power.check,
      onPause: () {
        if (tv) {
          final mb = ImageDiskCache.release() >> 20;
          Diag.log('segundo plano: $mb MB de portadas liberados');
        }
      },
    );
    _undo.add(powerListener.dispose);
  }
  final updater = Updater()
    ..beta = settings.betaChannel
    ..start();
  connect.onUpdateRequest = updater.check;
  final net = NetStatus()..start();
  AutoDownloads(downloads, library, settings, player, net).start();
  WeeklyDiscovery.schedule(library, source);
  // Al volver internet, reintentar la canción que había fallado.
  var wasOnline = true;
  net.addListener(() {
    if (net.online && !wasOnline) player.retryCurrent();
    wasOnline = net.online;
  });

  if (isAndroid) {
    AndroidExtras(player, library, source).start();
    unawaited(AudioFocus(player).start());
    await AudioService.init(
      builder: () => SonoraAudioHandler(player, library, source),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.jisb.sonora.playback',
        androidNotificationChannelName: 'Reproducción',
        androidNotificationOngoing: true,
      ),
    );
  }

  runApp(
    MultiProvider(
      providers: [
        Provider.value(value: source),
        Provider(create: (_) => LyricsService(fallback: source.lyrics)),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: downloads),
        ChangeNotifierProvider<AudioCache?>.value(value: cache),
        ChangeNotifierProvider.value(value: library),
        ChangeNotifierProvider.value(value: player),
        ChangeNotifierProvider.value(value: connect),
        ChangeNotifierProvider.value(value: party),
        ChangeNotifierProvider.value(value: cast),
        ChangeNotifierProvider.value(value: sync),
        ChangeNotifierProvider.value(value: updater),
        ChangeNotifierProvider.value(value: net),
        ChangeNotifierProvider(create: (_) => WebShare()),
      ],
      child: const SonoraApp(),
    ),
  );
  // Tiempo de arranque hasta el primer cuadro (plan 2 · 04.26).
  WidgetsBinding.instance.addPostFrameCallback((_) {
    QualityMetrics.recordLaunch(launch.elapsed);
    if (DeviceInfo.form == DeviceForm.tv) PerfProbe.start();
  });
}

class SonoraApp extends StatelessWidget {
  const SonoraApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<Settings>();
    // Estilo del reproductor en toda la app (Ajustes › Personalización).
    final skin = settings.appSkin ? SkinOpts.of(settings) : null;
    final skinned = skin != null && skin.skin.id != 'original';
    return MaterialApp(
      title: 'Sonora',
      scaffoldMessengerKey: messengerKey,
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(
        Brightness.light,
        seed: Color(settings.accent),
        style: settings.style,
        density: settings.homeDensity,
        skin: skin,
      ),
      darkTheme: buildTheme(
        Brightness.dark,
        seed: Color(settings.accent),
        pureBlack: settings.pureBlack,
        style: settings.style,
        density: settings.homeDensity,
        skin: skin,
      ),
      themeMode: skinned
          ? (skin.light ? ThemeMode.light : ThemeMode.dark)
          : settings.themeMode,
      // TV: todo un poco más grande, se mira desde el sillón.
      builder: (context, child) {
        // Tamaño de letra elegido; en la TV, un poco más grande.
        final k =
            settings.textScale *
            (DeviceInfo.form == DeviceForm.tv ? 1.15 : 1.0);
        // Equipo lento (TV de gama baja): menos animación (plan 2 · 03.60).
        return ListenableBuilder(
          listenable: Listenable.merge([PerfProbe.lowEnd, Power.saving]),
          builder: (context, _) {
            final slow = PerfProbe.lowEnd.value || Power.saving.value;
            if (k == 1.0 && !slow) return child!;
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(mq.textScaler.scale(1) * k),
                disableAnimations: mq.disableAnimations || slow,
              ),
              child: child!,
            );
          },
        );
      },
      home: !settings.onboarded
          ? const WelcomePage()
          : Selector<Library, bool>(
              selector: (_, l) => l.needsPick,
              builder: (_, pick, _) =>
                  pick ? const ProfilesPage() : const AppShell(),
            ),
    );
  }
}
