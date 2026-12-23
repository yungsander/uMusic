import 'dart:async';

import 'cover_art_agent.dart';
import 'cover_art_matcher.dart';

class CoverArtCascadeService {
  final List<CoverArtAgent> agents;
  final Duration agentTimeout;
  final double autoAcceptScore;
  final double minCandidateScore;

  const CoverArtCascadeService({
    required this.agents,
    this.agentTimeout = const Duration(seconds: 6),
    this.autoAcceptScore = 0.82,
    this.minCandidateScore = 0.45,
  });

  /// Escaneo automático: corta apenas un candidato supera [autoAcceptScore].
  /// Usa [includeDeep: false] en lotes masivos y `true` en búsqueda puntual.
  Future<ScoredCoverArt?> findBest(
    CoverArtQuery query, {
    bool includeDeep = false,
  }) async {
    final activeAgents = _filterAgents(includeDeep);
    final variants = CoverArtMatcher.buildVariants(query);
    ScoredCoverArt? best;

    for (final agent in activeAgents) {
      for (final variant in variants) {
        final candidates = await _safeSearch(agent, variant);
        for (final candidate in candidates) {
          final score = CoverArtMatcher.score(query, candidate);
          if (score < minCandidateScore) continue;

          final scored = ScoredCoverArt(candidate, score);
          if (best == null || scored.score > best.score) {
            best = scored;
          }
          if (scored.score >= autoAcceptScore) {
            return scored;
          }
        }
      }
    }

    return best;
  }

  /// Para el selector manual (Nivel 3): reúne los mejores candidatos únicos.
  Future<List<ScoredCoverArt>> findCandidates(
    CoverArtQuery query, {
    bool includeDeep = true,
    int limit = 5,
  }) async {
    final activeAgents = _filterAgents(includeDeep);
    final variants = CoverArtMatcher.buildVariants(query);
    final bestByUrl = <String, ScoredCoverArt>{};

    for (final agent in activeAgents) {
      for (final variant in variants) {
        final candidates = await _safeSearch(agent, variant);
        for (final candidate in candidates) {
          final score = CoverArtMatcher.score(query, candidate);
          if (score < minCandidateScore) continue;

          final existing = bestByUrl[candidate.imageUrl];
          if (existing == null || score > existing.score) {
            bestByUrl[candidate.imageUrl] = ScoredCoverArt(candidate, score);
          }
        }

        // Si un agente ya entregó una coincidencia fuerte, no quemar variantes extra.
        final hasStrongHit = bestByUrl.values.any(
          (e) => e.candidate.source == agent.name && e.score >= autoAcceptScore,
        );
        if (hasStrongHit) break;
      }
    }

    final ranked = bestByUrl.values.toList()
      ..sort((a, b) => b.score.compareTo(a.score));
    return ranked.take(limit).toList(growable: false);
  }

  List<CoverArtAgent> _filterAgents(bool includeDeep) => agents
      .where((a) => includeDeep || a.tier == CoverArtTier.fast)
      .toList(growable: false);

  Future<List<CoverArtCandidate>> _safeSearch(
    CoverArtAgent agent,
    CoverArtQuery query,
  ) async {
    try {
      return await agent.search(query).timeout(agentTimeout);
    } on TimeoutException {
      return const [];
    } catch (_) {
      return const [];
    }
  }
}