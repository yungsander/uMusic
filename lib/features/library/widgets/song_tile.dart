import 'dart:ui' show FontFeature;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/aero.dart';
import '../../../widgets/song_artwork.dart';
import '../../collections/providers/playlists_provider.dart';
import '../../collections/widgets/song_options_sheet.dart';

class SongTile extends StatelessWidget {
  final SongModel song;
  final VoidCallback onTap;
  final bool isCurrent;
  final Widget? trailing;
  final bool showTrackNumber;

  const SongTile({
    super.key,
    required this.song,
    required this.onTap,
    this.isCurrent = false,
    this.trailing,
    this.showTrackNumber = false,
  });

  String _format(int? ms) {
    final d = Duration(milliseconds: ms ?? 0);
    final m = d.inMinutes;
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String get _artist {
    final a = song.artist;
    if (a == null || a.isEmpty || a == '<unknown>') {
      return 'Artista desconocido';
    }
    return a;
  }

  int? get _trackNumber {
    final raw = song.track;
    if (raw == null || raw <= 0) return null;
    final normalized = raw >= 1000 ? raw % 1000 : raw;
    return normalized > 0 ? normalized : null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final isFav = context
        .select<PlaylistsProvider, bool>((p) => p.isFavorite(song.id));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      child: GlassTile(
        onTap: onTap,
        onLongPress: () {
          HapticFeedback.mediumImpact();
          showSongOptions(context, song);
        },
        highlighted: isCurrent,
        padding: EdgeInsets.fromLTRB(10, 10, trailing == null ? 16 : 6, 10),
        child: Row(
          children: [
            if (showTrackNumber)
              _TrackNumberBadge(
                track: _trackNumber,
                isCurrent: isCurrent,
              )
            else
              SongArtwork(id: song.id),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isCurrent ? c.primary : c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (isFav)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Icon(Icons.favorite, size: 16, color: kHeartColor),
              ),
            Text(
              _format(song.duration),
              style: TextStyle(fontSize: 12.5, color: c.textSecondary),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class _TrackNumberBadge extends StatelessWidget {
  final int? track;
  final bool isCurrent;

  const _TrackNumberBadge({
    required this.track,
    required this.isCurrent,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isCurrent
            ? c.primary.withValues(alpha: 0.18)
            : c.placeholder,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isCurrent
              ? c.primary.withValues(alpha: 0.45)
              : c.border,
        ),
      ),
      child: Text(
        track != null ? '$track' : '—',
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: isCurrent ? c.primary : c.textSecondary,
        ),
      ),
    );
  }
}