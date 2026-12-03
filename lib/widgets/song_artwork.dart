import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../core/theme/app_theme.dart';

/// Guarda las carátulas en memoria para no pedirlas al sistema en cada scroll.
/// Las grandes (reproductor) y las pequeñas (listas) van en cachés separadas.
class ArtworkCache {
  static final OnAudioQuery _query = OnAudioQuery();
  static final Map<String, Uint8List?> _small = {};
  static final Map<String, Uint8List?> _large = {};
  static final Map<String, Future<Uint8List?>> _pending = {};
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static const int _maxSmall = 400;
  static const int _maxLarge = 16;

  static Map<String, Uint8List?> _mapFor(int size) =>
      size >= 400 ? _large : _small;

  static String _key(int id, int size) => '$id:$size';

  static bool has(int id, int size) =>
      _mapFor(size).containsKey(_key(id, size));

  static Uint8List? peek(int id, int size) => _mapFor(size)[_key(id, size)];

  /// Olvida las carátulas guardadas de una canción.
  static void invalidate(int id) {
    _small.removeWhere((key, _) => key.startsWith('$id:'));
    _large.removeWhere((key, _) => key.startsWith('$id:'));
    revision.value++;
  }

  /// Fija la carátula de una canción sin esperar a que Android la actualice.
  static void override(int id, Uint8List bytes) {
    _small[_key(id, 150)] = bytes;
    _large[_key(id, 800)] = bytes;
    revision.value++;
  }

  static Future<Uint8List?> load(int id, {int size = 150}) {
    final map = _mapFor(size);
    final key = _key(id, size);
    if (map.containsKey(key)) return SynchronousFuture(map[key]);

    return _pending.putIfAbsent(key, () async {
      Uint8List? bytes;
      try {
        bytes = await _query.queryArtwork(
          id,
          ArtworkType.AUDIO,
          format: ArtworkFormat.JPEG,
          size: size,
          quality: 80,
        );
      } catch (_) {
        bytes = null;
      }
      map[key] = bytes;
      final max = size >= 400 ? _maxLarge : _maxSmall;
      if (map.length > max) map.remove(map.keys.first);
      _pending.remove(key);
      return bytes;
    });
  }
}

class SongArtwork extends StatefulWidget {
  final int id;
  final double size;
  final double radius;
  final int resolution;
  final double iconSize;

  const SongArtwork({
    super.key,
    required this.id,
    this.size = 46,
    this.radius = 14,
    this.resolution = 150,
    this.iconSize = 24,
  });

  @override
  State<SongArtwork> createState() => _SongArtworkState();
}

class _SongArtworkState extends State<SongArtwork> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    ArtworkCache.revision.addListener(_onCacheChanged);
    _resolve();
  }

  @override
  void didUpdateWidget(covariant SongArtwork old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id || old.resolution != widget.resolution) {
      _resolve();
    }
  }

  @override
  void dispose() {
    ArtworkCache.revision.removeListener(_onCacheChanged);
    super.dispose();
  }

  void _onCacheChanged() {
    if (!mounted) return;
    final id = widget.id;
    final res = widget.resolution;

    if (ArtworkCache.has(id, res)) {
      final next = ArtworkCache.peek(id, res);
      if (!identical(_bytes, next)) {
        setState(() => _bytes = next);
      }
    } else {
      _resolve();
    }
  }

  void _resolve() {
    final id = widget.id;
    final res = widget.resolution;

    if (ArtworkCache.has(id, res)) {
      _bytes = ArtworkCache.peek(id, res);
      return;
    }

    // Mientras carga se conserva la imagen anterior (sin parpadeos)
    ArtworkCache.load(id, size: res).then((b) {
      if (!mounted || id != widget.id || res != widget.resolution) return;
      setState(() => _bytes = b);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final bytes = _bytes;
    final radius = BorderRadius.circular(widget.radius);

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: ClipRRect(
        borderRadius: radius,
        child: (bytes == null || bytes.isEmpty)
            ? Container(
                decoration: BoxDecoration(
                  color: c.placeholder,
                  border: Border.all(color: c.border),
                  borderRadius: radius,
                ),
                child: Icon(
                  Icons.music_note_outlined,
                  size: widget.iconSize,
                  color: c.textSecondary,
                ),
              )
            : Image.memory(
                bytes,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                cacheWidth: (widget.size * dpr).round(),
                filterQuality: FilterQuality.medium,
              ),
      ),
    );
  }
}