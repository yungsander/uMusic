import 'cover_art_agent.dart';

class CoverArtMatcher {
  static final _noisePattern = RegExp(
    r'\s*[\(\[][^)\]]*(official|audio|video|lyrics?|visualizer|hd|hq|remaster(ed)?|slowed|reverb)[^)\]]*[\)\]]',
    caseSensitive: false,
  );
  static final _featInTitlePattern = RegExp(
    r'\s+(feat\.?|ft\.?|with)\s+.*$',
    caseSensitive: false,
  );
  static final _apostrophePattern = RegExp(r"['’`´]");
  static final _nonWordPattern = RegExp(r'[^\p{L}\p{N}\s]', unicode: true);
  static final _artistSplitPattern = RegExp(
    r'\s*(?:,|&|/|;|\bfeat\.?\b|\bft\.?\b)\s*|\s+[xX]\s+',
    caseSensitive: false,
  );
  static final _spacesPattern = RegExp(r'\s+');

  /// Genera consultas de más estricta a más flexible sin duplicados.
  /// Ej: "World's A Fuck" / "Sematary & Ghost Mountain" ->
  /// 1. ("World's A Fuck", "Sematary & Ghost Mountain", album)
  /// 2. ("Worlds A Fuck", "Sematary & Ghost Mountain", null)
  /// 3. ("World's A Fuck", "Sematary", null)
  /// 4. ("Worlds A Fuck", "Sematary", null)
  static List<CoverArtQuery> buildVariants(CoverArtQuery original) {
    final cleanTitle = _cleanTitle(original.title);
    final cleanArtist = original.artist.trim().replaceAll(_spacesPattern, ' ');
    final strippedTitle = _stripApostrophes(cleanTitle);
    final primaryArtist = _extractPrimaryArtist(cleanArtist);

    final variants = <CoverArtQuery>{
      CoverArtQuery(
        title: cleanTitle,
        artist: cleanArtist,
        album: original.album,
        durationMs: original.durationMs,
      ),
      if (strippedTitle != cleanTitle)
        CoverArtQuery(
          title: strippedTitle,
          artist: cleanArtist,
          durationMs: original.durationMs,
        ),
      if (primaryArtist != cleanArtist)
        CoverArtQuery(
          title: cleanTitle,
          artist: primaryArtist,
          durationMs: original.durationMs,
        ),
      if (primaryArtist != cleanArtist && strippedTitle != cleanTitle)
        CoverArtQuery(
          title: strippedTitle,
          artist: primaryArtist,
          durationMs: original.durationMs,
        ),
    };

    return variants.toList(growable: false);
  }

  /// Retorna un puntaje entre 0.0 y 1.0 (más pequeño desempate por resolución).
  static double score(CoverArtQuery target, CoverArtCandidate candidate) {
    if (!candidate.isSquareEnough) return 0;

    final titleScore = _diceSimilarity(
      _tokenize(_cleanTitle(target.title)),
      _tokenize(_cleanTitle(candidate.title)),
    );

    final targetArtistTokens = _tokenize(target.artist);
    final candidateArtistTokens = _tokenize(candidate.artist);
    final diceArtist = _diceSimilarity(targetArtistTokens, candidateArtistTokens);
    final containment = _containment(targetArtistTokens, candidateArtistTokens);
    final artistScore = diceArtist >= containment * 0.9
        ? diceArtist
        : containment * 0.9;

    final double base;
    if (target.durationMs != null && candidate.durationMs != null) {
      final durationScore = _durationSimilarity(
        target.durationMs!,
        candidate.durationMs!,
      );
      base = (titleScore * 0.55) + (artistScore * 0.30) + (durationScore * 0.15);
    } else {
      base = (titleScore * 0.65) + (artistScore * 0.35);
    }

    final resBonus = (candidate.width ?? 0) >= 500 ? 0.02 : 0.0;
    return (base + resBonus).clamp(0.0, 1.0);
  }

  static String _cleanTitle(String raw) => raw
      .replaceAll(_noisePattern, '')
      .replaceAll(_featInTitlePattern, '')
      .replaceAll(_spacesPattern, ' ')
      .trim();

  static String _stripApostrophes(String text) =>
      text.replaceAll(_apostrophePattern, '').replaceAll(_spacesPattern, ' ').trim();

  static String _extractPrimaryArtist(String artist) {
    final parts = artist.split(_artistSplitPattern);
    final first = parts.first.trim();
    return first.isEmpty ? artist : first;
  }

  static Set<String> _tokenize(String text) => text
      .toLowerCase()
      .replaceAll(_apostrophePattern, '')
      .replaceAll(_nonWordPattern, ' ')
      .split(_spacesPattern)
      .where((t) => t.isNotEmpty)
      .toSet();

  static double _diceSimilarity(Set<String> a, Set<String> b) {
    if (a.isEmpty || b.isEmpty) return 0;
    final matches = a.intersection(b).length;
    return (2 * matches) / (a.length + b.length);
  }

  static double _containment(Set<String> a, Set<String> b) {
    if (a.isEmpty || b.isEmpty) return 0;
    final matches = a.intersection(b).length;
    final smaller = a.length < b.length ? a.length : b.length;
    return matches / smaller;
  }

  static double _durationSimilarity(int aMs, int bMs) {
    final diff = (aMs - bMs).abs();
    if (diff <= 2500) return 1.0;
    if (diff <= 5000) return 0.7;
    if (diff <= 10000) return 0.3;
    return 0.0;
  }
}