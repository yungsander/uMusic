import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/song_utils.dart';
import '../features/player/providers/player_provider.dart';
import '../features/player/screens/player_screen.dart';
import 'aero.dart';
import 'song_artwork.dart';

class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key});

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  double _dragDx = 0.0;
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

  void _openPlayer(BuildContext context) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 350),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, _, _) => const PlayerScreen(),
        transitionsBuilder: (_, animation, _, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          );
        },
      ),
    );
  }

  void _handleHorizontalEnd(DragEndDetails details, PlayerProvider player) {
    final velocity = details.primaryVelocity ?? 0.0;
    final dx = _dragDx;
    setState(() => _dragDx = 0.0);

    if (velocity < -250 || dx < -55) {
      HapticFeedback.selectionClick();
      player.next();
    } else if (velocity > 250 || dx > 55) {
      HapticFeedback.selectionClick();
      player.previous();
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final song = player.current;

    if (song == null) {
      _paletteSongId = null;
      _palette = null;
    }

    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      child: song == null
          ? const SizedBox.shrink()
          : _bar(context, player, song),
    );
  }

  Widget _bar(BuildContext context, PlayerProvider player, SongModel song) {
    _syncPalette(song.id);

    return DynamicAeroScope(
      palette: _palette,
      child: Builder(
        builder: (context) {
          final c = context.aero;

          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: GestureDetector(
                onVerticalDragEnd: (details) {
                  if ((details.primaryVelocity ?? 0.0) < -220) {
                    HapticFeedback.lightImpact();
                    _openPlayer(context);
                  }
                },
                onHorizontalDragUpdate: (details) {
                  setState(() {
                    _dragDx =
                        (_dragDx + details.delta.dx).clamp(-100.0, 100.0);
                  });
                },
                onHorizontalDragEnd: (details) =>
                    _handleHorizontalEnd(details, player),
                onHorizontalDragCancel: () {
                  if (_dragDx != 0.0) setState(() => _dragDx = 0.0);
                },
                child: AnimatedContainer(
                  duration: _dragDx == 0.0
                      ? const Duration(milliseconds: 200)
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
                  transform: Matrix4.translationValues(_dragDx * 0.22, 0, 0),
                  child: GlassCard(
                    blur: false,
                    padding: EdgeInsets.zero,
                    radius: 20,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        onTap: () => _openPlayer(context),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const _MiniProgress(),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              child: Row(
                                children: [
                                  AnimatedSwitcher(
                                    duration:
                                        const Duration(milliseconds: 250),
                                    child: SongArtwork(
                                      key: ValueKey(song.id),
                                      id: song.id,
                                      size: 44,
                                      radius: 10,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          song.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: c.textPrimary,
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
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: player.togglePlay,
                                    icon: AnimatedSwitcher(
                                      duration:
                                          const Duration(milliseconds: 200),
                                      transitionBuilder: (child, anim) =>
                                          ScaleTransition(
                                              scale: anim, child: child),
                                      child: Icon(
                                        player.isPlaying
                                            ? Icons.pause
                                            : Icons.play_arrow,
                                        key: ValueKey(player.isPlaying),
                                        color: c.textPrimary,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      Icons.skip_next,
                                      color: c.textPrimary,
                                    ),
                                    onPressed: player.next,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MiniProgress extends StatelessWidget {
  const _MiniProgress();

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final player = context.read<PlayerProvider>();
    final knownMs = context
        .select<PlayerProvider, int>((p) => p.current?.duration ?? 0);

    return StreamBuilder<Duration?>(
      stream: player.durationStream,
      builder: (context, durSnap) {
        final total =
            knownMs > 0 ? knownMs : (durSnap.data?.inMilliseconds ?? 0);
        return StreamBuilder<Duration>(
          stream: player.positionStream,
          builder: (context, posSnap) {
            final pos = posSnap.data?.inMilliseconds ?? 0;
            return LinearProgressIndicator(
              value: total > 0 ? (pos / total).clamp(0.0, 1.0) : 0,
              minHeight: 2,
              backgroundColor: c.border,
              color: c.primary,
            );
          },
        );
      },
    );
  }
}