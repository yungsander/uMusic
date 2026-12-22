import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../utils/song_utils.dart';
import '../utils/text_utils.dart';

class M3uEntry {
  final String rawPath;
  final String? displayTitle;
  final int? durationMs;

  const M3uEntry({
    required this.rawPath,
    this.displayTitle,
    this.durationMs,
  });

  String get label {
    final title = displayTitle?.trim();
    if (title != null && title.isNotEmpty) return title;
    final clean = rawPath.replaceAll('\\', '/');
    final slash = clean.lastIndexOf('/');
    return slash >= 0 ? clean.substring(slash + 1) : clean;
  }
}

class M3uImportResult {
  final String fileName;
  final String suggestedName;
  final int totalEntries;
  final List<int> matchedSongIds;
  final List<String> unmatched;
  final int duplicatesRemoved;

  const M3uImportResult({
    required this.fileName,
    required this.suggestedName,
    required this.totalEntries,
    required this.matchedSongIds,
    required this.unmatched,
    required this.duplicatesRemoved,
  });
}

class M3uImporter {
  static const _channel = MethodChannel('com.example.umusic/media');

  static final _extInfRegex = RegExp(
    r'^#EXTINF\s*:\s*(-?\d+(?:\.\d+)?)\s*,(.*)$',
    caseSensitive: false,
  );
  static final _playlistNameRegex = RegExp(
    r'^#PLAYLIST\s*:\s*(.*)$',
    caseSensitive: false,
  );
  static final _artistTitleRegex = RegExp(r'^(.+?)\s+[-–—]\s+(.+)$');
  static final _remoteSchemeRegex = RegExp(
    r'^(https?|rtsp|rtmp|mms)://',
    caseSensitive: false,
  );

  /// Abre el selector de Android, parsea el M3U y lo empareja con [librarySongs].
  /// Devuelve null si el usuario canceló la selección.
  static Future<M3uImportResult?> pickAndParse(
    List<SongModel> librarySongs,
  ) async {
    final data = await _channel.invokeMapMethod<String, dynamic>('pickM3uFile');
    if (data == null) return null;

    final fileName = (data['name'] as String?) ?? 'playlist.m3u';
    final bytes = data['bytes'];
    if (bytes is! Uint8List || bytes.isEmpty) {
      throw const FormatException('El archivo está vacío');
    }

    final content = _decodeText(bytes);
    final lowerName = fileName.toLowerCase();
    final isM3uExt =
        lowerName.endsWith('.m3u') || lowerName.endsWith('.m3u8');
    if (!isM3uExt && !content.trimLeft().toUpperCase().startsWith('#EXTM3U')) {
      throw const FormatException(
        'Selecciona un archivo .m3u o .m3u8 válido',
      );
    }

    return parseContent(
      content,
      fileName: fileName,
      librarySongs: librarySongs,
    );
  }

  /// Parsea texto M3U/M3U8 y busca las pistas en [librarySongs].
  static M3uImportResult parseContent(
    String content, {
    required String fileName,
    required List<SongModel> librarySongs,
  }) {
    final entries = <M3uEntry>[];
    String? playlistHeaderName;
    String? pendingTitle;
    int? pendingDurationMs;

    for (final rawLine in const LineSplitter().convert(content)) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#')) {
        final plMatch = _playlistNameRegex.firstMatch(line);
        if (plMatch != null) {
          final name = plMatch.group(1)?.trim() ?? '';
          if (name.isNotEmpty) playlistHeaderName = name;
          continue;
        }

        final extMatch = _extInfRegex.firstMatch(line);
        if (extMatch != null) {
          final sec = double.tryParse(extMatch.group(1) ?? '');
          pendingDurationMs =
              (sec != null && sec > 0) ? (sec * 1000).round() : null;
          final title = extMatch.group(2)?.trim();
          pendingTitle = (title != null && title.isNotEmpty) ? title : null;
        }
        continue;
      }

      entries.add(
        M3uEntry(
          rawPath: line,
          displayTitle: pendingTitle,
          durationMs: pendingDurationMs,
        ),
      );
      pendingTitle = null;
      pendingDurationMs = null;
    }

    final index = _LibraryIndex(librarySongs);
    final matchedIds = <int>[];
    final seenIds = <int>{};
    final unmatched = <String>[];
    var duplicates = 0;

    for (final entry in entries) {
      final match = index.findMatch(entry);
      if (match == null) {
        unmatched.add(entry.label);
        continue;
      }
      if (seenIds.add(match.id)) {
        matchedIds.add(match.id);
      } else {
        duplicates++;
      }
    }

    final fallbackName = fileName.replaceFirst(
      RegExp(r'\.m3u8?$', caseSensitive: false),
      '',
    );
    var suggestedName =
        (playlistHeaderName ?? fallbackName).trim();
    if (suggestedName.isEmpty) suggestedName = 'Playlist importada';
    if (suggestedName.length > 40) {
      suggestedName = suggestedName.substring(0, 40).trim();
    }

    return M3uImportResult(
      fileName: fileName,
      suggestedName: suggestedName,
      totalEntries: entries.length,
      matchedSongIds: matchedIds,
      unmatched: unmatched,
      duplicatesRemoved: duplicates,
    );
  }

  static String _decodeText(Uint8List bytes) {
    String text;
    try {
      text = utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      text = latin1.decode(bytes);
    }
    if (text.startsWith('\uFEFF')) {
      text = text.substring(1);
    }
    return text;
  }

  static String _canonicalPath(String raw) {
    var path = raw.trim();
    final lower = path.toLowerCase();
    if (lower.startsWith('file://localhost/')) {
      path = path.substring(16);
      path = _safeDecodeUri(path);
    } else if (lower.startsWith('file://')) {
      path = path.substring(7);
      path = _safeDecodeUri(path);
    }

    path = path.replaceAll('\\', '/').replaceAll(RegExp(r'/+'), '/');
    if (path.toLowerCase().startsWith('/sdcard/')) {
      path = '/storage/emulated/0/${path.substring(8)}';
    }
    return path.toLowerCase();
  }

  static String _safeDecodeUri(String value) {
    try {
      return Uri.decodeFull(value);
    } catch (_) {
      return value;
    }
  }

  static List<String> _segmentsOf(String canonicalPath) {
    return canonicalPath
        .split('/')
        .where((s) => s.isNotEmpty && s != '.')
        .toList();
  }

  static String _stripExtension(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot > 0 ? fileName.substring(0, dot) : fileName;
  }

  static bool _matchesDuration(SongModel song, int? targetMs) {
    if (targetMs == null || targetMs <= 0) return true;
    final dur = song.duration;
    if (dur == null || dur <= 0) return false;
    return (dur - targetMs).abs() <= 3000;
  }
}

class _LibraryIndex {
  final Map<String, SongModel> _byPath = {};
  final Map<String, SongModel> _byUri = {};
  final Map<String, List<SongModel>> _byFileName = {};
  final Map<String, List<SongModel>> _byBaseName = {};
  final Map<String, List<SongModel>> _byTitle = {};
  final Map<int, List<String>> _segmentsById = {};

  _LibraryIndex(List<SongModel> songs) {
    for (final s in songs) {
      final canonical = M3uImporter._canonicalPath(s.data);
      _byPath[canonical] = s;
      if (s.uri != null && s.uri!.isNotEmpty) {
        _byUri[s.uri!.trim()] = s;
      }

      final segments = M3uImporter._segmentsOf(canonical);
      _segmentsById[s.id] = segments;

      if (segments.isNotEmpty) {
        final fileName = segments.last;
        _byFileName.putIfAbsent(fileName, () => []).add(s);

        final baseKey = normalize(M3uImporter._stripExtension(fileName));
        if (baseKey.isNotEmpty) {
          _byBaseName.putIfAbsent(baseKey, () => []).add(s);
        }
      }

      final titleKey = normalize(s.title);
      if (titleKey.isNotEmpty) {
        _byTitle.putIfAbsent(titleKey, () => []).add(s);
      }
    }
  }

  SongModel? findMatch(M3uEntry entry) {
    final raw = entry.rawPath.trim();
    if (M3uImporter._remoteSchemeRegex.hasMatch(raw)) return null;

    // 1. URI content:// exacta
    if (raw.toLowerCase().startsWith('content://')) {
      return _byUri[raw];
    }

    // 2. Ruta exacta normalizada
    final canonical = M3uImporter._canonicalPath(raw);
    final exact = _byPath[canonical];
    if (exact != null) return exact;

    final entrySegments = M3uImporter._segmentsOf(canonical);
    if (entrySegments.isNotEmpty) {
      // 3. Mismo nombre de archivo con extensión (desempata por carpetas padre y duración)
      final fileCandidates = _byFileName[entrySegments.last];
      if (fileCandidates != null && fileCandidates.isNotEmpty) {
        return _pickBest(fileCandidates, entrySegments, entry.durationMs);
      }

      // 4. Mismo nombre sin extensión (útil si cambió .flac <-> .mp3)
      final baseKey = normalize(M3uImporter._stripExtension(entrySegments.last));
      final baseCandidates = _byBaseName[baseKey];
      if (baseCandidates != null && baseCandidates.isNotEmpty) {
        return _pickBest(baseCandidates, entrySegments, entry.durationMs);
      }
    }

    // 5. Respaldo por #EXTINF (Artista - Título o solo Título)
    final display = entry.displayTitle?.trim();
    if (display != null && display.isNotEmpty) {
      final split = M3uImporter._artistTitleRegex.firstMatch(display);
      if (split != null) {
        final artistKey = normalize(split.group(1)!);
        final titleKey = normalize(split.group(2)!);
        final candidates = _byTitle[titleKey];
        if (candidates != null && candidates.isNotEmpty) {
          final byArtist = candidates.where((s) {
            final a = normalize(s.artistName);
            return a == artistKey ||
                a.contains(artistKey) ||
                artistKey.contains(a);
          }).toList();
          if (byArtist.isNotEmpty) {
            return _pickByDuration(byArtist, entry.durationMs);
          }
        }
      }

      final directTitle = _byTitle[normalize(display)];
      if (directTitle != null && directTitle.isNotEmpty) {
        if (directTitle.length == 1) return directTitle.first;
        final byDur = directTitle
            .where((s) => M3uImporter._matchesDuration(s, entry.durationMs))
            .toList();
        if (byDur.length == 1) return byDur.first;
      }
    }

    return null;
  }

  SongModel _pickBest(
    List<SongModel> candidates,
    List<String> entrySegments,
    int? targetDurationMs,
  ) {
    if (candidates.length == 1) return candidates.first;

    SongModel best = candidates.first;
    var bestScore = -1;

    for (final song in candidates) {
      final songSegs = _segmentsById[song.id] ?? const [];
      var score = _commonParentCount(songSegs, entrySegments) * 10;
      if (M3uImporter._matchesDuration(song, targetDurationMs)) {
        score += 5;
      }
      if (score > bestScore) {
        bestScore = score;
        best = song;
      }
    }
    return best;
  }

  int _commonParentCount(List<String> a, List<String> b) {
    var count = 0;
    var i = a.length - 2;
    var j = b.length - 2;
    while (i >= 0 && j >= 0) {
      if (a[i] == '..' || b[j] == '..') break;
      if (normalize(a[i]) != normalize(b[j])) break;
      count++;
      i--;
      j--;
    }
    return count;
  }

  SongModel? _pickByDuration(List<SongModel> candidates, int? targetMs) {
    if (candidates.length == 1) return candidates.first;
    final durMatch = candidates
        .where((s) => M3uImporter._matchesDuration(s, targetMs))
        .toList();
    return durMatch.isNotEmpty ? durMatch.first : candidates.first;
  }
}