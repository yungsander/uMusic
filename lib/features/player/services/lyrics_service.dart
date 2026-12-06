import 'dart:convert';
import 'dart:io';
import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LyricLine {
  final Duration time;
  final String text;

  const LyricLine(this.time, this.text);
}

class LyricsData {
  final List<LyricLine> lines;
  final bool isSynced;
  final String? trackName;
  final String? artistName;

  const LyricsData({
    required this.lines,
    required this.isSynced,
    this.trackName,
    this.artistName,
  });

  bool get isEmpty => lines.isEmpty;
}

class LyricsCandidate {
  final int id;
  final String trackName;
  final String artistName;
  final String albumName;
  final int durationSeconds;
  final String? syncedLyrics;
  final String? plainLyrics;

  const LyricsCandidate({
    required this.id,
    required this.trackName,
    required this.artistName,
    required this.albumName,
    required this.durationSeconds,
    this.syncedLyrics,
    this.plainLyrics,
  });

  bool get hasSynced => syncedLyrics != null && syncedLyrics!.trim().isNotEmpty;
  bool get hasPlain => plainLyrics != null && plainLyrics!.trim().isNotEmpty;

  factory LyricsCandidate.fromJson(Map<String, dynamic> json) {
    return LyricsCandidate(
      id: (json['id'] as num?)?.toInt() ?? 0,
      trackName: (json['trackName'] as String?) ?? '',
      artistName: (json['artistName'] as String?) ?? '',
      albumName: (json['albumName'] as String?) ?? '',
      durationSeconds: (json['duration'] as num?)?.round() ?? 0,
      syncedLyrics: json['syncedLyrics'] as String?,
      plainLyrics: json['plainLyrics'] as String?,
    );
  }
}

class LyricsService {
  static const _legacyCachePrefix = 'umusic_lyrics_v1_';
  static final Map<int, LyricsData> _memoryCache = {};

  /// Devuelve la letra al instante si ya se cargó en esta sesión.
  static LyricsData? getMemoryCached(int songId) => _memoryCache[songId];

  /// Limpia la caché de una canción (útil al editar sus etiquetas).
  static Future<void> invalidateCache(int songId) async {
    _memoryCache.remove(songId);
    try {
      final file = await _cacheFile(songId);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  /// Formatea la letra actual en estándar LRC aplicando el [offsetMs] calibrado.
  static String formatLrc(
    LyricsData data, {
    SongModel? song,
    int offsetMs = 0,
  }) {
    final buffer = StringBuffer();
    final title = (data.trackName ?? song?.title ?? '').trim();
    final artist = (data.artistName ?? song?.artist ?? '').trim();

    if (title.isNotEmpty) buffer.writeln('[ti:$title]');
    if (artist.isNotEmpty && artist != '<unknown>') {
      buffer.writeln('[ar:$artist]');
    }
    buffer.writeln('[by:uMusic]');

    if (!data.isSynced) {
      for (final line in data.lines) {
        buffer.writeln(line.text);
      }
      return buffer.toString().trimRight();
    }

    for (final line in data.lines) {
      final shifted = line.time - Duration(milliseconds: offsetMs);
      final clamped = shifted.isNegative ? Duration.zero : shifted;

      final minutes = clamped.inMinutes.toString().padLeft(2, '0');
      final seconds = clamped.inSeconds.remainder(60).toString().padLeft(2, '0');
      final hundredths =
          (clamped.inMilliseconds.remainder(1000) ~/ 10).toString().padLeft(2, '0');
      final text = line.text == '•••' ? '' : line.text;

      buffer.writeln('[$minutes:$seconds.$hundredths]$text');
    }

    return buffer.toString().trimRight();
  }

  static Future<bool> _ensureStorageAccess() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    if (await Permission.manageExternalStorage.isGranted) return true;
    final status = await Permission.manageExternalStorage.request();
    return status.isGranted;
  }

  /// Exporta la letra como archivo `.lrc` junto al archivo de audio.
  static Future<File> exportLrcFile(
    SongModel song,
    LyricsData data, {
    int offsetMs = 0,
  }) async {
    final granted = await _ensureStorageAccess();
    if (!granted) {
      throw const FileSystemException(
        'Se requiere permiso de almacenamiento para guardar el archivo .lrc',
      );
    }

    final audioPath = song.data;
    final dot = audioPath.lastIndexOf('.');
    if (dot < 0) {
      throw FileSystemException('Ruta de audio inválida', audioPath);
    }

    final lrcPath = '${audioPath.substring(0, dot)}.lrc';
    final content = formatLrc(data, song: song, offsetMs: offsetMs);
    final file = File(lrcPath);
    await file.writeAsString(content, flush: true);

    // Actualiza la caché en memoria con los tiempos ya calibrados
    final reparsed = parse(
      content,
      trackName: data.trackName ?? song.title,
      artistName: data.artistName ?? song.artist,
    );
    if (!reparsed.isEmpty) {
      _memoryCache[song.id] = reparsed;
    }

    return file;
  }

  /// Limpia títulos típicos descargados de YouTube/SnapTube y separa
  /// "Artista - Canción" cuando el artista figura como desconocido.
  static ({String title, String artist}) cleanMetadata(SongModel song) {
    var title = song.title.trim();
    var artist = (song.artist ?? '').trim();

    final unknownArtist = artist.isEmpty ||
        artist == '<unknown>' ||
        artist.toLowerCase() == 'artista desconocido' ||
        artist.toLowerCase() == 'unknown artist';
    if (unknownArtist) artist = '';

    // Quita "- Topic" de canales autogenerados de YouTube
    artist = artist.replaceAll(
      RegExp(r'\s*-\s*Topic$', caseSensitive: false),
      '',
    );

    // Elimina etiquetas entre paréntesis o corchetes típicas de YouTube
    final noiseBrackets = RegExp(
      r'[\(\[\{][^\)\]\}]*\b('
      r'official|video|audio|lyric|lyrics|letra|visualizer|sub\s*espa[ñn]ol|'
      r'subtitulad[ao]|en\s*vivo|live|hd|hq|4k|8k|remaster(ed)?|clip|mv|m/v|'
      r'prod\.?|explicit|clean|version|versi[oó]n'
      r')\b[^\)\]\}]*[\)\]\}]',
      caseSensitive: false,
    );
    title = title.replaceAll(noiseBrackets, ' ');

    // Corta sufijos después de "|" o "//"
    title = title.replaceAll(RegExp(r'\s*(\||//)\s*.*$'), '');
    title = title.replaceAll(RegExp(r'\s+'), ' ').trim();

    // Si no hay artista en etiquetas pero el título tiene "Artista - Canción"
    if (artist.isEmpty) {
      final split = RegExp(r'^(.+?)\s+[-–—]\s+(.+)$').firstMatch(title);
      if (split != null) {
        artist = split.group(1)!.trim();
        title = split.group(2)!.trim();
      }
    }

    // Quita "ft. ..." o "feat. ..." del título para mejorar la coincidencia
    title = title
        .replaceAll(
          RegExp(r'\s*[\(\[]?\b(ft|feat)\.?\s+[^\)\]]+[\)\]]?',
              caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    return (title: title, artist: artist);
  }

  /// Carga la letra desde .lrc local, etiquetas embebidas, caché en disco o LRCLIB.
  static Future<LyricsData?> loadForSong(SongModel song) async {
    final inMemory = _memoryCache[song.id];
    if (inMemory != null) return inMemory;

    // 1. Archivo .lrc junto al audio en el teléfono
    final sidecar = await _readSidecarLrc(song.data);
    if (sidecar != null) {
      _memoryCache[song.id] = sidecar;
      return sidecar;
    }

    // 2. Letra embebida dentro de las etiquetas del archivo de audio
    final embedded = await _readEmbeddedLyrics(song);
    if (embedded != null) {
      _memoryCache[song.id] = embedded;
      return embedded;
    }

    // 3. Caché offline en disco guardado previamente
    final cached = await _readCache(song.id);
    if (cached != null) {
      _memoryCache[song.id] = cached;
      return cached;
    }

    // 4. Búsqueda automática en LRCLIB
    final cleaned = cleanMetadata(song);
    if (cleaned.title.isEmpty) return null;

    final durationSec =
        song.duration != null ? (song.duration! / 1000).round() : null;

    LyricsCandidate? match;
    if (cleaned.artist.isNotEmpty) {
      match = await _fetchExact(
        title: cleaned.title,
        artist: cleaned.artist,
        durationSeconds: durationSec,
      );
    }

    if (match == null || (!match.hasSynced && !match.hasPlain)) {
      final query = cleaned.artist.isNotEmpty
          ? '${cleaned.artist} ${cleaned.title}'
          : cleaned.title;
      final candidates = await searchCandidates(query);
      match = _pickBestCandidate(candidates, durationSec);
    }

    if (match == null || (!match.hasSynced && !match.hasPlain)) {
      return null;
    }

    return saveCandidate(song.id, match);
  }

  /// Guarda manualmente una letra elegida desde el buscador para usarla offline.
  static Future<LyricsData?> saveCandidate(
    int songId,
    LyricsCandidate candidate,
  ) async {
    final raw = candidate.hasSynced
        ? candidate.syncedLyrics!
        : (candidate.plainLyrics ?? '');
    if (raw.trim().isEmpty) return null;

    final parsed = parse(
      raw,
      trackName: candidate.trackName,
      artistName: candidate.artistName,
    );
    if (parsed.isEmpty) return null;

    await _writeCacheFile(
      songId,
      raw: raw,
      trackName: candidate.trackName,
      artistName: candidate.artistName,
    );

    _memoryCache[songId] = parsed;
    return parsed;
  }

  /// Busca varias opciones en LRCLIB para el buscador manual.
  static Future<List<LyricsCandidate>> searchCandidates(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];

    final uri = Uri.https('lrclib.net', '/api/search', {'q': q});
    final body = await _getJson(uri);
    if (body is! List) return const [];

    final results = <LyricsCandidate>[];
    for (final item in body) {
      if (item is Map<String, dynamic>) {
        final candidate = LyricsCandidate.fromJson(item);
        if (candidate.hasSynced || candidate.hasPlain) {
          results.add(candidate);
        }
      }
    }
    return results;
  }

  static Future<LyricsCandidate?> _fetchExact({
    required String title,
    required String artist,
    int? durationSeconds,
  }) async {
    final params = <String, String>{
      'track_name': title,
      'artist_name': artist,
      if (durationSeconds != null && durationSeconds > 0)
        'duration': durationSeconds.toString(),
    };
    final uri = Uri.https('lrclib.net', '/api/get', params);
    final body = await _getJson(uri);
    if (body is Map<String, dynamic>) {
      return LyricsCandidate.fromJson(body);
    }
    return null;
  }

  static LyricsCandidate? _pickBestCandidate(
    List<LyricsCandidate> candidates,
    int? targetDurationSec,
  ) {
    if (candidates.isEmpty) return null;

    int score(LyricsCandidate c) {
      var s = c.hasSynced ? 1000 : 0;
      if (targetDurationSec != null &&
          targetDurationSec > 0 &&
          c.durationSeconds > 0) {
        final diff = (c.durationSeconds - targetDurationSec).abs();
        s -= diff * 5;
      }
      return s;
    }

    final sorted = List<LyricsCandidate>.of(candidates)
      ..sort((a, b) => score(b).compareTo(score(a)));
    return sorted.first;
  }

  static Future<dynamic> _getJson(Uri uri) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'uMusic/1.2.0 (Android Music Player)',
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response =
          await request.close().timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final text = await response.transform(utf8.decoder).join();
      return jsonDecode(text);
    } catch (e) {
      debugPrint('Error consultando LRCLIB: $e');
      return null;
    } finally {
      client.close();
    }
  }

  static Future<LyricsData?> _readSidecarLrc(String audioPath) async {
    try {
      final dot = audioPath.lastIndexOf('.');
      if (dot < 0) return null;
      final lrcFile = File('${audioPath.substring(0, dot)}.lrc');
      if (!await lrcFile.exists()) return null;
      final content = await lrcFile.readAsString();
      final parsed = parse(content);
      return parsed.isEmpty ? null : parsed;
    } catch (_) {
      return null;
    }
  }

  static Future<LyricsData?> _readEmbeddedLyrics(SongModel song) async {
    try {
      if (song.data.isEmpty) return null;
      final file = File(song.data);
      if (!await file.exists()) return null;

      final metadata = readMetadata(file, getImage: false);
      final rawLyrics = metadata.lyrics;
      if (rawLyrics == null || rawLyrics.trim().isEmpty) return null;

      final parsed = parse(
        rawLyrics,
        trackName: metadata.title ?? song.title,
        artistName: metadata.artist ?? song.artist,
      );
      return parsed.isEmpty ? null : parsed;
    } catch (e) {
      debugPrint('No se pudieron leer letras embebidas: $e');
      return null;
    }
  }

  static Future<File> _cacheFile(int songId) async {
    final supportDir = await getApplicationSupportDirectory();
    final dir = Directory('${supportDir.path}/lyrics');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}/$songId.json');
  }

  static Future<void> _writeCacheFile(
    int songId, {
    required String raw,
    String? trackName,
    String? artistName,
  }) async {
    try {
      final file = await _cacheFile(songId);
      await file.writeAsString(
        jsonEncode({
          'raw': raw,
          'trackName': trackName,
          'artistName': artistName,
        }),
      );
    } catch (e) {
      debugPrint('Error al guardar letra en disco: $e');
    }
  }

  static Future<LyricsData?> _readCache(int songId) async {
    try {
      final file = await _cacheFile(songId);
      if (await file.exists()) {
        final rawJson = await file.readAsString();
        final map = jsonDecode(rawJson) as Map<String, dynamic>;
        final raw = map['raw'] as String?;
        if (raw == null || raw.isEmpty) return null;
        final parsed = parse(
          raw,
          trackName: map['trackName'] as String?,
          artistName: map['artistName'] as String?,
        );
        return parsed.isEmpty ? null : parsed;
      }

      // Migración transparente desde SharedPreferences si existía caché previo
      final prefs = await SharedPreferences.getInstance();
      final legacyKey = '$_legacyCachePrefix$songId';
      final legacyJson = prefs.getString(legacyKey);
      if (legacyJson != null) {
        final map = jsonDecode(legacyJson) as Map<String, dynamic>;
        final raw = map['raw'] as String?;
        await prefs.remove(legacyKey);
        if (raw != null && raw.isNotEmpty) {
          final trackName = map['trackName'] as String?;
          final artistName = map['artistName'] as String?;
          final parsed = parse(
            raw,
            trackName: trackName,
            artistName: artistName,
          );
          if (!parsed.isEmpty) {
            await _writeCacheFile(
              songId,
              raw: raw,
              trackName: trackName,
              artistName: artistName,
            );
            return parsed;
          }
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Parsea texto en formato LRC o texto plano sin marcas de tiempo.
  static LyricsData parse(
    String raw, {
    String? trackName,
    String? artistName,
  }) {
    final tagRegex = RegExp(r'\[(\d{1,2}):(\d{2})(?:[\.:](\d{1,3}))?\]');
    final synced = <LyricLine>[];

    for (final rawLine in const LineSplitter().convert(raw)) {
      final matches = tagRegex.allMatches(rawLine).toList();
      if (matches.isEmpty) continue;

      final text = rawLine.replaceAll(tagRegex, '').trim();
      for (final m in matches) {
        final min = int.parse(m.group(1)!);
        final sec = int.parse(m.group(2)!);
        final fracStr = m.group(3) ?? '0';
        final ms = fracStr.length == 3
            ? int.parse(fracStr)
            : int.parse(fracStr.padRight(2, '0')) * 10;

        synced.add(
          LyricLine(
            Duration(minutes: min, seconds: sec, milliseconds: ms),
            text.isEmpty ? '•••' : text,
          ),
        );
      }
    }

    if (synced.isNotEmpty) {
      synced.sort((a, b) => a.time.compareTo(b.time));
      return LyricsData(
        lines: synced,
        isSynced: true,
        trackName: trackName,
        artistName: artistName,
      );
    }

    final plainLines = const LineSplitter()
        .convert(raw)
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .map((l) => LyricLine(Duration.zero, l))
        .toList();

    return LyricsData(
      lines: plainLines,
      isSynced: false,
      trackName: trackName,
      artistName: artistName,
    );
  }
}