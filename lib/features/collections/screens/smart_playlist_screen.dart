import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/aero.dart';
import '../../../widgets/mini_player.dart';
import '../../library/providers/library_provider.dart';
import '../../library/widgets/song_tile.dart';
import '../../player/providers/player_provider.dart';
import '../providers/playlists_provider.dart';

enum SmartPlaylistType {
  mostPlayed,
  recentlyPlayed,
}

class SmartPlaylistScreen extends StatelessWidget {
  final SmartPlaylistType type;

  const SmartPlaylistScreen({super.key, required this.type});

  String get _title => switch (type) {
        SmartPlaylistType.mostPlayed => 'Más reproducidas',
        SmartPlaylistType.recentlyPlayed => 'Escuchadas recientemente',
      };

  String get _emptyMessage => switch (type) {
        SmartPlaylistType.mostPlayed =>
          'Aún no hay suficientes reproducciones registradas.\n'
              'Escucha tus canciones para ver aquí tu top.',
        SmartPlaylistType.recentlyPlayed =>
          'Tu historial está vacío.\n'
              'Las canciones que escuches aparecerán aquí automáticamente.',
      };

  String _formatRelativeTime(DateTime? date) {
    if (date == null) return '';
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'Ahora';
    if (diff.inMinutes < 60) return 'Hace ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Hace ${diff.inHours} h';
    if (diff.inDays == 1) return 'Ayer';
    if (diff.inDays < 7) return 'Hace ${diff.inDays} d';
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d/$m';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final collections = context.watch<PlaylistsProvider>();
    final lib = context.watch<LibraryProvider>();
    final player = context.read<PlayerProvider>();
    final currentId =
        context.select<PlayerProvider, int?>((p) => p.current?.id);

    final ids = switch (type) {
      SmartPlaylistType.mostPlayed => collections.mostPlayedIds,
      SmartPlaylistType.recentlyPlayed => collections.recentlyPlayedIds,
    };
    final songs = lib.songsFor(ids);

    return AeroScaffold(
      appBar: AppBar(
        title: Text(
          _title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: songs.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _emptyMessage,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: c.textSecondary),
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => player.playQueue(songs, 0),
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Reproducir'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => player.playShuffled(songs),
                          icon: const Icon(Icons.shuffle),
                          label: const Text('Aleatorio'),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.only(top: 4, bottom: 12),
                    itemCount: songs.length,
                    itemBuilder: (_, i) {
                      final song = songs[i];
                      final badgeText = switch (type) {
                        SmartPlaylistType.mostPlayed =>
                          '#${i + 1} · ${collections.playCountFor(song.id)}×',
                        SmartPlaylistType.recentlyPlayed =>
                          _formatRelativeTime(
                              collections.lastPlayedAt(song.id)),
                      };

                      return SongTile(
                        song: song,
                        isCurrent: song.id == currentId,
                        onTap: () => player.playQueue(songs, i),
                        trailing: badgeText.isEmpty
                            ? null
                            : Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: c.primary.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: c.primary.withValues(alpha: 0.28),
                                  ),
                                ),
                                child: Text(
                                  badgeText,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: c.primary,
                                  ),
                                ),
                              ),
                      );
                    },
                  ),
                ),
              ],
            ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }
}