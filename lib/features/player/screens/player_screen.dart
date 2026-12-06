import 'package:flutter/services.dart' show HapticFeedback;
import 'package:just_audio/just_audio.dart' show LoopMode;
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/song_utils.dart';
import '../../../widgets/aero.dart';
import '../../../widgets/song_artwork.dart';
import '../../collections/providers/playlists_provider.dart';
import '../../collections/widgets/song_options_sheet.dart';
import '../providers/player_provider.dart';
import '../widgets/cover_switcher.dart';
import '../widgets/lyrics_panel.dart';
import '../widgets/progress_bar.dart';
import '../widgets/sleep_timer_sheet.dart';
import 'queue_screen.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _showLyrics = false;
  bool _fullScreenLyrics = false;
  double _coverDragDx = 0.0;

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
    _scrollController.dispose();
    super.dispose();
  }

  void _onArtworkRevision() {
    if (!mounted || _paletteSongId == null) return;
    setState(() {
      _paletteSongId = null;
    });
  }

  void _syncPalette(int songId) {
    if (_paletteSongId == songId) return;
    _paletteSongId = songId;
    if (ArtworkPaletteCache.has(songId)) {
      _palette = ArtworkPaletteCache.peek(songId);
      return;
    }
    ArtworkPaletteCache.forSong(songId).then((palette) {
      if (!mounted || _paletteSongId != songId) return;
      setState(() => _palette = palette);
    });
  }

  void _handleCoverDragEnd(DragEndDetails details, PlayerProvider player) {
    final velocity = details.primaryVelocity ?? 0.0;
    final dx = _coverDragDx;
    setState(() => _coverDragDx = 0.0);

    if (velocity < -300 || dx < -65) {
      HapticFeedback.lightImpact();
      player.next();
    } else if (velocity > 300 || dx > 65) {
      HapticFeedback.lightImpact();
      player.previous();
    }
  }

  void _handleVerticalDismiss(DragEndDetails details) {
    if (_showLyrics) return;
    if (_scrollController.hasClients && _scrollController.offset > 0) return;

    final velocity = details.primaryVelocity ?? 0.0;
    if (velocity > 420) {
      HapticFeedback.lightImpact();
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final song = player.current;
    if (song == null) return const AeroScaffold(body: SizedBox.shrink());

    _syncPalette(song.id);

    final isFav = context.watch<PlaylistsProvider>().isFavorite(song.id);
    final screen = MediaQuery.of(context).size;
    final side = (screen.width - 64).clamp(0.0, screen.height * 0.4).toDouble();
    final isKaraokeFull = _showLyrics && _fullScreenLyrics;

    // Vecinas en la cola: sus portadas se preparan de antemano
    final queue = player.queue;
    final index = player.currentQueueIndex;
    final neighborIds = <int>[
      if (index >= 0 && index + 1 < queue.length) queue[index + 1].id,
      if (index > 0) queue[index - 1].id,
    ];

    return DynamicAeroScope(
      palette: _palette,
      child: Builder(
        builder: (context) {
          final c = context.aero;

          return PopScope(
            canPop: !isKaraokeFull,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && isKaraokeFull) {
                setState(() => _fullScreenLyrics = false);
              }
            },
            child: AeroScaffold(
              appBar: AppBar(
                leading: IconButton(
                  icon: Icon(
                    isKaraokeFull
                        ? Icons.fullscreen_exit_rounded
                        : Icons.keyboard_arrow_down,
                    size: isKaraokeFull ? 26 : 30,
                  ),
                  onPressed: () {
                    if (isKaraokeFull) {
                      setState(() => _fullScreenLyrics = false);
                    } else {
                      Navigator.of(context).pop();
                    }
                  },
                ),
                title: isKaraokeFull
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            song.artistName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      )
                    : GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onVerticalDragEnd: (details) {
                          if ((details.primaryVelocity ?? 0) > 300) {
                            HapticFeedback.lightImpact();
                            Navigator.of(context).maybePop();
                          }
                        },
                        child: const Text(
                          'Reproduciendo',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                centerTitle: true,
                actions: [
                  IconButton(
                    tooltip: 'Agregar a playlist',
                    icon: const Icon(Icons.playlist_add),
                    onPressed: () => showPlaylistPicker(context, song),
                  ),
                ],
              ),
              body: isKaraokeFull
                  ? _buildKaraokeFullScreen(c, player, song, side)
                  : GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onVerticalDragEnd: _handleVerticalDismiss,
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        physics: const ClampingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                        child: Column(
                          children: [
                            // Caja fija exacta con transición suave de escala y desvanecimiento
                            SizedBox.square(
                              dimension: side,
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 420),
                                reverseDuration:
                                    const Duration(milliseconds: 360),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                transitionBuilder: (child, animation) {
                                  final scale = Tween<double>(
                                    begin: 0.95,
                                    end: 1.0,
                                  ).animate(animation);
                                  return FadeTransition(
                                    opacity: animation,
                                    child: ScaleTransition(
                                      scale: scale,
                                      child: child,
                                    ),
                                  );
                                },
                                child: _showLyrics
                                    ? LyricsPanel(
                                        key: const ValueKey('lyrics'),
                                        song: song,
                                        side: side,
                                        isFullScreen: false,
                                        onToggleFullScreen: () => setState(
                                            () => _fullScreenLyrics = true),
                                        onClose: () => setState(() {
                                          _showLyrics = false;
                                          _fullScreenLyrics = false;
                                        }),
                                      )
                                    : GestureDetector(
                                        key: const ValueKey('artwork'),
                                        onTap: () =>
                                            setState(() => _showLyrics = true),
                                        onHorizontalDragUpdate: (details) {
                                          setState(() {
                                            _coverDragDx = (_coverDragDx +
                                                    details.delta.dx)
                                                .clamp(-140.0, 140.0);
                                          });
                                        },
                                        onHorizontalDragEnd: (details) =>
                                            _handleCoverDragEnd(
                                                details, player),
                                        onHorizontalDragCancel: () {
                                          if (_coverDragDx != 0.0) {
                                            setState(() => _coverDragDx = 0.0);
                                          }
                                        },
                                        child: AnimatedContainer(
                                          duration: _coverDragDx == 0.0
                                              ? const Duration(
                                                  milliseconds: 220)
                                              : Duration.zero,
                                          curve: Curves.easeOutCubic,
                                          transform: Matrix4.translationValues(
                                            _coverDragDx * 0.24,
                                            0,
                                            0,
                                          ),
                                          child: _artwork(
                                            c,
                                            song.id,
                                            index,
                                            side,
                                            neighborIds,
                                            player.isPlaying,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 28),
                            GlassCard(
                              padding:
                                  const EdgeInsets.fromLTRB(20, 16, 12, 12),
                              radius: 28,
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: AnimatedSwitcher(
                                          duration:
                                              const Duration(milliseconds: 280),
                                          layoutBuilder: (current, previous) =>
                                              Stack(
                                            alignment: Alignment.centerLeft,
                                            children: [...previous, ?current],
                                          ),
                                          child: Column(
                                            key: ValueKey(song.id),
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                song.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 22,
                                                  fontWeight: FontWeight.w600,
                                                  color: c.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                song.artistName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 16,
                                                  color: c.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: isFav
                                            ? 'Quitar de favoritos'
                                            : 'Agregar a favoritos',
                                        onPressed: () => context
                                            .read<PlaylistsProvider>()
                                            .toggleFavorite(song.id),
                                        icon: AnimatedSwitcher(
                                          duration:
                                              const Duration(milliseconds: 200),
                                          transitionBuilder: (child, anim) =>
                                              ScaleTransition(
                                                  scale: anim, child: child),
                                          child: Icon(
                                            isFav
                                                ? Icons.favorite
                                                : Icons.favorite_border,
                                            key: ValueKey(isFav),
                                            color: isFav
                                                ? kHeartColor
                                                : c.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  const ProgressBar(),
                                  const SizedBox(height: 8),
                                  _controls(c, player),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            // Botones inferiores: letras, temporizador de apagado y cola
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                _LyricsButton(
                                  active: _showLyrics,
                                  onTap: () => setState(() {
                                    _showLyrics = !_showLyrics;
                                    if (!_showLyrics) _fullScreenLyrics = false;
                                  }),
                                ),
                                const SizedBox(width: 12),
                                _SleepTimerButton(
                                  player: player,
                                  onTap: () => showSleepTimerSheet(context),
                                ),
                                const SizedBox(width: 12),
                                _QueueButton(
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => AeroThemeScope(
                                        colors: c,
                                        child: const QueueScreen(),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildKaraokeFullScreen(
    AeroColors c,
    PlayerProvider player,
    SongModel song,
    double side,
  ) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Column(
          children: [
            Expanded(
              child: LyricsPanel(
                key: const ValueKey('lyrics-fullscreen'),
                song: song,
                side: side,
                isFullScreen: true,
                onToggleFullScreen: () =>
                    setState(() => _fullScreenLyrics = false),
                onClose: () => setState(() {
                  _showLyrics = false;
                  _fullScreenLyrics = false;
                }),
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
              radius: 24,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ProgressBar(),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        iconSize: 32,
                        icon: Icon(Icons.skip_previous, color: c.textPrimary),
                        onPressed: player.previous,
                      ),
                      const SizedBox(width: 16),
                      IconButton.filled(
                        iconSize: 30,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: c.playIcon,
                          padding: const EdgeInsets.all(12),
                        ),
                        onPressed: player.togglePlay,
                        icon: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          transitionBuilder: (child, anim) =>
                              ScaleTransition(scale: anim, child: child),
                          child: Icon(
                            player.isPlaying ? Icons.pause : Icons.play_arrow,
                            key: ValueKey(player.isPlaying),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      IconButton(
                        iconSize: 32,
                        icon: Icon(Icons.skip_next, color: c.textPrimary),
                        onPressed: player.next,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _artwork(
    AeroColors c,
    int songId,
    int queueIndex,
    double side,
    List<int> neighborIds,
    bool playing,
  ) {
    return AnimatedScale(
      scale: playing ? 1.0 : 0.92,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutBack,
      child: Container(
        width: side,
        height: side,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: c.shadowStrong,
              blurRadius: 40,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: c.border, width: 2),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: CoverSwitcher(
            songId: songId,
            queueIndex: queueIndex,
            size: side,
            neighborIds: neighborIds,
          ),
        ),
      ),
    );
  }

  Widget _controls(AeroColors c, PlayerProvider player) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(
              Icons.shuffle,
              color: player.shuffle ? c.primary : c.textSecondary,
            ),
            onPressed: player.toggleShuffle,
          ),
          const SizedBox(width: 4),
          IconButton(
            iconSize: 36,
            icon: Icon(Icons.skip_previous, color: c.textPrimary),
            onPressed: player.previous,
          ),
          const SizedBox(width: 4),
          IconButton.filled(
            iconSize: 36,
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: c.playIcon,
              padding: const EdgeInsets.all(16),
            ),
            onPressed: player.togglePlay,
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Icon(
                player.isPlaying ? Icons.pause : Icons.play_arrow,
                key: ValueKey(player.isPlaying),
              ),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            iconSize: 36,
            icon: Icon(Icons.skip_next, color: c.textPrimary),
            onPressed: player.next,
          ),
          const SizedBox(width: 4),
          IconButton(
            icon: Icon(
              player.loopMode == LoopMode.one
                  ? Icons.repeat_one
                  : Icons.repeat,
              color: player.loopMode == LoopMode.off
                  ? c.textSecondary
                  : c.primary,
            ),
            onPressed: player.cycleLoop,
          ),
        ],
      ),
    );
  }
}

/// Botón de vidrio para mostrar u ocultar la letra sincronizada.
class _LyricsButton extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;

  const _LyricsButton({
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.aero;

    return Tooltip(
      message: 'Letra',
      child: GlassCard(
        padding: EdgeInsets.zero,
        radius: 22,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 60,
              height: 60,
              child: Icon(
                active ? Icons.lyrics_rounded : Icons.lyrics_outlined,
                size: 24,
                color: active ? c.primary : c.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón de vidrio para configurar el temporizador de apagado.
class _SleepTimerButton extends StatelessWidget {
  final PlayerProvider player;
  final VoidCallback onTap;

  const _SleepTimerButton({
    required this.player,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final remaining = player.sleepRemaining;
    final stopAtEnd = player.sleepAtTrackEnd;
    final active = remaining != null || stopAtEnd;

    final label = stopAtEnd
        ? 'Fin pista'
        : remaining != null
            ? SleepTimerSheet.formatDuration(remaining)
            : null;

    return Tooltip(
      message: 'Temporizador de apagado',
      child: GlassCard(
        padding: EdgeInsets.zero,
        radius: 22,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: SizedBox(
                height: 60,
                width: active ? null : 60,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: active ? 16 : 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        active
                            ? Icons.bedtime_rounded
                            : Icons.bedtime_outlined,
                        size: 24,
                        color: active ? c.primary : c.textPrimary,
                      ),
                      if (label != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: c.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón de vidrio para abrir la cola de reproducción.
class _QueueButton extends StatelessWidget {
  final VoidCallback onTap;
  const _QueueButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.aero;

    return Tooltip(
      message: 'Cola de reproducción',
      child: GlassCard(
        padding: EdgeInsets.zero,
        radius: 22,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 60,
              height: 60,
              child: Icon(Icons.queue_music, size: 26, color: c.textPrimary),
            ),
          ),
        ),
      ),
    );
  }
}