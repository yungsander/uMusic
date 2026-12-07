import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:provider/provider.dart';
import '../../../core/services/media_deleter.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/aero.dart';
import '../../library/providers/library_provider.dart';
import '../../player/providers/player_provider.dart';
import '../../trimmer/audio_trimmer_screen.dart';
import '../providers/playlists_provider.dart';
import 'name_dialog.dart';
import '../../../core/services/tag_editor.dart';
import '../../tags/tag_editor_screen.dart';

const Color kHeartColor = Color(0xFFE5486B);

/// Menú de una canción: cola, favorito, playlist y eliminar.
Future<void> showSongOptions(BuildContext context, SongModel song) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    elevation: 0,
    isScrollControlled: true,
    builder: (_) => GlassSheetFrame(
      child: _SongOptions(song: song, parentContext: context),
    ),
  );
}

/// Lista de playlists para agregar la canción.
Future<void> showPlaylistPicker(BuildContext context, SongModel song) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    elevation: 0,
    isScrollControlled: true,
    builder: (_) => GlassSheetFrame(
      child: _PlaylistPicker(song: song, parentContext: context),
    ),
  );
}

void _toastWith(ScaffoldMessengerState messenger, String text) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
}

void _toast(BuildContext context, String text) =>
    _toastWith(ScaffoldMessenger.of(context), text);

/// Pide confirmación, borra el archivo del teléfono y limpia la app.
Future<void> _confirmAndDelete(BuildContext context, SongModel song) async {
  final messenger = ScaffoldMessenger.of(context);
  final library = context.read<LibraryProvider>();
  final player = context.read<PlayerProvider>();
  final collections = context.read<PlaylistsProvider>();

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Eliminar canción'),
      content: Text(
        'Se borrará «${song.title}» de tu teléfono.\n'
        'Esta acción no se puede deshacer.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFD64545),
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Eliminar'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;

  final deleted = await MediaDeleter.deleteAudio(song.id);
  if (!deleted) {
    _toastWith(messenger, 'No se eliminó la canción');
    return;
  }

  await player.handleDeleted(song.id);
  collections.forgetSong(song.id);
  library.removeSong(song.id);
  _toastWith(messenger, 'Canción eliminada');
}

class _SongOptions extends StatelessWidget {
  final SongModel song;
  final BuildContext parentContext;

  const _SongOptions({required this.song, required this.parentContext});

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final isFav = context.watch<PlaylistsProvider>().isFavorite(song.id);
    final danger =
        c.isDark ? const Color(0xFFFF7A7A) : const Color(0xFFD64545);
    final maxHeight = MediaQuery.of(context).size.height * 0.85;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Editar etiquetas'),
              onTap: () {
                Navigator.of(context).pop();
                if (!parentContext.mounted) return;
                if (!TagEditor.canEdit(song)) {
                  _toast(
                    parentContext,
                    'No se pueden editar las etiquetas de archivos ${TagEditor.formatLabel(song)}',
                  );
                  return;
                }
                Navigator.of(parentContext).push(
                  MaterialPageRoute(
                    builder: (_) => TagEditorScreen(song: song),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.content_cut_rounded),
              title: const Text('Recortar / Crear tono'),
              onTap: () {
                Navigator.of(context).pop();
                if (!parentContext.mounted) return;
                Navigator.of(parentContext).push(
                  MaterialPageRoute(
                    builder: (_) => AudioTrimmerScreen(song: song),
                  ),
                );
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.playlist_play),
              title: const Text('Reproducir a continuación'),
              onTap: () {
                final player = context.read<PlayerProvider>();
                Navigator.of(context).pop();
                player.playNext(song);
                if (parentContext.mounted) {
                  _toast(parentContext, 'Se reproducirá a continuación');
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.queue),
              title: const Text('Agregar a la cola'),
              onTap: () async {
                final player = context.read<PlayerProvider>();
                Navigator.of(context).pop();
                final added = await player.addToQueue(song);
                if (parentContext.mounted) {
                  _toast(
                    parentContext,
                    added ? 'Agregada a la cola' : 'Ya está en la cola',
                  );
                }
              },
            ),
            ListTile(
              leading: Icon(
                isFav ? Icons.favorite : Icons.favorite_border,
                color: kHeartColor,
              ),
              title: Text(isFav ? 'Quitar de favoritos' : 'Agregar a favoritos'),
              onTap: () {
                context.read<PlaylistsProvider>().toggleFavorite(song.id);
                Navigator.of(context).pop();
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add),
              title: const Text('Agregar a una playlist'),
              onTap: () {
                Navigator.of(context).pop();
                if (parentContext.mounted) showPlaylistPicker(parentContext, song);
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(Icons.delete_outline, color: danger),
              title: Text(
                'Eliminar del dispositivo',
                style: TextStyle(color: danger),
              ),
              onTap: () {
                Navigator.of(context).pop();
                if (parentContext.mounted) _confirmAndDelete(parentContext, song);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaylistPicker extends StatelessWidget {
  final SongModel song;
  final BuildContext parentContext;

  const _PlaylistPicker({required this.song, required this.parentContext});

  Future<void> _createNew(BuildContext context) async {
    final provider = context.read<PlaylistsProvider>();
    Navigator.of(context).pop();
    if (!parentContext.mounted) return;

    final name = await promptName(
      parentContext,
      title: 'Nueva playlist',
      confirmLabel: 'Crear',
    );
    if (name == null) return;

    provider.createPlaylist(name, songIds: [song.id]);
    if (parentContext.mounted) _toast(parentContext, 'Agregada a «$name»');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final provider = context.watch<PlaylistsProvider>();
    final maxHeight = MediaQuery.of(context).size.height * 0.55;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text(
              'Agregar a playlist',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Nueva playlist'),
            onTap: () => _createNew(context),
          ),
          for (final p in provider.playlists)
            ListTile(
              leading: const Icon(Icons.queue_music),
              title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${p.songIds.length} canciones'),
              trailing: p.songIds.contains(song.id)
                  ? Icon(Icons.check, color: c.primary)
                  : null,
              onTap: () {
                final added = provider.addToPlaylist(p.id, song.id);
                Navigator.of(context).pop();
                if (parentContext.mounted) {
                  _toast(
                    parentContext,
                    added ? 'Agregada a «${p.name}»' : 'Ya estaba en «${p.name}»',
                  );
                }
              },
            ),
        ],
      ),
    );
  }
}