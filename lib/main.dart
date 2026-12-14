import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

import 'core/audio_handler.dart';
import 'core/connect_service.dart';
import 'core/library.dart';
import 'core/music_source.dart';
import 'core/platform.dart';
import 'core/player_controller.dart';
import 'core/updater.dart';
import 'core/web_share.dart';
import 'ui/app_shell.dart';
import 'ui/profiles_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  final library = Library();
  await library.load();
  final source = MusicSource();
  final player = PlayerController(source, library);

  final connect = ConnectService(player);
  if (!kIsWeb) await connect.start();
  final updater = Updater()..start();

  if (isAndroid) {
    await AudioService.init(
      builder: () => SonoraAudioHandler(player),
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
        ChangeNotifierProvider.value(value: library),
        ChangeNotifierProvider.value(value: player),
        ChangeNotifierProvider.value(value: connect),
        ChangeNotifierProvider.value(value: updater),
        ChangeNotifierProvider(create: (_) => WebShare()),
      ],
      child: const SonoraApp(),
    ),
  );
}

class SonoraApp extends StatelessWidget {
  const SonoraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sonora',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Selector<Library, bool>(
        selector: (_, l) => l.needsPick,
        builder: (_, pick, _) => pick ? const ProfilesPage() : const AppShell(),
      ),
    );
  }
}
