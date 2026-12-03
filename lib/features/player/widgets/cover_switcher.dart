import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import '../../../widgets/song_artwork.dart';

/// Portada grande con transición al cambiar de canción: la nueva entra
/// deslizándose y la anterior sale hacia el lado contrario.
class CoverSwitcher extends StatefulWidget {
  final int songId;
  final int queueIndex;
  final double size;

  /// Canciones vecinas en la cola: se preparan de antemano.
  final List<int> neighborIds;

  const CoverSwitcher({
    super.key,
    required this.songId,
    required this.queueIndex,
    required this.size,
    this.neighborIds = const [],
  });

  @override
  State<CoverSwitcher> createState() => _CoverSwitcherState();
}

class _CoverSwitcherState extends State<CoverSwitcher> {
  late int _shownId = widget.songId;
  int _direction = 1;
  bool _didInitialPrefetch = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitialPrefetch) {
      _didInitialPrefetch = true;
      _prefetch();
    }
  }

  @override
  void didUpdateWidget(CoverSwitcher old) {
    super.didUpdateWidget(old);

    if (widget.songId != old.songId) {
      final direction = widget.queueIndex >= old.queueIndex ? 1 : -1;
      _change(widget.songId, direction);
    }
    if (!listEquals(widget.neighborIds, old.neighborIds)) _prefetch();
  }

  /// Carga la imagen y la deja decodificada, lista para mostrarse al instante.
  Future<void> _warm(int id) async {
    final bytes = await ArtworkCache.load(id, size: 800);
    if (bytes == null || bytes.isEmpty || !mounted) return;
    final width =
        (widget.size * MediaQuery.devicePixelRatioOf(context)).round();
    await precacheImage(ResizeImage(MemoryImage(bytes), width: width), context);
  }

  void _prefetch() {
    for (final id in widget.neighborIds) {
      _warm(id).catchError((Object _) {});
      ArtworkCache.load(id, size: 150); // la versión chica, para el mini reproductor
    }
  }

  Future<void> _change(int id, int direction) async {
    // Se prepara la portada nueva antes de mostrarla, para que no salga en blanco
    try {
      await _warm(id).timeout(const Duration(milliseconds: 800));
    } catch (_) {}

    if (!mounted || widget.songId != id) return;
    setState(() {
      _shownId = id;
      _direction = direction;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 380),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          final incoming = child.key == ValueKey(_shownId);
          final dir = _direction.toDouble();

          // La que entra viene del lado de la dirección; la que sale se va al otro
          final slide = Tween<Offset>(
            begin: Offset(incoming ? 0.3 * dir : -0.3 * dir, 0),
            end: Offset.zero,
          ).animate(animation);

          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: slide, child: child),
          );
        },
        child: SongArtwork(
          key: ValueKey(_shownId),
          id: _shownId,
          size: widget.size,
          radius: 26,
          resolution: 800,
          iconSize: 72,
        ),
      ),
    );
  }
}