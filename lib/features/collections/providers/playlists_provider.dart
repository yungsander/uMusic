import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Playlist {
  final String id;
  String name;
  final List<int> songIds;

  Playlist({required this.id, required this.name, List<int>? songIds})
      : songIds = songIds ?? [];

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'songs': songIds};

  factory Playlist.fromJson(Map<String, dynamic> json) => Playlist(
        id: json['id'] as String,
        name: json['name'] as String,
        songIds: (json['songs'] as List).map((e) => e as int).toList(),
      );
}

class RecentPlayEntry {
  final int songId;
  final int playedAtMs;

  const RecentPlayEntry({
    required this.songId,
    required this.playedAtMs,
  });

  DateTime get playedAt => DateTime.fromMillisecondsSinceEpoch(playedAtMs);

  Map<String, dynamic> toJson() => {'id': songId, 'at': playedAtMs};

  factory RecentPlayEntry.fromJson(Map<String, dynamic> json) =>
      RecentPlayEntry(
        songId: json['id'] as int,
        playedAtMs: json['at'] as int,
      );
}

/// Favoritos, playlists y estadísticas de escucha guardadas en el teléfono.
class PlaylistsProvider extends ChangeNotifier {
  static const _storageKey = 'umusic_collections_v1';
  static const int _maxRecentEntries = 50;

  final List<int> _favorites = []; // el más reciente primero
  final List<Playlist> _playlists = [];
  final Map<int, int> _playCounts = {};
  final List<RecentPlayEntry> _recent = [];
  int _totalListeningMs = 0;

  PlaylistsProvider() {
    _load();
  }

  List<int> get favoriteIds => List.unmodifiable(_favorites);
  List<Playlist> get playlists => List.unmodifiable(_playlists);
  Map<int, int> get playCounts => Map.unmodifiable(_playCounts);
  int get totalListeningMs => _totalListeningMs;

  int get totalPlays =>
      _playCounts.values.fold<int>(0, (sum, count) => sum + count);

  int playCountFor(int songId) => _playCounts[songId] ?? 0;

  DateTime? lastPlayedAt(int songId) {
    for (final entry in _recent) {
      if (entry.songId == songId) return entry.playedAt;
    }
    return null;
  }

  /// IDs ordenados de mayor a menor reproducción (desempata por más reciente).
  List<int> get mostPlayedIds {
    final recentOrder = <int, int>{};
    for (var i = 0; i < _recent.length; i++) {
      recentOrder[_recent[i].songId] = i;
    }

    final entries = _playCounts.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        if (byCount != 0) return byCount;
        final ra = recentOrder[a.key] ?? 9999;
        final rb = recentOrder[b.key] ?? 9999;
        return ra.compareTo(rb);
      });

    return entries.take(30).map((e) => e.key).toList();
  }

  /// IDs ordenados desde la última canción escuchada.
  List<int> get recentlyPlayedIds =>
      _recent.take(30).map((e) => e.songId).toList();

  bool isFavorite(int songId) => _favorites.contains(songId);

  Playlist? byId(String id) {
    for (final p in _playlists) {
      if (p.id == id) return p;
    }
    return null;
  }

  // ---------- Estadísticas de escucha ----------

  void addListeningTime(int deltaMs) {
    if (deltaMs <= 0) return;
    _totalListeningMs += deltaMs;
  }

  void recordPlay(int songId) {
    _playCounts[songId] = (_playCounts[songId] ?? 0) + 1;
    _recent.removeWhere((e) => e.songId == songId);
    _recent.insert(
      0,
      RecentPlayEntry(
        songId: songId,
        playedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    if (_recent.length > _maxRecentEntries) {
      _recent.removeRange(_maxRecentEntries, _recent.length);
    }
    notifyListeners();
    _save();
  }

  Future<void> flushStats() async {
    notifyListeners();
    await _save();
  }

  Future<void> resetStats() async {
    _playCounts.clear();
    _recent.clear();
    _totalListeningMs = 0;
    notifyListeners();
    await _save();
  }

  // ---------- Favoritos ----------

  void toggleFavorite(int songId) {
    if (!_favorites.remove(songId)) _favorites.insert(0, songId);
    notifyListeners();
    _save();
  }

  // ---------- Playlists ----------

  String createPlaylist(String name, {List<int> songIds = const []}) {
    final playlist = Playlist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim(),
      songIds: List.of(songIds),
    );
    _playlists.add(playlist);
    notifyListeners();
    _save();
    return playlist.id;
  }

  void renamePlaylist(String id, String name) {
    final p = byId(id);
    if (p == null) return;
    p.name = name.trim();
    notifyListeners();
    _save();
  }

  void reorderPlaylist(String playlistId, List<int> orderedIds) {
    final p = byId(playlistId);
    if (p == null) return;
    final rest = p.songIds.where((id) => !orderedIds.contains(id)).toList();
    p.songIds
      ..clear()
      ..addAll(orderedIds)
      ..addAll(rest);
    notifyListeners();
    _save();
  }

  void forgetSong(int songId) {
    _favorites.remove(songId);
    _playCounts.remove(songId);
    _recent.removeWhere((e) => e.songId == songId);
    for (final p in _playlists) {
      p.songIds.remove(songId);
    }
    notifyListeners();
    _save();
  }

  void deletePlaylist(String id) {
    _playlists.removeWhere((p) => p.id == id);
    notifyListeners();
    _save();
  }

  /// Devuelve false si la canción ya estaba en la playlist.
  bool addToPlaylist(String playlistId, int songId) {
    final p = byId(playlistId);
    if (p == null || p.songIds.contains(songId)) return false;
    p.songIds.add(songId);
    notifyListeners();
    _save();
    return true;
  }

  void removeFromPlaylist(String playlistId, int songId) {
    final p = byId(playlistId);
    if (p == null) return;
    p.songIds.remove(songId);
    notifyListeners();
    _save();
  }

  // ---------- Almacenamiento ----------

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        _favorites
          ..clear()
          ..addAll(((data['favorites'] as List?) ?? []).map((e) => e as int));
        _playlists
          ..clear()
          ..addAll(((data['playlists'] as List?) ?? [])
              .map((e) => Playlist.fromJson(e as Map<String, dynamic>)));

        _playCounts.clear();
        final rawCounts = data['playCounts'];
        if (rawCounts is Map) {
          for (final entry in rawCounts.entries) {
            final id = int.tryParse(entry.key.toString());
            final count = (entry.value as num?)?.toInt() ?? 0;
            if (id != null && count > 0) {
              _playCounts[id] = count;
            }
          }
        }

        _recent
          ..clear()
          ..addAll(((data['recent'] as List?) ?? [])
              .map((e) => RecentPlayEntry.fromJson(e as Map<String, dynamic>)));

        _totalListeningMs = (data['totalListeningMs'] as num?)?.toInt() ?? 0;
      }
    } catch (e) {
      debugPrint('Error al cargar favoritos y playlists: $e');
    }
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encodedCounts = <String, int>{
        for (final e in _playCounts.entries) e.key.toString(): e.value,
      };
      await prefs.setString(
        _storageKey,
        jsonEncode({
          'favorites': _favorites,
          'playlists': _playlists.map((p) => p.toJson()).toList(),
          'playCounts': encodedCounts,
          'recent': _recent.map((e) => e.toJson()).toList(),
          'totalListeningMs': _totalListeningMs,
        }),
      );
    } catch (e) {
      debugPrint('Error al guardar favoritos y playlists: $e');
    }
  }
}