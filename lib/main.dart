import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'features/audio/audio_settings.dart';
import 'features/collections/providers/playlists_provider.dart';
import 'features/library/providers/library_provider.dart';
import 'features/library/screens/library_screen.dart';
import 'features/player/providers/player_provider.dart';
import 'features/player/services/audio_handler.dart';
import 'widgets/theme_reveal_host.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final themeController = ThemeController();
  await themeController.load();

  final handler = await AudioService.init(
    builder: () => UMusicAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.example.umusic.audio',
      androidNotificationChannelName: 'Reproducción de música',
      androidNotificationOngoing: true,
    ),
  );

  final audioSettings = AudioSettings(
    handler.equalizer,
    handler.loudnessEnhancer,
  );
  await audioSettings.load();

  runApp(
    MusicApp(
      audioHandler: handler,
      themeController: themeController,
      audioSettings: audioSettings,
    ),
  );
}

class MusicApp extends StatelessWidget {
  final UMusicAudioHandler audioHandler;
  final ThemeController themeController;
  final AudioSettings audioSettings;

  const MusicApp({
    super.key,
    required this.audioHandler,
    required this.themeController,
    required this.audioSettings,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: themeController),
        ChangeNotifierProvider.value(value: audioSettings),
        ChangeNotifierProvider(create: (_) => LibraryProvider()),
        ChangeNotifierProvider(create: (_) => PlaylistsProvider()),
        ChangeNotifierProvider(
          create: (_) => PlayerProvider(audioHandler, audioSettings),
        ),
      ],
      child: Consumer<ThemeController>(
        builder: (_, theme, _) => MaterialApp(
          title: 'uMusic',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: theme.mode,
          themeAnimationDuration: Duration.zero,
          builder: (context, child) =>
              ThemeRevealHost(child: child ?? const SizedBox.shrink()),
          home: const LibraryScreen(),
        ),
      ),
    );
  }
}