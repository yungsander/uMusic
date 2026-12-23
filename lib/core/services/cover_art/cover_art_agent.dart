enum CoverArtTier { fast, deep }

class CoverArtQuery {
  final String title;
  final String artist;
  final String? album;
  final int? durationMs;

  const CoverArtQuery({
    required this.title,
    required this.artist,
    this.album,
    this.durationMs,
  });

  @override
  bool operator ==(Object other) =>
      other is CoverArtQuery &&
      other.title == title &&
      other.artist == artist &&
      other.album == album &&
      other.durationMs == durationMs;

  @override
  int get hashCode => Object.hash(title, artist, album, durationMs);
}

class CoverArtCandidate {
  final String imageUrl;
  final String source;
  final String title;
  final String artist;
  final int? durationMs;
  final int? width;
  final int? height;

  const CoverArtCandidate({
    required this.imageUrl,
    required this.source,
    required this.title,
    required this.artist,
    this.durationMs,
    this.width,
    this.height,
  });

  /// Descarta miniaturas panorámicas (ej. thumbnails 16:9 de videos).
  /// Si el agente no informa dimensiones, se deja pasar para validar al descargar.
  bool get isSquareEnough {
    if (width == null || height == null || width! <= 0 || height! <= 0) {
      return true;
    }
    final ratio = width! / height!;
    return ratio >= 0.85 && ratio <= 1.15;
  }
}

class ScoredCoverArt {
  final CoverArtCandidate candidate;
  final double score;

  const ScoredCoverArt(this.candidate, this.score);
}

abstract interface class CoverArtAgent {
  String get name;
  CoverArtTier get tier;
  Future<List<CoverArtCandidate>> search(CoverArtQuery query);
}