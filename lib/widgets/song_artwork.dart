import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/services/artwork_service.dart';
import '../core/services/windows_library.dart';
import '../core/theme/app_theme.dart';

/// Paleta dominante y de acento extraída de la carátula de una canción.
class ArtworkPalette {
  final Color dominant;
  final Color vibrant;
  final Color secondary;
  final bool isMonochrome;

  const ArtworkPalette({
    required this.dominant,
    required this.vibrant,
    required this.secondary,
    this.isMonochrome = false,
  });
}

/// Extrae y cachea paletas de color a partir de las carátulas en memoria.
class ArtworkPaletteCache {
  static final Map<int, ArtworkPalette?> _cache = {};
  static final Map<int, Future<ArtworkPalette?>> _pending = {};
  static const int _maxEntries = 64;

  static bool has(int id) => _cache.containsKey(id);
  static ArtworkPalette? peek(int id) => _cache[id];

  static void invalidate(int id) {
    _cache.remove(id);
  }

  static void clearMissing() {
    _cache.removeWhere((_, v) => v == null);
  }

  static void clearAll() {
    _cache.clear();
  }

  static Future<ArtworkPalette?> forSong(int id) {
    if (_cache.containsKey(id)) {
      return SynchronousFuture(_cache[id]);
    }

    return _pending.putIfAbsent(id, () async {
      ArtworkPalette? palette;
      try {
        final bytes = await ArtworkCache.load(id, size: 150);
        if (bytes != null && bytes.isNotEmpty) {
          palette = await _extractFromBytes(bytes);
        }
      } catch (_) {
        palette = null;
      }

      _cache[id] = palette;
      if (_cache.length > _maxEntries) {
        _cache.remove(_cache.keys.first);
      }
      _pending.remove(id);
      return palette;
    });
  }

  static Future<ArtworkPalette?> _extractFromBytes(Uint8List bytes) async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 48,
        targetHeight: 48,
      );
      final frame = await codec.getNextFrame();
      image = frame.image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      return _quantize(data.buffer.asUint8List());
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  static ArtworkPalette _quantize(Uint8List rgba) {
    const bucketCount = 24; // 15° por cada sector de matiz
    final weights = List<double>.filled(bucketCount, 0.0);
    final sumR = List<double>.filled(bucketCount, 0.0);
    final sumG = List<double>.filled(bucketCount, 0.0);
    final sumB = List<double>.filled(bucketCount, 0.0);

    var totalChromaticWeight = 0.0;
    var neutralPixels = 0;

    for (var i = 0; i + 3 < rgba.length; i += 4) {
      final a = rgba[i + 3];
      if (a < 180) continue;

      final r = rgba[i];
      final g = rgba[i + 1];
      final b = rgba[i + 2];
      final hsl = HSLColor.fromColor(Color.fromARGB(255, r, g, b));

      if (hsl.saturation < 0.14 ||
          hsl.lightness < 0.07 ||
          hsl.lightness > 0.93) {
        neutralPixels++;
        continue;
      }

      final bucket = (hsl.hue / (360.0 / bucketCount)).floor() % bucketCount;
      final midBias = 1.0 - (hsl.lightness - 0.5).abs() * 1.1;
      final w = (0.25 + hsl.saturation * 1.6) * math.max(0.2, midBias);

      weights[bucket] += w;
      sumR[bucket] += r * w;
      sumG[bucket] += g * w;
      sumB[bucket] += b * w;
      totalChromaticWeight += w;
    }

    if (totalChromaticWeight < 14.0 ||
        (neutralPixels > 1800 && totalChromaticWeight < 28.0)) {
      return const ArtworkPalette(
        dominant: Color(0xFF94A3B8),
        vibrant: Color(0xFF7DD3FC),
        secondary: Color(0xFFCBD5E1),
        isMonochrome: true,
      );
    }

    Color bucketColor(int idx) {
      final w = weights[idx];
      return Color.fromARGB(
        255,
        (sumR[idx] / w).round().clamp(0, 255),
        (sumG[idx] / w).round().clamp(0, 255),
        (sumB[idx] / w).round().clamp(0, 255),
      );
    }

    var dominantIdx = 0;
    for (var i = 1; i < bucketCount; i++) {
      if (weights[i] > weights[dominantIdx]) {
        dominantIdx = i;
      }
    }

    final dominant = bucketColor(dominantIdx);
    final domHsl = HSLColor.fromColor(dominant);
    final maxW = weights[dominantIdx];

    double hueDistance(double h1, double h2) {
      final d = (h1 - h2).abs() % 360.0;
      return d > 180.0 ? 360.0 - d : d;
    }

    // Busca el tono más vibrante y distinto al dominante
    int? vibrantIdx;
    var bestVibScore = -1.0;
    for (var i = 0; i < bucketCount; i++) {
      if (weights[i] <= maxW * 0.06) continue;
      final candidate = bucketColor(i);
      final hsl = HSLColor.fromColor(candidate);
      if (hueDistance(hsl.hue, domHsl.hue) < 26.0) continue;

      final prominence = (weights[i] / maxW).clamp(0.0, 1.0);
      final score = hsl.saturation * (0.45 + 0.55 * prominence);
      if (score > bestVibScore) {
        bestVibScore = score;
        vibrantIdx = i;
      }
    }

    final vibrant = vibrantIdx != null
        ? bucketColor(vibrantIdx)
        : domHsl
            .withHue((domHsl.hue + 26.0) % 360.0)
            .withSaturation(math.min(1.0, domHsl.saturation + 0.12))
            .toColor();
    final vibHsl = HSLColor.fromColor(vibrant);

    // Tercer matiz complementario/análogo para las cintas Aero
    int? secondaryIdx;
    var bestSecScore = -1.0;
    for (var i = 0; i < bucketCount; i++) {
      if (weights[i] <= maxW * 0.04) continue;
      final candidate = bucketColor(i);
      final hsl = HSLColor.fromColor(candidate);
      if (hueDistance(hsl.hue, domHsl.hue) < 24.0 ||
          hueDistance(hsl.hue, vibHsl.hue) < 24.0) {
        continue;
      }
      final score = hsl.saturation * (0.4 + 0.6 * (weights[i] / maxW));
      if (score > bestSecScore) {
        bestSecScore = score;
        secondaryIdx = i;
      }
    }

    final secondary = secondaryIdx != null
        ? bucketColor(secondaryIdx)
        : vibHsl.withHue((vibHsl.hue + 34.0) % 360.0).toColor();

    return ArtworkPalette(
      dominant: dominant,
      vibrant: vibrant,
      secondary: secondary,
    );
  }
}

/// Guarda las carátulas en memoria para no pedirlas al sistema en cada scroll.
/// Las grandes (reproductor) y las pequeñas (listas) van en cachés separadas.
class ArtworkCache {
  static const String _prefAutoFetch = 'auto_fetch_artwork';
  static const int _maxSmall = 400;
  static const int _maxLarge = 16;
  static const int _maxConcurrentFetches = 2;

  static final OnAudioQuery _query = OnAudioQuery();
  static final Map<String, Uint8List?> _small = {};
  static final Map<String, Uint8List?> _large = {};
  static final Map<String, Future<Uint8List?>> _pending = {};
  static final Map<int, SongModel> _songsById = {};
  static final Set<int> _attemptedOnline = {};
  static final Queue<SongModel> _fetchQueue = Queue<SongModel>();

  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static final ValueNotifier<bool> autoFetchNotifier =
      ValueNotifier<bool>(false);

  static bool _prefsLoaded = false;
  static bool _autoFetch = false;
  static int _activeFetches = 0;

  static Map<String, Uint8List?> _mapFor(int size) =>
      size >= 400 ? _large : _small;

  static String _key(int id, int size) => '$id:$size';

  static void _trim(Map<String, Uint8List?> map, int max) {
    while (map.length > max) {
      map.remove(map.keys.first);
    }
  }

  static bool has(int id, int size) =>
      _mapFor(size).containsKey(_key(id, size));

  static Uint8List? peek(int id, int size) => _mapFor(size)[_key(id, size)];

  /// Carga la preferencia de búsqueda automática de portadas en línea.
  static Future<void> ensureLoaded() async {
    if (_prefsLoaded) return;
    _prefsLoaded = true;
    final prefs = await SharedPreferences.getInstance();
    _autoFetch = prefs.getBool(_prefAutoFetch) ?? false;
    autoFetchNotifier.value = _autoFetch;
  }

  static Future<void> setAutoFetch(bool value) async {
    _prefsLoaded = true;
    _autoFetch = value;
    autoFetchNotifier.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefAutoFetch, value);
    if (value) {
      _attemptedOnline.clear();
      clearMissing();
    } else {
      _fetchQueue.clear();
    }
  }

  /// Registra los metadatos de la biblioteca para buscar portadas sin cambiar
  /// el constructor de SongArtwork. No llamar dentro de build().
  static void registerSongs(List<SongModel> songs) {
    var added = false;
    for (final s in songs) {
      if (!_songsById.containsKey(s.id)) {
        added = true;
      }
      _songsById[s.id] = s;
    }
    if (added && (_small.isNotEmpty || _large.isNotEmpty)) {
      clearMissing();
    }
  }

  /// Olvida las carátulas guardadas de una canción.
  static void invalidate(int id) {
    _small.removeWhere((key, _) => key.startsWith('$id:'));
    _large.removeWhere((key, _) => key.startsWith('$id:'));
    _attemptedOnline.remove(id);
    ArtworkPaletteCache.invalidate(id);
    revision.value++;
  }

  /// Fija la carátula de una canción sin esperar a que Android la actualice.
  static void override(int id, Uint8List bytes) {
    _small.removeWhere((key, _) => key.startsWith('$id:'));
    _large.removeWhere((key, _) => key.startsWith('$id:'));
    _small[_key(id, 150)] = bytes;
    _large[_key(id, 800)] = bytes;
    _trim(_small, _maxSmall);
    _trim(_large, _maxLarge);
    ArtworkPaletteCache.invalidate(id);
    revision.value++;
  }

  /// Reintenta las entradas sin carátula (p. ej. tras un escaneo por lotes).
  static void clearMissing() {
    _small.removeWhere((_, v) => v == null || v.isEmpty);
    _large.removeWhere((_, v) => v == null || v.isEmpty);
    _attemptedOnline.clear();
    ArtworkPaletteCache.clearMissing();
    revision.value++;
  }

  /// Vacía las cachés en memoria (usado al limpiar la caché de portadas).
  static void clearAll() {
    _small.clear();
    _large.clear();
    _attemptedOnline.clear();
    _fetchQueue.clear();
    ArtworkPaletteCache.clearAll();
    revision.value++;
  }

  static Future<Uint8List?> load(int id, {int size = 150}) {
    final map = _mapFor(size);
    final key = _key(id, size);
    if (map.containsKey(key)) return SynchronousFuture(map[key]);

    return _pending.putIfAbsent(key, () async {
      Uint8List? bytes;
      try {
        final path = _songsById[id]?.data;
        final raw = Platform.isWindows
            ? (path == null
                ? null
                : await WindowsLibrary.embeddedArtwork(path))
            : await _query.queryArtwork(
                id,
                ArtworkType.AUDIO,
                format: ArtworkFormat.JPEG,
                size: size,
                quality: 80,
              );
        if (raw != null && raw.isNotEmpty) {
          bytes = raw;
        }
      } catch (_) {
        bytes = null;
      }

      if (bytes == null) {
        await ensureLoaded();
        final song = _songsById[id];
        if (song != null) {
          try {
            final cachedFile =
                await ArtworkService.instance.getCachedArtwork(song);
            if (cachedFile != null) {
              final fileBytes = await cachedFile.readAsBytes();
              if (fileBytes.isNotEmpty) {
                bytes = fileBytes;
              }
            }
          } catch (_) {}

          if (bytes == null && _autoFetch && _attemptedOnline.add(id)) {
            _fetchQueue.add(song);
            _pumpFetchQueue();
          }
        }
      }

      map[key] = bytes;
      final max = size >= 400 ? _maxLarge : _maxSmall;
      _trim(map, max);
      _pending.remove(key);
      return bytes;
    });
  }

  static void _pumpFetchQueue() {
    while (_activeFetches < _maxConcurrentFetches && _fetchQueue.isNotEmpty) {
      final song = _fetchQueue.removeFirst();
      _activeFetches++;
      _runOnlineFetch(song).whenComplete(() {
        _activeFetches--;
        _pumpFetchQueue();
      });
    }
  }

  static Future<void> _runOnlineFetch(SongModel song) async {
    try {
      if (!_autoFetch) return;
      final file = await ArtworkService.instance.fetchArtworkIfMissing(song);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;
      override(song.id, bytes);
    } catch (_) {
      // Fallo silencioso: se volverá a intentar según el TTL de ArtworkService.
    }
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
