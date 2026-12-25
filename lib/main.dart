import 'dart:io';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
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
import 'widgets/song_artwork.dart';
import 'widgets/theme_reveal_host.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) JustAudioMediaKit.ensureInitialized();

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

  final playlistsProvider = PlaylistsProvider();

  runApp(
    MusicApp(
      audioHandler: handler,
      themeController: themeController,
      audioSettings: audioSettings,
      playlistsProvider: playlistsProvider,
    ),
  );
}

class MusicApp extends StatelessWidget {
  final UMusicAudioHandler audioHandler;
  final ThemeController themeController;
  final AudioSettings audioSettings;
  final PlaylistsProvider playlistsProvider;

  const MusicApp({
    super.key,
    required this.audioHandler,
    required this.themeController,
    required this.audioSettings,
    required this.playlistsProvider,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: themeController),
        ChangeNotifierProvider.value(value: audioSettings),
        ChangeNotifierProvider.value(value: playlistsProvider),
        ChangeNotifierProvider(create: (_) => LibraryProvider()),
        ChangeNotifierProvider(
          create: (_) => PlayerProvider(
            audioHandler,
            audioSettings,
            playlistsProvider,
          ),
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
          builder: (context, child) => ThemeRevealHost(
            child: _GlobalDynamicAero(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          home: const LibraryScreen(),
        ),
      ),
    );
  }
}

class _GlobalDynamicAero extends StatefulWidget {
  final Widget child;
  const _GlobalDynamicAero({required this.child});

  @override
  State<_GlobalDynamicAero> createState() => _GlobalDynamicAeroState();
}

class _GlobalDynamicAeroState extends State<_GlobalDynamicAero> {
  int? _paletteSongId;
  ArtworkPalette? _palette;

  @override
  void initState() {
    super.initState();
    ArtworkCache.revision.addListener(_onArtworkRevision);
  }

  @override
  void dispose() {
    ArtworkCache.revision.removeListener(_onArtworkRevision);
    super.dispose();
  }

  void _onArtworkRevision() {
    if (!mounted || _paletteSongId == null) return;
    setState(() {
      _paletteSongId = null;
    });
  }

  void _syncPalette(int? songId) {
    if (_paletteSongId == songId) return;
    _paletteSongId = songId;
    if (songId == null) {
      _palette = null;
      return;
    }
    if (ArtworkPaletteCache.has(songId)) {
      _palette = ArtworkPaletteCache.peek(songId);
      return;
    }
    ArtworkPaletteCache.forSong(songId).then((palette) {
      if (!mounted || _paletteSongId != songId) return;
      setState(() => _palette = palette);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dynamicEnabled =
        context.select<ThemeController, bool>((t) => t.dynamicColors);
    final currentId = dynamicEnabled
        ? context.select<PlayerProvider, int?>((p) => p.current?.id)
        : null;
    _syncPalette(currentId);

    return DynamicAeroScope(
      palette: dynamicEnabled ? _palette : null,
      child: widget.child,
    );
  }
}