import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../utils/song_utils.dart';
import '../utils/text_utils.dart';

enum DuplicateMatchType { exact, metadata }

class DuplicateGroup {
  final DuplicateMatchType type;
  final List<SongModel> songs;
  final int recommendedKeepId;

  const DuplicateGroup({
    required this.type,
    required this.songs,
    required this.recommendedKeepId,
  });

  List<int> get suggestedDeleteIds => songs
      .where((s) => s.id != recommendedKeepId)
      .map((s) => s.id)
      .toList();
}

class _SongSnap {
  final int id;
  final String path;
  final String canonicalPath;
  final int size;
  final int durationMs;
  final String normTitle;
  final String normArtist;
  final bool hasKnownArtist;

  const _SongSnap({
    required this.id,
    required this.path,
    required this.canonicalPath,
    required this.size,
    required this.durationMs,
    required this.normTitle,
    required this.normArtist,
    required this.hasKnownArtist,
  });
}

class _ScanPayload {
  final List<_SongSnap> songs;
  final int? currentSongId;

  const _ScanPayload({
    required this.songs,
    required this.currentSongId,
  });
}

class _GroupSeed {
  final bool exact;
  final List<int> songIds;
  final int recommendedKeepId;

  const _GroupSeed({
    required this.exact,
    required this.songIds,
    required this.recommendedKeepId,
  });
}

class DuplicateFinder {
  static const _channel = MethodChannel('com.example.umusic/media');

  /// Detecta grupos de canciones duplicadas fuera del hilo de UI.
  static Future<List<DuplicateGroup>> find(
    List<SongModel> librarySongs, {
    int? currentSongId,
  }) async {
    final byId = <int, SongModel>{for (final s in librarySongs) s.id: s};
    final snaps = librarySongs.map((s) {
      final rawArtist = (s.artist ?? '').trim().toLowerCase();
      final normArtist = normalize(s.artistName);
      final knownArtist = normArtist.isNotEmpty &&
          rawArtist.isNotEmpty &&
          rawArtist != '<unknown>' &&
          normArtist != 'unknown' &&
          normArtist != 'artista desconocido' &&
          normArtist != 'desconocido';

      return _SongSnap(
        id: s.id,
        path: s.data,
        canonicalPath: s.data.replaceAll('\\', '/').toLowerCase().trim(),
        size: s.size,
        durationMs: s.duration ?? 0,
        normTitle: normalize(s.title),
        normArtist: normArtist,
        hasKnownArtist: knownArtist,
      );
    }).toList();

    final seeds = await compute(
      _scanInIsolate,
      _ScanPayload(songs: snaps, currentSongId: currentSongId),
    );

    return seeds
        .map(
          (seed) => DuplicateGroup(
            type: seed.exact
                ? DuplicateMatchType.exact
                : DuplicateMatchType.metadata,
            songs: seed.songIds
                .map((id) => byId[id])
                .whereType<SongModel>()
                .toList(),
            recommendedKeepId: seed.recommendedKeepId,
          ),
        )
        .where((g) => g.songs.length >= 2)
        .toList();
  }

  /// Elimina varias canciones en un solo lote (un solo diálogo en Android 11+).
  static Future<bool> deleteSongs(List<int> ids) async {
    final unique = ids.toSet().toList();
    if (unique.isEmpty) return false;
    final ok = await _channel.invokeMethod<bool>(
      'deleteAudios',
      {'ids': unique},
    );
    return ok ?? false;
  }
}

List<_GroupSeed> _scanInIsolate(_ScanPayload payload) {
  final songs = payload.songs;
  final currentSongId = payload.currentSongId;
  final results = <_GroupSeed>[];
  final assignedToExact = <int>{};

  // --- Fase 1: Duplicados exactos (mismo tamaño y contenido byte a byte) ---
  final bySize = <int, List<_SongSnap>>{};
  for (final s in songs) {
    if (s.size > 0 && s.path.isNotEmpty) {
      bySize.putIfAbsent(s.size, () => []).add(s);
    }
  }

  for (final bucket in bySize.values) {
    if (bucket.length < 2) continue;
    final clusters = <List<_SongSnap>>[];

    for (final candidate in bucket) {
      var placed = false;
      for (final cluster in clusters) {
        final rep = cluster.first;
        // Evita marcar como duplicado la misma ruta física indexada dos veces.
        if (rep.canonicalPath == candidate.canonicalPath) {
          placed = true;
          break;
        }
        if (_filesAreIdentical(rep.path, candidate.path)) {
          cluster.add(candidate);
          placed = true;
          break;
        }
      }
      if (!placed) {
        clusters.add([candidate]);
      }
    }

    for (final cluster in clusters) {
      if (cluster.length < 2) continue;
      for (final s in cluster) {
        assignedToExact.add(s.id);
      }
      final keepId = _pickKeepId(cluster, currentSongId);
      results.add(
        _GroupSeed(
          exact: true,
          songIds: _orderKeepFirst(cluster, keepId),
          recommendedKeepId: keepId,
        ),
      );
    }
  }

  // --- Fase 2: Posibles duplicados por metadatos (título + artista + duración) ---
  final byMeta = <String, List<_SongSnap>>{};
  for (final s in songs) {
    if (assignedToExact.contains(s.id)) continue;
    if (s.normTitle.isEmpty || !s.hasKnownArtist) continue;
    final key = '${s.normTitle}|${s.normArtist}';
    byMeta.putIfAbsent(key, () => []).add(s);
  }

  for (final bucket in byMeta.values) {
    if (bucket.length < 2) continue;
    final clusters = <List<_SongSnap>>[];

    for (final candidate in bucket) {
      var placed = false;
      for (final cluster in clusters) {
        final rep = cluster.first;
        if (rep.canonicalPath == candidate.canonicalPath) {
          placed = true;
          break;
        }
        if (_durationsCompatible(rep.durationMs, candidate.durationMs)) {
          cluster.add(candidate);
          placed = true;
          break;
        }
      }
      if (!placed) {
        clusters.add([candidate]);
      }
    }

    for (final cluster in clusters) {
      if (cluster.length < 2) continue;
      final keepId = _pickKeepId(cluster, currentSongId);
      results.add(
        _GroupSeed(
          exact: false,
          songIds: _orderKeepFirst(cluster, keepId),
          recommendedKeepId: keepId,
        ),
      );
    }
  }

  return results;
}

bool _durationsCompatible(int aMs, int bMs) {
  if (aMs <= 0 || bMs <= 0) return true;
  return (aMs - bMs).abs() <= 3000;
}

bool _filesAreIdentical(String pathA, String pathB) {
  RandomAccessFile? a;
  RandomAccessFile? b;
  try {
    final fileA = File(pathA);
    final fileB = File(pathB);
    if (!fileA.existsSync() || !fileB.existsSync()) return false;

    final lenA = fileA.lengthSync();
    final lenB = fileB.lengthSync();
    if (lenA <= 0 || lenA != lenB) return false;

    a = fileA.openSync(mode: FileMode.read);
    b = fileB.openSync(mode: FileMode.read);

    const chunkSize = 65536; // 64 KB

    // Comparación rápida: inicio, medio y final.
    final offsets = lenA <= chunkSize
        ? [0]
        : [0, (lenA ~/ 2) - (chunkSize ~/ 2), lenA - chunkSize];

    for (final offset in offsets) {
      final safeOffset = offset < 0 ? 0 : offset;
      a.setPositionSync(safeOffset);
      b.setPositionSync(safeOffset);
      final bufA = a.readSync(chunkSize);
      final bufB = b.readSync(chunkSize);
      if (!_bytesEqual(bufA, bufB)) return false;
    }

    if (lenA <= chunkSize * 3) return true;

    // Verificación completa para descartar falsos positivos.
    a.setPositionSync(0);
    b.setPositionSync(0);
    while (true) {
      final bufA = a.readSync(chunkSize);
      final bufB = b.readSync(chunkSize);
      if (bufA.length != bufB.length) return false;
      if (bufA.isEmpty) return true;
      if (!_bytesEqual(bufA, bufB)) return false;
    }
  } catch (_) {
    return false;
  } finally {
    try {
      a?.closeSync();
    } catch (_) {}
    try {
      b?.closeSync();
    } catch (_) {}
  }
}

bool _bytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

final _duplicateSuffixRegex = RegExp(
  r'(\s*\(\d+\)|\s*[-_ ]\s*(copy|copia))$',
  caseSensitive: false,
);

int _pickKeepId(List<_SongSnap> cluster, int? currentSongId) {
  if (currentSongId != null && cluster.any((s) => s.id == currentSongId)) {
    return currentSongId;
  }

  _SongSnap best = cluster.first;
  var bestScore = _qualityScore(best);

  for (final s in cluster.skip(1)) {
    final score = _qualityScore(s);
    if (score > bestScore || (score == bestScore && s.size > best.size)) {
      best = s;
      bestScore = score;
    }
  }
  return best.id;
}

int _qualityScore(_SongSnap s) {
  final lower = s.canonicalPath;
  final dot = lower.lastIndexOf('.');
  final ext = dot >= 0 ? lower.substring(dot + 1) : '';
  final slash = lower.lastIndexOf('/');
  final nameNoExt = lower.substring(
    slash + 1,
    dot > slash ? dot : lower.length,
  );

  var score = switch (ext) {
    'flac' || 'wav' || 'alac' => 400,
    'm4a' || 'aac' || 'ogg' || 'opus' => 200,
    'mp3' => 100,
    _ => 50,
  };

  if (s.durationMs > 0 && s.size > 0) {
    final kbps = (s.size * 8) ~/ s.durationMs;
    score += kbps.clamp(0, 1500);
  }

  if (_duplicateSuffixRegex.hasMatch(nameNoExt)) {
    score -= 100;
  }

  return score;
}

List<int> _orderKeepFirst(List<_SongSnap> cluster, int keepId) {
  return [
    keepId,
    ...cluster.where((s) => s.id != keepId).map((s) => s.id),
  ];
}