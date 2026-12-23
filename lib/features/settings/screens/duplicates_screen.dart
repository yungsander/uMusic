import 'package:flutter/services.dart' show PlatformException;
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:provider/provider.dart';
import '../../../core/services/duplicate_finder.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/song_utils.dart';
import '../../../widgets/aero.dart';
import '../../library/providers/library_provider.dart';
import '../../player/providers/player_provider.dart';

class DuplicatesScreen extends StatefulWidget {
  const DuplicatesScreen({super.key});

  @override
  State<DuplicatesScreen> createState() => _DuplicatesScreenState();
}

class _DuplicatesScreenState extends State<DuplicatesScreen> {
  bool _scanning = true;
  bool _deleting = false;
  List<DuplicateGroup> _groups = const [];
  final Set<int> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  Future<void> _scan() async {
    if (!mounted) return;
    setState(() {
      _scanning = true;
      _selectedIds.clear();
    });

    final lib = context.read<LibraryProvider>();
    final currentId = context.read<PlayerProvider>().current?.id;
    final groups = await DuplicateFinder.find(
      lib.songs,
      currentSongId: currentId,
    );

    if (!mounted) return;
    // Preselecciona solo duplicados exactos para evitar borrados accidentales.
    final preselected = <int>{};
    for (final g in groups) {
      if (g.type == DuplicateMatchType.exact) {
        for (final id in g.suggestedDeleteIds) {
          if (id != currentId) preselected.add(id);
        }
      }
    }

    setState(() {
      _groups = groups;
      _selectedIds.addAll(preselected);
      _scanning = false;
    });
  }

  void _selectSuggested({required bool exactOnly, int? currentId}) {
    setState(() {
      _selectedIds.clear();
      for (final g in _groups) {
        if (exactOnly && g.type != DuplicateMatchType.exact) continue;
        for (final id in g.suggestedDeleteIds) {
          if (id != currentId) _selectedIds.add(id);
        }
      }
    });
  }

  void _toggleSong(int songId, int? currentId) {
    if (songId == currentId) return;
    setState(() {
      if (!_selectedIds.remove(songId)) {
        _selectedIds.add(songId);
      }
    });
  }

  int get _selectedBytes {
    var total = 0;
    for (final g in _groups) {
      for (final s in g.songs) {
        if (_selectedIds.contains(s.id)) total += s.size;
      }
    }
    return total;
  }

  Future<void> _confirmAndDelete() async {
    if (_selectedIds.isEmpty || _deleting) return;
    final count = _selectedIds.length;
    final sizeLabel = _formatSize(_selectedBytes);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar duplicados'),
        content: Text(
          'Se eliminarán $count ${count == 1 ? 'archivo' : 'archivos'} '
          '($sizeLabel) de tu teléfono.\n\n'
          'Android te pedirá confirmación para borrarlos.',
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
    if (ok != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final lib = context.read<LibraryProvider>();
    final idsToDelete = _selectedIds.toList();

    setState(() => _deleting = true);
    try {
      final deleted = await DuplicateFinder.deleteSongs(idsToDelete);
      if (!mounted) return;
      if (deleted) {
        await lib.load();
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Se eliminaron $count ${count == 1 ? 'duplicado' : 'duplicados'} ($sizeLabel)',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        await _scan();
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message ?? 'No se pudieron eliminar los archivos'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final currentId =
        context.select<PlayerProvider, int?>((p) => p.current?.id);

    final exactCount =
        _groups.where((g) => g.type == DuplicateMatchType.exact).length;
    final metaCount = _groups.length - exactCount;

    return AeroScaffold(
      appBar: AppBar(
        title: const Text('Canciones repetidas'),
        actions: [
          IconButton(
            tooltip: 'Volver a analizar',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: (_scanning || _deleting) ? null : _scan,
          ),
        ],
      ),
      body: _scanning
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 14),
                  Text(
                    'Analizando archivos de la biblioteca…',
                    style: TextStyle(color: c.textSecondary, fontSize: 14),
                  ),
                ],
              ),
            )
          : _groups.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 52,
                          color: c.primary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No se encontraron canciones repetidas',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Tu biblioteca visible está limpia.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
                  itemCount: _groups.length + 1,
                  itemBuilder: (_, i) {
                    if (i == 0) {
                      return _summaryCard(
                        c,
                        exactCount: exactCount,
                        metaCount: metaCount,
                        currentId: currentId,
                      );
                    }
                    return _groupCard(c, _groups[i - 1], currentId);
                  },
                ),
      bottomNavigationBar: (!_scanning && _selectedIds.isNotEmpty)
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                child: FilledButton.icon(
                  onPressed: _deleting ? null : _confirmAndDelete,
                  icon: _deleting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.delete_outline_rounded),
                  label: Text(
                    'Eliminar ${_selectedIds.length} '
                    '(${_formatSize(_selectedBytes)})',
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _summaryCard(
    AeroColors c, {
    required int exactCount,
    required int metaCount,
    required int? currentId,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        blur: false,
        radius: 20,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_groups.length} ${_groups.length == 1 ? 'grupo detectado' : 'grupos detectados'} '
              '($exactCount ${exactCount == 1 ? 'exacto' : 'exactos'} · '
              '$metaCount ${metaCount == 1 ? 'posible' : 'posibles'})',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Se recomienda conservar la copia de mayor calidad. '
              'Marca únicamente las que quieras borrar.',
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                if (exactCount > 0)
                  TextButton(
                    onPressed: () => _selectSuggested(
                      exactOnly: true,
                      currentId: currentId,
                    ),
                    child: const Text('Solo exactos'),
                  ),
                TextButton(
                  onPressed: () => _selectSuggested(
                    exactOnly: false,
                    currentId: currentId,
                  ),
                  child: const Text('Sugeridos'),
                ),
                TextButton(
                  onPressed: () => setState(() => _selectedIds.clear()),
                  child: const Text('Limpiar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupCard(AeroColors c, DuplicateGroup group, int? currentId) {
    final isExact = group.type == DuplicateMatchType.exact;
    final allSelected = group.songs.every((s) => _selectedIds.contains(s.id));

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        blur: false,
        radius: 18,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isExact ? Icons.copy_all_rounded : Icons.compare_rounded,
                  size: 16,
                  color: isExact ? c.primary : c.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    isExact ? 'Archivo idéntico' : 'Mismo tema (posible)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isExact ? c.primary : c.textSecondary,
                    ),
                  ),
                ),
                Text(
                  '${group.songs.length} copias',
                  style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final song in group.songs)
              _songRow(
                c,
                song: song,
                isRecommended: song.id == group.recommendedKeepId,
                isPlaying: song.id == currentId,
                checked: _selectedIds.contains(song.id),
                onTap: () => _toggleSong(song.id, currentId),
              ),
            if (allSelected)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 4),
                child: Text(
                  'Aviso: marcaste todas las copias de esta canción.',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _songRow(
    AeroColors c, {
    required SongModel song,
    required bool isRecommended,
    required bool isPlaying,
    required bool checked,
    required VoidCallback onTap,
  }) {
    final ext = _extOf(song.data).toUpperCase();
    final folder = _shortPath(song.data);
    final meta = [
      song.artistName,
      if (ext.isNotEmpty) ext,
      _formatDuration(song.duration ?? 0),
      _formatSize(song.size),
    ].join(' · ');

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: isPlaying ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Checkbox(
              value: checked,
              onChanged: isPlaying ? null : (_) => onTap(),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                      if (isPlaying)
                        _badge(c, 'En reproducción')
                      else if (!checked && isRecommended)
                        _badge(c, 'Se conserva'),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                  ),
                  Text(
                    folder,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: c.textSecondary.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(AeroColors c, String label) {
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: c.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: c.primary,
        ),
      ),
    );
  }

  String _extOf(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return '';
    return path.substring(dot + 1);
  }

  String _shortPath(String path) {
    const prefix = '/storage/emulated/0/';
    final normalized = path.replaceAll('\\', '/');
    if (normalized.toLowerCase().startsWith(prefix)) {
      return normalized.substring(prefix.length);
    }
    return normalized;
  }

  String _formatDuration(int ms) {
    final totalSec = ms ~/ 1000;
    final min = totalSec ~/ 60;
    final sec = (totalSec % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    return '${(mb / 1024).toStringAsFixed(2)} GB';
  }
}