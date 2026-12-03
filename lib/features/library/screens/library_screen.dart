import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/text_utils.dart';
import '../../../widgets/aero.dart';
import '../../../widgets/mini_player.dart';
import '../../collections/providers/playlists_provider.dart';
import '../../collections/screens/playlist_screen.dart';
import '../../collections/widgets/name_dialog.dart';
import '../../collections/widgets/playlist_tile.dart';
import '../../player/providers/player_provider.dart';
import '../providers/library_provider.dart';
import '../widgets/category_chips.dart';
import '../widgets/group_tile.dart';
import '../widgets/search_field.dart';
import '../widgets/song_tile.dart';
import 'group_screen.dart';
import '../widgets/sort_button.dart';
import '../../settings/options_menu_button.dart';
import '../../settings/settings_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final lib = context.read<LibraryProvider>();
      final player = context.read<PlayerProvider>();
      await lib.load();
      await player.restoreSession(lib.songsFor);
    });
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryProvider>();
    final currentId =
        context.select<PlayerProvider, int?>((p) => p.current?.id);

    return AeroScaffold(
      appBar: AppBar(
        centerTitle: true,
        leading: const OptionsMenuButton(),
        title: const Text(
          'uMusic',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
        actions: const [SortButton()],
      ),
      body: Column(
        children: [
          const SearchField(),
          const CategoryChips(),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: KeyedSubtree(
                key: ValueKey(lib.tab),
                child: _content(lib, currentId),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }

  Widget _message(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: context.aero.textSecondary,
            ),
          ),
        ),
      );

  Widget _content(LibraryProvider lib, int? currentId) {
    if (lib.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (lib.permissionDenied) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Necesitamos acceso a tu música'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => lib.load(),
              child: const Text('Dar permiso'),
            ),
          ],
        ),
      );
    }
    if (lib.songs.isEmpty) {
      if (lib.totalDetectedSongs > 0) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Todas las carpetas de música están ocultas',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    color: context.aero.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const SettingsScreen(),
                    ),
                  ),
                  child: const Text('Configurar carpetas'),
                ),
              ],
            ),
          ),
        );
      }
      return _message('No se encontraron canciones');
    }

    switch (lib.tab) {
      case LibraryTab.songs:
        return _songsView(lib, currentId);
      case LibraryTab.favorites:
        return _favoritesView(lib, currentId);
      case LibraryTab.playlists:
        return _playlistsView(lib);
      case LibraryTab.folders:
      case LibraryTab.albums:
      case LibraryTab.artists:
      case LibraryTab.genres:
        return _groupsView(lib);
    }
  }

  // ---------- Canciones ----------

  Widget _songsView(LibraryProvider lib, int? currentId) {
    if (lib.visibleSongs.isEmpty) {
      return _message('Sin resultados para «${lib.query}»');
    }
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      itemCount: lib.visibleSongs.length,
      itemBuilder: (_, i) {
        final song = lib.visibleSongs[i];
        return SongTile(
          song: song,
          isCurrent: song.id == currentId,
          onTap: () =>
              context.read<PlayerProvider>().playQueue(lib.visibleSongs, i),
        );
      },
    );
  }

  // ---------- Favoritos ----------

  Widget _favoritesView(LibraryProvider lib, int? currentId) {
    final favoriteIds = context.watch<PlaylistsProvider>().favoriteIds;
    final songs =
        lib.songsFor(favoriteIds).where(lib.matchesQuery).toList();

    if (songs.isEmpty) {
      return _message(
        favoriteIds.isEmpty
            ? 'Aún no tienes favoritos.\nMantén presionada una canción para agregarla.'
            : 'Sin resultados para «${lib.query}»',
      );
    }
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      itemCount: songs.length,
      itemBuilder: (_, i) {
        final song = songs[i];
        return SongTile(
          song: song,
          isCurrent: song.id == currentId,
          onTap: () => context.read<PlayerProvider>().playQueue(songs, i),
        );
      },
    );
  }

  // ---------- Playlists ----------

  Widget _playlistsView(LibraryProvider lib) {
    final collections = context.watch<PlaylistsProvider>();
    final q = normalize(lib.query);
    final items = collections.playlists
        .where((p) => q.isEmpty || normalize(p.name).contains(q))
        .toList();

    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      itemCount: items.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) return _newPlaylistTile(collections);

        final p = items[i - 1];
        final songs = lib.songsFor(p.songIds);
        return PlaylistTile(
          playlist: p,
          coverSongId: songs.isEmpty ? null : songs.first.id,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PlaylistScreen(playlistId: p.id),
            ),
          ),
          onRename: () async {
            final name = await promptName(
              context,
              title: 'Renombrar playlist',
              initial: p.name,
            );
            if (name != null) collections.renamePlaylist(p.id, name);
          },
          onDelete: () => _confirmDelete(p, collections),
        );
      },
    );
  }

  Widget _newPlaylistTile(PlaylistsProvider collections) {
    final c = context.aero;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      child: GlassTile(
        onTap: () async {
          final name = await promptName(
            context,
            title: 'Nueva playlist',
            confirmLabel: 'Crear',
          );
          if (name != null) collections.createPlaylist(name);
        },
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: c.primary.withValues(alpha: 0.18),
              ),
              child: Icon(Icons.add, color: c.primary),
            ),
            const SizedBox(width: 12),
            Text(
              'Nueva playlist',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: c.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    Playlist playlist,
    PlaylistsProvider collections,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar playlist'),
        content: Text(
          'Se eliminará «${playlist.name}». '
          'Las canciones no se borran de tu teléfono.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok == true) collections.deletePlaylist(playlist.id);
  }

  // ---------- Álbumes, artistas y géneros ----------

  Widget _groupsView(LibraryProvider lib) {
    if (lib.visibleGroups.isEmpty) {
      return _message('Sin resultados para «${lib.query}»');
    }
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      itemCount: lib.visibleGroups.length,
      itemBuilder: (_, i) {
        final group = lib.visibleGroups[i];
        return GroupTile(
          group: group,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => GroupScreen(group: group)),
          ),
        );
      },
    );
  }
}