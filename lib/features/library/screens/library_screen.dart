import 'package:flutter/services.dart' show PlatformException;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/services/m3u_importer.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/text_utils.dart';
import '../../../widgets/aero.dart';
import '../../../widgets/mini_player.dart';
import '../../../widgets/song_artwork.dart';
import '../../collections/providers/playlists_provider.dart';
import '../../collections/screens/playlist_screen.dart';
import '../../collections/screens/smart_playlist_screen.dart';
import '../../collections/widgets/import_m3u_dialog.dart';
import '../../collections/widgets/name_dialog.dart';
import '../../collections/widgets/playlist_tile.dart';
import '../../player/providers/player_provider.dart';
import '../../settings/options_menu_button.dart';
import '../../settings/settings_screen.dart';
import '../providers/library_provider.dart';
import '../widgets/category_chips.dart';
import '../widgets/group_tile.dart';
import '../widgets/search_field.dart';
import '../widgets/song_tile.dart';
import '../widgets/sort_button.dart';
import 'group_screen.dart';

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
      ArtworkCache.registerSongs(lib.songs);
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
              onPressed: () async {
                await lib.load();
                ArtworkCache.registerSongs(lib.songs);
              },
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

  // ---------- Playlists y estadísticas ----------

  Widget _playlistsView(LibraryProvider lib) {
    final collections = context.watch<PlaylistsProvider>();
    final q = normalize(lib.query);
    final items = collections.playlists
        .where((p) => q.isEmpty || normalize(p.name).contains(q))
        .toList();

    final showSmartSection = q.isEmpty;
    final headerCount = showSmartSection ? 5 : 2;

    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      itemCount: items.length + headerCount,
      itemBuilder: (_, i) {
        if (showSmartSection) {
          if (i == 0) return _listeningStatsCard(collections);
          if (i == 1) {
            final count = lib.songsFor(collections.mostPlayedIds).length;
            return _smartPlaylistTile(
              icon: Icons.local_fire_department_rounded,
              title: 'Más reproducidas',
              subtitle: count == 0
                  ? 'Sin registros aún'
                  : '$count ${count == 1 ? 'canción' : 'canciones'}',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const SmartPlaylistScreen(
                    type: SmartPlaylistType.mostPlayed,
                  ),
                ),
              ),
            );
          }
          if (i == 2) {
            final count = lib.songsFor(collections.recentlyPlayedIds).length;
            return _smartPlaylistTile(
              icon: Icons.history_rounded,
              title: 'Escuchadas recientemente',
              subtitle: count == 0
                  ? 'Historial vacío'
                  : '$count ${count == 1 ? 'canción' : 'canciones'}',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const SmartPlaylistScreen(
                    type: SmartPlaylistType.recentlyPlayed,
                  ),
                ),
              ),
            );
          }
          if (i == 3) return _newPlaylistTile(collections);
          if (i == 4) return _importPlaylistTile(lib, collections);
        } else {
          if (i == 0) return _newPlaylistTile(collections);
          if (i == 1) return _importPlaylistTile(lib, collections);
        }

        final p = items[i - headerCount];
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

  String _formatListeningDuration(int totalMs) {
    final totalMin = totalMs ~/ 60000;
    if (totalMin < 1) return '< 1 min';
    final hours = totalMin ~/ 60;
    final mins = totalMin % 60;
    if (hours == 0) return '$mins min';
    if (mins == 0) return '$hours h';
    return '$hours h $mins m';
  }

  Widget _listeningStatsCard(PlaylistsProvider collections) {
    final c = context.aero;
    final hasStats =
        collections.totalPlays > 0 || collections.totalListeningMs > 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
      child: GlassCard(
        blur: false,
        radius: 22,
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.insights_rounded, size: 18, color: c.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tu actividad de escucha',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                ),
                if (hasStats)
                  IconButton(
                    tooltip: 'Restablecer estadísticas',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.refresh_rounded,
                      size: 18,
                      color: c.textSecondary,
                    ),
                    onPressed: () => _confirmResetStats(collections),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _statMetric(
                    c,
                    value:
                        _formatListeningDuration(collections.totalListeningMs),
                    label: 'Tiempo escuchado',
                  ),
                ),
                Container(width: 1, height: 28, color: c.border),
                Expanded(
                  child: _statMetric(
                    c,
                    value: collections.totalPlays.toString(),
                    label: 'Reproducciones',
                  ),
                ),
                Container(width: 1, height: 28, color: c.border),
                Expanded(
                  child: _statMetric(
                    c,
                    value: collections.favoriteIds.length.toString(),
                    label: 'Favoritas',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statMetric(
    AeroColors c, {
    required String value,
    required String label,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: c.primary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            color: c.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _smartPlaylistTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final c = context.aero;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      child: GlassTile(
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    c.primary.withValues(alpha: 0.28),
                    c.ribbonB.withValues(alpha: 0.18),
                  ],
                ),
                border: Border.all(color: c.primary.withValues(alpha: 0.35)),
              ),
              child: Icon(icon, color: c.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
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
            Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmResetStats(PlaylistsProvider collections) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restablecer estadísticas'),
        content: const Text(
          'Se pondrán a cero el tiempo escuchado, el conteo de '
          'reproducciones y el historial reciente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restablecer'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await collections.resetStats();
    }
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

  Widget _importPlaylistTile(
    LibraryProvider lib,
    PlaylistsProvider collections,
  ) {
    final c = context.aero;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      child: GlassTile(
        onTap: () => _importM3u(lib, collections),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: c.primary.withValues(alpha: 0.14),
              ),
              child: Icon(Icons.file_upload_outlined, color: c.primary),
            ),
            const SizedBox(width: 12),
            Text(
              'Importar playlist (.m3u)',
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

  Future<void> _importM3u(
    LibraryProvider lib,
    PlaylistsProvider collections,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    M3uImportResult? result;
    try {
      result = await M3uImporter.pickAndParse(lib.songs);
    } on FormatException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    } on PlatformException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message ?? 'No se pudo leer el archivo M3U'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    if (result == null || !mounted) return;

    final name = await showImportM3uDialog(context, result);
    if (name == null || !mounted) return;

    final id = collections.createPlaylist(
      name,
      songIds: result.matchedSongIds,
    );

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Playlist «$name» importada (${result.matchedSongIds.length} canciones)',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );

    navigator.push(
      MaterialPageRoute(
        builder: (_) => PlaylistScreen(playlistId: id),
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