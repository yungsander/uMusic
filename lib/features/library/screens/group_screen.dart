import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/aero.dart';
import '../../../widgets/mini_player.dart';
import '../../player/providers/player_provider.dart';
import '../providers/library_provider.dart';
import '../widgets/song_tile.dart';

class GroupScreen extends StatelessWidget {
  final SongGroup group;

  const GroupScreen({super.key, required this.group});

  bool _isAlbumGroup(List<SongModel> songs) {
    if (songs.length < 2) return false;
    final firstAlbumId = songs.first.albumId;
    if (firstAlbumId == null) return false;
    if (!songs.every((s) => s.albumId == firstAlbumId)) return false;

    return songs.any((s) {
      final raw = s.track;
      if (raw == null || raw <= 0) return false;
      final normalized = raw >= 1000 ? raw % 1000 : raw;
      return normalized > 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final lib = context.watch<LibraryProvider>();
    // Obtiene versiones frescas de la biblioteca (refleja ediciones y borrados)
    final songs = lib.songsFor(group.songs.map((s) => s.id));
    final player = context.read<PlayerProvider>();
    final currentId =
        context.select<PlayerProvider, int?>((p) => p.current?.id);
    final showTrackNumbers = _isAlbumGroup(songs);

    return AeroScaffold(
      appBar: AppBar(
        title: Text(
          group.name,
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
                  'No hay canciones disponibles en este grupo.',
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
                    itemBuilder: (_, i) => SongTile(
                      song: songs[i],
                      isCurrent: songs[i].id == currentId,
                      showTrackNumber: showTrackNumbers,
                      onTap: () => player.playQueue(songs, i),
                    ),
                  ),
                ),
              ],
            ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }
}