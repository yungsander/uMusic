import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/aero.dart';
import '../../../widgets/mini_player.dart';
import '../../library/providers/library_provider.dart';
import '../../library/widgets/song_tile.dart';
import '../../player/providers/player_provider.dart';
import '../providers/playlists_provider.dart';

class PlaylistScreen extends StatelessWidget {
  final String playlistId;

  const PlaylistScreen({super.key, required this.playlistId});

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final collections = context.watch<PlaylistsProvider>();
    final playlist = collections.byId(playlistId);

    if (playlist == null) {
      return const AeroScaffold(
        body: Center(child: Text('La playlist ya no existe')),
      );
    }

    final songs = context.watch<LibraryProvider>().songsFor(playlist.songIds);
    final player = context.read<PlayerProvider>();
    final currentId =
        context.select<PlayerProvider, int?>((p) => p.current?.id);

    return AeroScaffold(
      appBar: AppBar(
        title: Text(
          playlist.name,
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
                  'Esta playlist está vacía.\n'
                  'Mantén presionada una canción y elige «Agregar a una playlist».',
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
                  child: ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    padding: const EdgeInsets.only(top: 4, bottom: 12),
                    proxyDecorator: (child, index, animation) => Material(
                      type: MaterialType.transparency,
                      child: child,
                    ),
                    itemCount: songs.length,
                    onReorder: (oldIndex, newIndex) {
                      if (newIndex > oldIndex) newIndex -= 1;
                      final ids = songs.map((s) => s.id).toList();
                      final moved = ids.removeAt(oldIndex);
                      ids.insert(newIndex, moved);
                      collections.reorderPlaylist(playlist.id, ids);
                    },
                    itemBuilder: (_, i) {
                      final song = songs[i];
                      return Dismissible(
                        key: ValueKey('pl-${playlist.id}-${song.id}'),
                        direction: DismissDirection.startToEnd,
                        movementDuration: const Duration(milliseconds: 220),
                        resizeDuration: const Duration(milliseconds: 260),
                        onDismissed: (_) => collections.removeFromPlaylist(
                          playlist.id,
                          song.id,
                        ),
                        background: Container(
                          margin: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 5),
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.only(left: 24),
                          decoration: BoxDecoration(
                            color: const Color(0x40E53935),
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Icon(
                            Icons.delete_outline,
                            color: c.textPrimary,
                          ),
                        ),
                        child: SongTile(
                          song: song,
                          isCurrent: song.id == currentId,
                          onTap: () => player.playQueue(songs, i),
                          trailing: ReorderableDragStartListener(
                            index: i,
                            child: SizedBox(
                              width: 36,
                              height: 36,
                              child: Icon(
                                Icons.drag_handle,
                                color: c.textSecondary,
                              ),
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