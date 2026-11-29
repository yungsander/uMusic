import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../widgets/aero.dart';
import '../../../widgets/mini_player.dart';
import '../../player/providers/player_provider.dart';
import '../providers/library_provider.dart';
import '../widgets/song_tile.dart';

class GroupScreen extends StatelessWidget {
  final SongGroup group;

  const GroupScreen({super.key, required this.group});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryProvider>();
    // Solo las que siguen existiendo (por si se borró alguna)
    final songs = group.songs.where((s) => lib.hasSong(s.id)).toList();
    final currentId =
        context.select<PlayerProvider, int?>((p) => p.current?.id);

    return AeroScaffold(
      appBar: AppBar(
        title: Text(
          group.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.only(top: 4, bottom: 12),
        itemCount: songs.length,
        itemBuilder: (_, i) => SongTile(
          song: songs[i],
          isCurrent: songs[i].id == currentId,
          onTap: () => context.read<PlayerProvider>().playQueue(songs, i),
        ),
      ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }
}