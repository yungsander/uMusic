import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:path_provider/path_provider.dart';
import '../utils/song_utils.dart';
import '../utils/text_utils.dart';
import 'cover_art/cover_art_agent.dart';
import 'cover_art/cover_art_cascade_service.dart';

class ArtworkBatchProgress {
  final int done;
  final int total;
  final int found;

  const ArtworkBatchProgress({
    required this.done,
    required this.total,
    required this.found,
  });
}

enum _FetchStatus { ok, empty, retryableError }

class _FetchResult<T> {
  final _FetchStatus status;
  final T? data;
  final int? statusCode;

  const _FetchResult._(this.status, {this.data, this.statusCode});

  const _FetchResult.ok(T data) : this._(_FetchStatus.ok, data: data);
  const _FetchResult.empty() : this._(_FetchStatus.empty);
  const _FetchResult.retryable({int? statusCode})
      : this._(_FetchStatus.retryableError, statusCode: statusCode);
}

class ArtworkService {
  ArtworkService._();
  static final ArtworkService instance = ArtworkService._();

  static const _userAgent = 'uMusic/1.3.1 (Android Music Player)';
  static const _maxImageBytes = 3 * 1024 * 1024; // 3 MB
  static const _missTtl = Duration(days: 7);
  static const _sidecarNames = [
    'cover.jpg',
    'cover.jpeg',
    'cover.png',
    'folder.jpg',
    'album.jpg',
  ];

  static const _badArtists = {
    '<unknown>',
    'unknown',
    'unknown artist',
    'artista desconocido',
    'desconocido',
    'various artists',
    'varios artistas',
    'va',
  };

  static const _genericAlbums = {
    '<unknown>',
    'unknown',
    'album desconocido',
    'desconocido',
    'download',
    'downloads',
    'music',
    'musica',
    'mÃºsica',
    'whatsapp audio',
    'audio',
    'recordings',
    'grabaciones',
    'sound_recorder',
    'snaptube',
    'telegram',
    'ringtones',
  };

  static final _garbageTitleRegex = RegExp(
    r'^(aud-\d+|ptt-\d+|track\s*\d+|pista\s*\d+|audio\s*\d*|recording\s*\d*|grabaci[oÃ³]n\s*\d*|\d+)$',
    caseSensitive: false,
  );

  static final _extRegex = RegExp(
    r'\.(mp3|m4a|flac|ogg|opus|wav|aac|wma|webm)$',
    caseSensitive: false,
  );

  static final _bracketNoiseRegex = RegExp(
    r'[\(\[\{][^\)\]\}]*\b(official|oficial|video|audio|lyric|lyrics|letra|visualizer|hd|hq|4k|1080p|720p|mv|explicit|clean|remaster|remastered|feat|ft|prod|version|versi[oÃ³]n|en vivo|live|clip|topic|sub\s*espa[nÃ±]ol)\b[^\)\]\}]*[\)\]\}]',
    caseSensitive: false,
  );

  static final _trailingNoiseRegex = RegExp(
    r'\s+(?:-\s*(?:topic|official\s*(?:audio|video)|audio\s*oficial|video\s*oficial|lyrics?|letra)|\b(?:feat\.?|ft\.?|prod\.?\s*by)\s+.+)$',
    caseSensitive: false,
  );

  static final _artistSplitRegex = RegExp(
    r'\s*(?:,|;|&|/)\s*|\s+(?:feat\.?|ft\.?|with|x)\s+',
    caseSensitive: false,
  );

  static final _dashSplitRegex = RegExp(r'\s+[-â€“â€”]\s+');
  static final _trackPrefixRegex = RegExp(r'^\d{1,3}[\s._-]+');
  static final _tokenSplitRegex = RegExp(r'\s+');
  static final _multiSpaceRegex = RegExp(r'\s+');

  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 6)
    ..userAgent = _userAgent;

  final List<CoverArtAgent> _extraAgents = [];
  final Map<String, Future<File?>> _inFlight = {};
  Directory? _dir;
  int _consecutiveRateLimits = 0;

  /// Permite enchufar agentes adicionales (ej. MusicBrainz, YouTube Music, SoundCloud).
  void registerAgent(CoverArtAgent agent) {
    _extraAgents.add(agent);
  }

  Future<Directory> _cacheDir() async {
    final existing = _dir;
    if (existing != null) return existing;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/artwork_cache');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _dir = dir;
    return dir;
  }

  /// Devuelve el archivo cacheado (o sidecar local) sin hacer red.
  Future<File?> getCachedArtwork(SongModel song) async {
    final dir = await _cacheDir();
    final key = _cacheKeyFor(song);
    final cached = File('${dir.path}/$key.jpg');
    if (await cached.exists() && await cached.length() > 0) {
      return cached;
    }

    final sidecar = await _findSidecar(song.data);
    if (sidecar != null) return sidecar;

    return null;
  }

  /// Busca en cachÃ©; si no existe y [allowNetwork] es true, consulta agentes en cascada.
  ///
  /// El `.jpg` se comparte por Ã¡lbum (`alb_...`), pero el `.miss` se guarda
  /// por canciÃ³n (`song_<id>.miss`) para que una pista sin coincidencia nunca
  /// bloquee al resto del disco.
  ///
  /// Usa [includeDeep: true] solo en bÃºsquedas puntuales ("BÃºsqueda profunda"),
  /// no en escaneos masivos.
  Future<File?> fetchArtworkIfMissing(
    SongModel song, {
    bool allowNetwork = true,
    bool forceRefresh = false,
    bool ignoreMissCache = false,
    bool includeDeep = false,
  }) async {
    final dir = await _cacheDir();
    final key = _cacheKeyFor(song);
    final cached = File('${dir.path}/$key.jpg');
    final missFile = File('${dir.path}/song_${song.id}.miss');

    if (!forceRefresh) {
      if (await cached.exists() && await cached.length() > 0) {
        return cached;
      }
      final sidecar = await _findSidecar(song.data);
      if (sidecar != null) return sidecar;
    }

    if (!allowNetwork) return null;

    if (!forceRefresh &&
        !ignoreMissCache &&
        !includeDeep &&
        await missFile.exists()) {
      final age = DateTime.now().difference(await missFile.lastModified());
      if (age < _missTtl) return null;
    }

    final queryMeta = _extractQueryMeta(song);
    if (queryMeta == null) {
      debugPrint(
        'ArtworkService SKIP (sin metadatos Ãºtiles): '
        'title="${song.title}" artist="${song.artist}" album="${song.album}"',
      );
      return null;
    }

    final inFlightKey = '$key|${song.id}|${includeDeep ? 'deep' : 'fast'}';
    final pending = _inFlight[inFlightKey];
    if (pending != null) return pending;

    final future = _downloadAndStore(
      meta: queryMeta,
      target: cached,
      missFile: missFile,
      songLabel: '${song.title} â€” ${song.artist ?? ''}',
      includeDeep: includeDeep,
    );
    _inFlight[inFlightKey] = future;

    try {
      return await future;
    } finally {
      _inFlight.remove(inFlightKey);
    }
  }

  /// Devuelve los mejores candidatos Ãºnicos para selector manual (Nivel 3).
  Future<List<ScoredCoverArt>> findCandidates(
    SongModel song, {
    bool includeDeep = true,
    int limit = 5,
  }) async {
    final meta = _extractQueryMeta(song);
    if (meta == null) return const [];

    final cascade = _buildCascade(meta, onRetryableError: () {});
    return cascade.findCandidates(
      _toCoverArtQuery(meta),
      includeDeep: includeDeep,
      limit: limit,
    );
  }

  /// Descarga y guarda una portada elegida manualmente desde [findCandidates].
  Future<File?> saveArtworkFromUrl(SongModel song, String imageUrl) async {
    final dir = await _cacheDir();
    final key = _cacheKeyFor(song);
    final cached = File('${dir.path}/$key.jpg');
    final missFile = File('${dir.path}/song_${song.id}.miss');

    return _downloadBytesAndSave(
      url: imageUrl,
      target: cached,
      missFile: missFile,
      songLabel: '${song.title} â€” ${song.artist ?? ''}',
      source: 'manual',
      touchMissOnInvalid: false,
    );
  }

  /// Escaneo por lotes para invocar desde Ajustes ("Buscar portadas faltantes").
  /// Ignora los `.miss` previos para reintentar canciones que no se hallaron antes.
  Future<int> fetchMissingBatch(
    List<SongModel> songs, {
    required OnAudioQuery audioQuery,
    void Function(ArtworkBatchProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    var done = 0;
    var found = 0;
    final total = songs.length;
    _consecutiveRateLimits = 0;

    for (final song in songs) {
      if (isCancelled?.call() == true) break;

      final existingCache = await getCachedArtwork(song);
      if (existingCache == null) {
        final embedded = await audioQuery.queryArtwork(
          song.id,
          ArtworkType.AUDIO,
          size: 300,
        );
        if (embedded == null || embedded.isEmpty) {
          final file = await fetchArtworkIfMissing(
            song,
            allowNetwork: true,
            ignoreMissCache: true,
          );
          if (file != null) found++;

          // Pausa base y espera extra si alguna API devolviÃ³ 429.
          final delayMs = _consecutiveRateLimits > 0
              ? (1200 * _consecutiveRateLimits).clamp(1200, 6000)
              : 450;
          await Future<void>.delayed(Duration(milliseconds: delayMs));
        }
      }

      done++;
      onProgress?.call(
        ArtworkBatchProgress(done: done, total: total, found: found),
      );
    }
    return found;
  }

  Future<void> clearCache() async {
    final dir = await _cacheDir();
    if (await dir.exists()) {
      await for (final entity in dir.list()) {
        try {
          await entity.delete();
        } catch (_) {}
      }
    }
  }

  CoverArtCascadeService _buildCascade(
    _QueryMeta meta, {
    required VoidCallback onRetryableError,
  }) {
    return CoverArtCascadeService(
      agents: [
        _ItunesCoverArtAgent(this, onRetryableError: onRetryableError),
        _DeezerCoverArtAgent(this, onRetryableError: onRetryableError),
        ..._extraAgents,
      ],
      agentTimeout: const Duration(seconds: 12),
      autoAcceptScore: 0.82,
      minCandidateScore: meta.normArtist.isNotEmpty ? 0.73 : 0.60,
    );
  }

  CoverArtQuery _toCoverArtQuery(_QueryMeta meta) => CoverArtQuery(
        title: meta.title,
        artist: meta.artist,
        album: meta.album.isNotEmpty ? meta.album : null,
        durationMs: meta.durationMs > 0 ? meta.durationMs : null,
      );

  Future<File?> _downloadAndStore({
    required _QueryMeta meta,
    required File target,
    required File missFile,
    required String songLabel,
    required bool includeDeep,
  }) async {
    var sawRetryableError = false;
    String? url;
    String source = '';

    void trackError(_FetchResult<String?> res) {
      if (res.status == _FetchStatus.retryableError) {
        sawRetryableError = true;
      }
    }

    // 1. Cascada principal (iTunes + Deezer + variantes de tÃ­tulo/artista + agentes extra)
    final cascade = _buildCascade(
      meta,
      onRetryableError: () => sawRetryableError = true,
    );
    final match = await cascade.findBest(
      _toCoverArtQuery(meta),
      includeDeep: includeDeep,
    );
    if (match != null) {
      url = match.candidate.imageUrl;
      source = '${match.candidate.source} (${match.score.toStringAsFixed(2)})';
    }

    // 2. Respaldo: iTunes solo por tÃ­tulo limpio (si el artista estaba mal escrito)
    if (url == null && meta.artist.isNotEmpty && meta.normTitle.length >= 4) {
      final rTitle = await _searchItunesSongs(
        meta,
        term: meta.title,
        strictTitleFallback: true,
      );
      trackError(rTitle);
      if (rTitle.data != null) {
        url = rTitle.data;
        source = 'iTunes title';
      }
    }

    // 3. Respaldo: iTunes Ã¡lbum (si trae Ã¡lbum real y artista real)
    if (url == null &&
        meta.normAlbum.isNotEmpty &&
        meta.normArtist.isNotEmpty) {
      final rAlbum = await _searchItunesAlbum(meta);
      trackError(rAlbum);
      if (rAlbum.data != null) {
        url = rAlbum.data;
        source = 'iTunes album';
      }
    }

    if (url == null) {
      if (!sawRetryableError) {
        await _touchMiss(missFile);
        debugPrint(
          'ArtworkService SIN MATCH: $songLabel '
          '(q="${meta.artist} | ${meta.title}")',
        );
      } else {
        debugPrint('ArtworkService ERROR RED (sin .miss): $songLabel');
      }
      return null;
    }

    return _downloadBytesAndSave(
      url: url,
      target: target,
      missFile: missFile,
      songLabel: songLabel,
      source: source,
    );
  }

  Future<File?> _downloadBytesAndSave({
    required String url,
    required File target,
    required File missFile,
    required String songLabel,
    required String source,
    bool touchMissOnInvalid = true,
  }) async {
    final bytesRes = await _getBytes(Uri.parse(url));
    if (bytesRes.status == _FetchStatus.retryableError) {
      debugPrint('ArtworkService ERROR DESCARGA (sin .miss): $songLabel');
      return null;
    }

    final bytes = bytesRes.data;
    if (bytes == null || !_looksLikeImage(bytes)) {
      if (touchMissOnInvalid) {
        await _touchMiss(missFile);
      }
      debugPrint('ArtworkService IMAGEN INVÃLIDA: $songLabel ($url)');
      return null;
    }

    final tmp = File('${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(target.path);

    if (await missFile.exists()) {
      await missFile.delete();
    }
    debugPrint('ArtworkService OK [$source]: $songLabel');
    return target;
  }

  Future<_FetchResult<String?>> _searchItunesSongs(
    _QueryMeta meta, {
    required String term,
    bool strictTitleFallback = false,
  }) async {
    final uri = Uri.https('itunes.apple.com', '/search', {
      'term': term,
      'entity': 'song',
      'media': 'music',
      'limit': '12',
    });

    final res = await _getJson(uri);
    if (res.status == _FetchStatus.retryableError) {
      return _FetchResult.retryable(statusCode: res.statusCode);
    }

    final results = res.data?['results'];
    if (results is! List || results.isEmpty) {
      return const _FetchResult.empty();
    }

    final minScore = strictTitleFallback
        ? 65
        : (meta.normArtist.isNotEmpty || meta.normAlbum.isNotEmpty)
            ? 50
            : 60;

    String? bestUrl;
    var bestScore = 0;

    for (final item in results) {
      if (item is! Map) continue;
      final art = item['artworkUrl100'];
      if (art is! String || art.isEmpty) continue;

      final score = _scoreCandidate(
        meta: meta,
        candTitle: (item['trackName'] as String?) ?? '',
        candArtist: (item['artistName'] as String?) ?? '',
        candAlbum: (item['collectionName'] as String?) ?? '',
        candDurationMs: (item['trackTimeMillis'] as num?)?.toInt(),
      );

      if (score > bestScore) {
        bestScore = score;
        bestUrl = art.replaceAll('100x100bb', '600x600bb');
      }
    }

    return bestScore >= minScore
        ? _FetchResult.ok(bestUrl)
        : const _FetchResult.empty();
  }

  Future<_FetchResult<String?>> _searchItunesAlbum(_QueryMeta meta) async {
    final uri = Uri.https('itunes.apple.com', '/search', {
      'term': '${meta.artist} ${meta.album}'.trim(),
      'entity': 'album',
      'media': 'music',
      'limit': '8',
    });

    final res = await _getJson(uri);
    if (res.status == _FetchStatus.retryableError) {
      return _FetchResult.retryable(statusCode: res.statusCode);
    }

    final results = res.data?['results'];
    if (results is! List || results.isEmpty) {
      return const _FetchResult.empty();
    }

    String? bestUrl;
    var bestScore = 0;

    for (final item in results) {
      if (item is! Map) continue;
      final art = item['artworkUrl100'];
      if (art is! String || art.isEmpty) continue;

      final candAlbum = normalize((item['collectionName'] as String?) ?? '');
      final candArtist = normalize((item['artistName'] as String?) ?? '');
      if (candAlbum.isEmpty) continue;

      var score = 0;
      if (candAlbum == meta.normAlbum) {
        score += 50;
      } else if (candAlbum.contains(meta.normAlbum) ||
          meta.normAlbum.contains(candAlbum)) {
        score += 35;
      } else {
        continue;
      }

      score += _artistPoints(meta, candArtist);

      if (score > bestScore) {
        bestScore = score;
        bestUrl = art.replaceAll('100x100bb', '600x600bb');
      }
    }

    return bestScore >= 70
        ? _FetchResult.ok(bestUrl)
        : const _FetchResult.empty();
  }

  int _scoreCandidate({
    required _QueryMeta meta,
    required String candTitle,
    required String candArtist,
    required String candAlbum,
    required int? candDurationMs,
  }) {
    final nt = normalize(_cleanTitle(candTitle));
    final na = normalize(candArtist);
    final nalb = normalize(candAlbum);
    if (nt.isEmpty) return 0;

    var score = 0;

    if (nt == meta.normTitle) {
      score += 50;
    } else if (nt.contains(meta.normTitle) || meta.normTitle.contains(nt)) {
      score += 35;
    } else {
      final overlap = _tokenOverlap(meta.normTitle, nt);
      if (overlap >= 0.75) {
        score += 35;
      } else if (overlap >= 0.5) {
        score += 22;
      } else {
        return 0;
      }
    }

    if (meta.normArtist.isNotEmpty) {
      score += _artistPoints(meta, na);
    }

    if (meta.normAlbum.isNotEmpty && nalb.isNotEmpty) {
      if (nalb == meta.normAlbum) {
        score += 15;
      } else if (nalb.contains(meta.normAlbum) ||
          meta.normAlbum.contains(nalb)) {
        score += 8;
      }
    }

    if (meta.durationMs > 0 && candDurationMs != null && candDurationMs > 0) {
      final diff = (meta.durationMs - candDurationMs).abs();
      if (diff <= 3000) {
        score += 20;
      } else if (diff <= 8000) {
        score += 12;
      } else if (diff <= 20000) {
        score += 4;
      } else {
        score -= 12;
      }
    }

    return score;
  }

  int _artistPoints(_QueryMeta meta, String candNormArtist) {
    if (meta.normArtist.isEmpty || candNormArtist.isEmpty) return 0;
    final primary = meta.normPrimaryArtist;
    if (candNormArtist == meta.normArtist ||
        (primary.isNotEmpty && candNormArtist == primary)) {
      return 40;
    }
    if (candNormArtist.contains(meta.normArtist) ||
        meta.normArtist.contains(candNormArtist) ||
        (primary.isNotEmpty &&
            (candNormArtist.contains(primary) ||
                primary.contains(candNormArtist)))) {
      return 28;
    }
    final overlap = _tokenOverlap(meta.normArtist, candNormArtist);
    if (overlap >= 0.5) return 18;
    return -25;
  }

  double _tokenOverlap(String a, String b) {
    final ta = a
        .split(_tokenSplitRegex)
        .where((w) => w.length >= 2)
        .toSet();
    final tb = b
        .split(_tokenSplitRegex)
        .where((w) => w.length >= 2)
        .toSet();
    if (ta.isEmpty || tb.isEmpty) return 0;
    final inter = ta.intersection(tb).length;
    final denom = ta.length < tb.length ? ta.length : tb.length;
    return inter / denom;
  }

  _QueryMeta? _extractQueryMeta(SongModel song) {
    var rawTitle = song.title.trim();
    final fileBase = _fileBaseName(song.data);

    // Si el tag de tÃ­tulo es basura o muy corto, intenta con el nombre del archivo.
    if (rawTitle.length < 2 || _garbageTitleRegex.hasMatch(rawTitle)) {
      rawTitle = fileBase;
    }

    final rawArtist = (song.artist ?? '').trim();
    final hasArtist =
        rawArtist.isNotEmpty && !_badArtists.contains(rawArtist.toLowerCase());
    var artist = hasArtist ? song.artistName.trim() : '';

    // Si no hay artista vÃ¡lido, intenta separar "Artista - TÃ­tulo" en title o filename.
    if (artist.isEmpty) {
      final fromTitle = _splitArtistTitle(rawTitle);
      if (fromTitle != null) {
        artist = fromTitle.$1;
        rawTitle = fromTitle.$2;
      } else {
        final fromFile = _splitArtistTitle(fileBase);
        if (fromFile != null) {
          artist = fromFile.$1;
          rawTitle = fromFile.$2;
        }
      }
    }

    final title = _cleanTitle(rawTitle);
    if (title.length < 2 || _garbageTitleRegex.hasMatch(title)) {
      return null;
    }
    final normTitle = normalize(title);
    if (normTitle.isEmpty) return null;

    final cleanedArtist = _cleanArtist(artist);
    final primaryArtist = _extractPrimaryArtist(cleanedArtist);
    final normArtist = normalize(cleanedArtist);
    final normPrimaryArtist = normalize(primaryArtist);

    final rawAlbum = (song.album ?? '').trim();
    final hasAlbum =
        rawAlbum.isNotEmpty && !_genericAlbums.contains(rawAlbum.toLowerCase());
    final album = hasAlbum ? rawAlbum : '';
    final normAlbum = hasAlbum ? normalize(album) : '';

    // Si no hay artista ni Ã¡lbum, igual busca solo con tÃ­tulos de >= 3 letras.
    if (normArtist.isEmpty && normAlbum.isEmpty && normTitle.length < 3) {
      return null;
    }

    return _QueryMeta(
      title: title,
      artist: cleanedArtist,
      primaryArtist: primaryArtist.isNotEmpty ? primaryArtist : cleanedArtist,
      album: album,
      normTitle: normTitle,
      normArtist: normArtist,
      normPrimaryArtist: normPrimaryArtist,
      normAlbum: normAlbum,
      durationMs: song.duration ?? 0,
    );
  }

  String _fileBaseName(String path) {
    if (path.isEmpty) return '';
    final normalized = path.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    var name = slash >= 0 ? normalized.substring(slash + 1) : normalized;
    name = name.replaceAll(_extRegex, '');
    name = name.replaceFirst(_trackPrefixRegex, '');
    return name.replaceAll('_', ' ').trim();
  }

  (String, String)? _splitArtistTitle(String raw) {
    final cleaned = raw.replaceAll(_extRegex, '').trim();
    final parts = cleaned.split(_dashSplitRegex);
    if (parts.length < 2) return null;
    final left = parts.first.replaceFirst(_trackPrefixRegex, '').trim();
    final right = parts.sublist(1).join(' - ').trim();
    if (left.length < 2 || right.length < 2) return null;
    if (_badArtists.contains(left.toLowerCase())) return null;
    if (RegExp(r'^\d+$').hasMatch(left)) return null;
    return (left, right);
  }

  String _cleanTitle(String raw) {
    var s = raw.replaceAll(_extRegex, '');
    s = s.replaceAll(_bracketNoiseRegex, ' ');
    s = s.replaceAll(_trailingNoiseRegex, ' ');
    s = s.replaceAll('_', ' ');
    s = s.replaceAll(_multiSpaceRegex, ' ').trim();
    return s.isEmpty ? raw.trim() : s;
  }

  String _cleanArtist(String raw) {
    var s = raw.replaceAll(_bracketNoiseRegex, ' ');
    s = s.replaceAll(_trailingNoiseRegex, ' ');
    s = s.replaceAll(_multiSpaceRegex, ' ').trim();
    return _badArtists.contains(s.toLowerCase()) ? '' : s;
  }

  String _extractPrimaryArtist(String artist) {
    if (artist.isEmpty) return '';
    final parts = artist.split(_artistSplitRegex);
    final first = parts.isNotEmpty ? parts.first.trim() : artist;
    return first.isEmpty ? artist : first;
  }

  String _cacheKeyFor(SongModel song) {
    final rawArtist = (song.artist ?? '').trim().toLowerCase();
    final rawAlbum = (song.album ?? '').trim().toLowerCase();
    if (rawArtist.isNotEmpty &&
        !_badArtists.contains(rawArtist) &&
        rawAlbum.isNotEmpty &&
        !_genericAlbums.contains(rawAlbum)) {
      final combined = '${normalize(rawArtist)}|${normalize(rawAlbum)}';
      return 'alb_${_fnv1a64(combined)}';
    }
    return 'song_${song.id}';
  }

  String _fnv1a64(String input) {
    var hash = 0xcbf29ce484222325;
    for (final byte in utf8.encode(input)) {
      hash ^= byte;
      hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    final hi = (hash >>> 32) & 0xFFFFFFFF;
    final lo = hash & 0xFFFFFFFF;
    return '${hi.toRadixString(16).padLeft(8, '0')}'
        '${lo.toRadixString(16).padLeft(8, '0')}';
  }

  Future<File?> _findSidecar(String songPath) async {
    if (songPath.isEmpty) return null;
    try {
      final dir = File(songPath).parent;
      if (!await dir.exists()) return null;
      for (final name in _sidecarNames) {
        final f = File('${dir.path}${Platform.pathSeparator}$name');
        if (await f.exists() && await f.length() > 0) {
          return f;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<_FetchResult<Map<String, dynamic>>> _getJson(Uri uri) async {
    try {
      final req = await _http.getUrl(uri).timeout(const Duration(seconds: 6));
      req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final res = await req.close().timeout(const Duration(seconds: 8));
      final code = res.statusCode;
      if (code != HttpStatus.ok) {
        await res.drain<void>();
        if (code == 429 || code == 403 || code >= 500) {
          if (code == 429) _consecutiveRateLimits++;
          debugPrint('ArtworkService HTTP $code en $uri');
          return _FetchResult.retryable(statusCode: code);
        }
        return const _FetchResult.empty();
      }
      _consecutiveRateLimits = 0;
      final body = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic>
          ? _FetchResult.ok(decoded)
          : const _FetchResult.empty();
    } catch (e) {
      debugPrint('ArtworkService JSON error ($uri): $e');
      return const _FetchResult.retryable();
    }
  }

  Future<_FetchResult<Uint8List>> _getBytes(Uri uri) async {
    try {
      final req = await _http.getUrl(uri).timeout(const Duration(seconds: 6));
      req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      final res = await req.close().timeout(const Duration(seconds: 10));
      final code = res.statusCode;
      if (code != HttpStatus.ok) {
        await res.drain<void>();
        if (code == 429 || code == 403 || code >= 500) {
          if (code == 429) _consecutiveRateLimits++;
          debugPrint('ArtworkService HTTP $code descargando $uri');
          return _FetchResult.retryable(statusCode: code);
        }
        return const _FetchResult.empty();
      }
      _consecutiveRateLimits = 0;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in res.timeout(const Duration(seconds: 12))) {
        if (builder.length + chunk.length > _maxImageBytes) {
          return const _FetchResult.empty();
        }
        builder.add(chunk);
      }
      return _FetchResult.ok(builder.takeBytes());
    } catch (e) {
      debugPrint('ArtworkService download error ($uri): $e');
      return const _FetchResult.retryable();
    }
  }

  bool _looksLikeImage(Uint8List b) {
    if (b.length < 12) return false;
    final isJpeg = b[0] == 0xFF && b[1] == 0xD8;
    final isPng =
        b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47;
    final isWebp = b[0] == 0x52 &&
        b[1] == 0x49 &&
        b[2] == 0x46 &&
        b[3] == 0x46 &&
        b[8] == 0x57 &&
        b[9] == 0x45 &&
        b[10] == 0x42 &&
        b[11] == 0x50;
    return isJpeg || isPng || isWebp;
  }

  Future<void> _touchMiss(File missFile) async {
    try {
      await missFile.writeAsString('', flush: true);
    } catch (_) {}
  }
}

class _ItunesCoverArtAgent implements CoverArtAgent {
  final ArtworkService _service;
  final VoidCallback onRetryableError;

  const _ItunesCoverArtAgent(
    this._service, {
    required this.onRetryableError,
  });

  @override
  String get name => 'iTunes';

  @override
  CoverArtTier get tier => CoverArtTier.fast;

  @override
  Future<List<CoverArtCandidate>> search(CoverArtQuery query) async {
    final term = [
      if (query.artist.isNotEmpty) query.artist,
      query.title,
    ].join(' ').trim();
    if (term.isEmpty) return const [];

    final uri = Uri.https('itunes.apple.com', '/search', {
      'term': term,
      'entity': 'song',
      'media': 'music',
      'limit': '12',
    });

    final res = await _service._getJson(uri);
    if (res.status == _FetchStatus.retryableError) {
      onRetryableError();
      return const [];
    }

    final results = res.data?['results'];
    if (results is! List || results.isEmpty) return const [];

    final candidates = <CoverArtCandidate>[];
    for (final item in results) {
      if (item is! Map) continue;
      final art = item['artworkUrl100'];
      if (art is! String || art.isEmpty) continue;

      final dur = (item['trackTimeMillis'] as num?)?.toInt();
      candidates.add(
        CoverArtCandidate(
          imageUrl: art.replaceAll('100x100bb', '600x600bb'),
          source: name,
          title: (item['trackName'] as String?) ?? '',
          artist: (item['artistName'] as String?) ?? '',
          durationMs: dur != null && dur > 0 ? dur : null,
          width: 600,
          height: 600,
        ),
      );
    }
    return candidates;
  }
}

class _DeezerCoverArtAgent implements CoverArtAgent {
  final ArtworkService _service;
  final VoidCallback onRetryableError;

  const _DeezerCoverArtAgent(
    this._service, {
    required this.onRetryableError,
  });

  @override
  String get name => 'Deezer';

  @override
  CoverArtTier get tier => CoverArtTier.fast;

  @override
  Future<List<CoverArtCandidate>> search(CoverArtQuery query) async {
    final cleanArtist = query.artist.replaceAll('"', ' ').trim();
    final cleanTitle = query.title.replaceAll('"', ' ').trim();
    if (cleanTitle.isEmpty) return const [];

    if (cleanArtist.isNotEmpty) {
      final strict =
          await _runQuery('artist:"$cleanArtist" track:"$cleanTitle"');
      if (strict.status == _FetchStatus.retryableError) {
        onRetryableError();
        return const [];
      }
      final list = strict.data;
      if (list != null && list.isNotEmpty) return list;
    }

    final freeQuery = [
      if (cleanArtist.isNotEmpty) cleanArtist,
      cleanTitle,
    ].join(' ');
    final free = await _runQuery(freeQuery);
    if (free.status == _FetchStatus.retryableError) {
      onRetryableError();
      return const [];
    }
    return free.data ?? const [];
  }

  Future<_FetchResult<List<CoverArtCandidate>>> _runQuery(String q) async {
    final uri = Uri.https('api.deezer.com', '/search', {
      'q': q,
      'limit': '12',
    });

    final res = await _service._getJson(uri);
    if (res.status == _FetchStatus.retryableError) {
      return _FetchResult.retryable(statusCode: res.statusCode);
    }

    final data = res.data?['data'];
    if (data is! List || data.isEmpty) {
      return const _FetchResult.empty();
    }

    final candidates = <CoverArtCandidate>[];
    for (final item in data) {
      if (item is! Map) continue;
      final album = item['album'];
      if (album is! Map) continue;

      final big = album['cover_big'] as String?;
      final xl = album['cover_xl'] as String?;
      final medium = album['cover_medium'] as String?;

      final String? cover;
      final int size;
      if (big != null && big.isNotEmpty) {
        cover = big;
        size = 500;
      } else if (xl != null && xl.isNotEmpty) {
        cover = xl;
        size = 1000;
      } else if (medium != null && medium.isNotEmpty) {
        cover = medium;
        size = 250;
      } else {
        continue;
      }

      final artist = item['artist'];
      final candArtist =
          artist is Map ? ((artist['name'] as String?) ?? '') : '';
      final durSec = (item['duration'] as num?)?.toInt();

      candidates.add(
        CoverArtCandidate(
          imageUrl: cover,
          source: name,
          title: (item['title'] as String?) ?? '',
          artist: candArtist,
          durationMs: durSec != null && durSec > 0 ? durSec * 1000 : null,
          width: size,
          height: size,
        ),
      );
    }
    return _FetchResult.ok(candidates);
  }
}

class _QueryMeta {
  final String title;
  final String artist;
  final String primaryArtist;
  final String album;
  final String normTitle;
  final String normArtist;
  final String normPrimaryArtist;
  final String normAlbum;
  final int durationMs;

  const _QueryMeta({
    required this.title,
    required this.artist,
    required this.primaryArtist,
    required this.album,
    required this.normTitle,
    required this.normArtist,
    required this.normPrimaryArtist,
    required this.normAlbum,
    required this.durationMs,
  });
}