import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/windows_library.dart';
import '../../../core/utils/text_utils.dart';
import '../models/song_sort.dart';

enum LibraryTab { songs, favorites, playlists, folders, albums, artists, genres }

class SongGroup {
  final String name;
  final List<SongModel> songs;
  const SongGroup(this.name, this.songs);
}

class FolderEntry {
  final String path;
  final String name;
  final String displayPath;
  final int songCount;
  final bool isIncluded;

  const FolderEntry({
    required this.path,
    required this.name,
    required this.displayPath,
    required this.songCount,
    required this.isIncluded,
  });
}

class LibraryProvider extends ChangeNotifier {
  static const _sortPrefKey = 'umusic_sort_v1';
  static const _last = '\uffff'; // los valores desconocidos quedan al final
  static const _prefExcludedFolders = 'excluded_folders';
  static const _prefIgnoreShort = 'ignore_short_audio';

  final OnAudioQuery _query = OnAudioQuery();

  List<SongModel> _allSongs = [];
  Set<String> _excludedFolders = {};
  bool _ignoreShortAudio = true;

  List<SongModel> songs = [];
  List<SongModel> visibleSongs = [];
  List<SongGroup> visibleGroups = [];
  bool loading = true;
  bool permissionDenied = false;

  bool get ignoreShortAudio => _ignoreShortAudio;

  int get totalDetectedSongs => _ignoreShortAudio
      ? _allSongs.where((s) => (s.duration ?? 0) > 30000).length
      : _allSongs.length;

  LibraryTab tab = LibraryTab.songs;
  String query = '';
  String _normQuery = '';
  SongSort sort = SongSort.defaultOrder;

  List<SongModel> _sortedAll = [];
  final Map<LibraryTab, List<SongGroup>> _groups = {};
  final Map<int, String> _haystack = {};
  final Map<int, SongModel> _byId = {};
  final Map<int, String> _titleKey = {};
  final Map<int, String> _artistKey = {};
  final Map<int, String> _albumKey = {};
  final Map<int, String> _composerKey = {};
  final Map<int, int> _yearOf = {};

  LibraryProvider() {
    _restoreSort();
  }

  void setTab(LibraryTab t) {
    tab = t;
    _applyFilter();
    notifyListeners();
  }

  void setQuery(String q) {
    query = q;
    _normQuery = normalize(q);
    _applyFilter();
    notifyListeners();
  }

  Future<void> setSort(SongSort value) async {
    if (value == sort) return;
    sort = value;
    _resort();
    _applyFilter();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sortPrefKey, value.name);
    } catch (e) {
      debugPrint('Error al guardar el orden: $e');
    }
  }

  /// Todas las carpetas con audio en el teléfono (incluidas las ocultas).
  List<FolderEntry> get allFolders {
    final counts = <String, int>{};
    for (final s in _allSongs) {
      if (_ignoreShortAudio && (s.duration ?? 0) <= 30000) continue;
      final dir = _dirOf(s.data);
      counts[dir] = (counts[dir] ?? 0) + 1;
    }

    final list = counts.entries.map((e) {
      return FolderEntry(
        path: e.key,
        name: _folderName(e.key),
        displayPath: _displayPath(e.key),
        songCount: e.value,
        isIncluded: !_excludedFolders.contains(e.key),
      );
    }).toList();

    list.sort((a, b) => normalize(a.name).compareTo(normalize(b.name)));
    return list;
  }

  Future<void> _loadFilterPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _excludedFolders =
          (prefs.getStringList(_prefExcludedFolders) ?? const []).toSet();
      _ignoreShortAudio = prefs.getBool(_prefIgnoreShort) ?? true;
    } catch (e) {
      debugPrint('Error al cargar filtros de carpetas: $e');
    }
  }

  void _applyFilters() {
    songs = _allSongs.where((s) {
      if (_excludedFolders.contains(_dirOf(s.data))) return false;
      if (_ignoreShortAudio && (s.duration ?? 0) <= 30000) return false;
      return true;
    }).toList();
  }

  void _rebuildLibrary() {
    _applyFilters();
    _buildIndex();
    _resort();
    _buildGroups();
    _applyFilter();
  }

  Future<void> toggleFolder(String folderPath) async {
    if (_excludedFolders.contains(folderPath)) {
      _excludedFolders.remove(folderPath);
    } else {
      _excludedFolders.add(folderPath);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _prefExcludedFolders,
      _excludedFolders.toList(),
    );
    _rebuildLibrary();
    notifyListeners();
  }

  Future<void> setExcludedFolders(Set<String> paths) async {
    _excludedFolders = Set<String>.from(paths);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _prefExcludedFolders,
      _excludedFolders.toList(),
    );
    _rebuildLibrary();
    notifyListeners();
  }

  Future<void> setIgnoreShortAudio(bool value) async {
    _ignoreShortAudio = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefIgnoreShort, value);
    _rebuildLibrary();
    notifyListeners();
  }

  static String _dirOf(String filePath) {
    final path = filePath.replaceAll('\\', '/');
    final lastSlash = path.lastIndexOf('/');
    return lastSlash > 0 ? path.substring(0, lastSlash) : '';
  }

  static String _displayPath(String dirPath) {
    const prefix = '/storage/emulated/0/';
    if (dirPath.startsWith(prefix)) return dirPath.substring(prefix.length);
    if (dirPath == '/storage/emulated/0') return 'Almacenamiento interno';
    return dirPath.isEmpty ? 'Sin carpeta' : dirPath;
  }

  Future<void> _restoreSort() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_sortPrefKey);
      final restored = SongSort.values.firstWhere(
        (s) => s.name == saved,
        orElse: () => SongSort.defaultOrder,
      );
      if (restored != sort) {
        sort = restored;
        _resort();
        _applyFilter();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error al cargar el orden: $e');
    }
  }

  /// Convierte identificadores en canciones, omitiendo las que ya no existen.
  List<SongModel> songsFor(Iterable<int> ids) {
    final result = <SongModel>[];
    for (final id in ids) {
      final song = _byId[id];
      if (song != null) result.add(song);
    }
    return result;
  }

  /// Indica si una canción coincide con la búsqueda actual.
  bool matchesQuery(SongModel s) {
    if (_normQuery.isEmpty) return true;
    return (_haystack[s.id] ?? '').contains(_normQuery);
  }

  bool hasSong(int id) => _byId.containsKey(id);

  /// Quita una canción de la biblioteca (por ejemplo, tras borrarla del teléfono).
  void removeSong(int id) {
    _allSongs.removeWhere((s) => s.id == id);
    _rebuildLibrary();
    notifyListeners();
  }

  Future<void> load() async {
    loading = true;
    permissionDenied = false;
    notifyListeners();

    try {
      if (!Platform.isWindows) {
        final granted = await _requestPermission();
        if (!granted) {
          permissionDenied = true;
          return;
        }
        await _requestNotificationPermission();
      }
      await _loadFilterPrefs();

      _allSongs = Platform.isWindows
          ? await WindowsLibrary.scan()
          : await _query.querySongs(
              sortType: SongSortType.TITLE,
              orderType: OrderType.ASC_OR_SMALLER,
              uriType: UriType.EXTERNAL,
              ignoreCase: true,
            );

      _rebuildLibrary();
    } catch (e) {
      debugPrint('Error al cargar la biblioteca: $e');
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  String _clean(String? v, String fallback) {
    if (v == null || v.isEmpty || v == '<unknown>') return fallback;
    return v;
  }

  /// Clave de texto para ordenar; lo desconocido va al final.
  String _textKey(String? v) {
    if (v == null || v.isEmpty || v == '<unknown>') return _last;
    return normalize(v);
  }

  int _readYear(SongModel s) {
    final v = s.getMap['year'];
    if (v is int) return v;
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  void _buildIndex() {
    _haystack.clear();
    _byId.clear();
    _titleKey.clear();
    _artistKey.clear();
    _albumKey.clear();
    _composerKey.clear();
    _yearOf.clear();

    for (final s in songs) {
      _byId[s.id] = s;
      _haystack[s.id] = normalize(
        '${s.title} ${_clean(s.artist, '')} ${_clean(s.album, '')}',
      );
      _titleKey[s.id] = normalize(s.title);
      _artistKey[s.id] = _textKey(s.artist);
      _albumKey[s.id] = _textKey(s.album);
      _composerKey[s.id] = _textKey(s.composer);
      _yearOf[s.id] = _readYear(s);
    }
  }

  // ---------- Orden ----------

  int _cTitle(SongModel a, SongModel b) =>
      (_titleKey[a.id] ?? '').compareTo(_titleKey[b.id] ?? '');

  int _cArtist(SongModel a, SongModel b) {
    final r = (_artistKey[a.id] ?? _last).compareTo(_artistKey[b.id] ?? _last);
    return r != 0 ? r : _cTitle(a, b);
  }

  int _cAlbum(SongModel a, SongModel b) {
    var r = (_albumKey[a.id] ?? _last).compareTo(_albumKey[b.id] ?? _last);
    if (r != 0) return r;
    r = (a.track ?? 0).compareTo(b.track ?? 0);
    return r != 0 ? r : _cTitle(a, b);
  }

  // Más reciente primero; las que no tienen dato quedan al final
  int _cYear(SongModel a, SongModel b) {
    final r = (_yearOf[b.id] ?? 0).compareTo(_yearOf[a.id] ?? 0);
    return r != 0 ? r : _cTitle(a, b);
  }

  int _cDateAdded(SongModel a, SongModel b) {
    final r = (b.dateAdded ?? 0).compareTo(a.dateAdded ?? 0);
    return r != 0 ? r : _cTitle(a, b);
  }

  int _cDateModified(SongModel a, SongModel b) {
    final r = (b.dateModified ?? 0).compareTo(a.dateModified ?? 0);
    return r != 0 ? r : _cTitle(a, b);
  }

  int _cComposer(SongModel a, SongModel b) {
    final r =
        (_composerKey[a.id] ?? _last).compareTo(_composerKey[b.id] ?? _last);
    return r != 0 ? r : _cTitle(a, b);
  }

  Comparator<SongModel> _comparator() => switch (sort) {
        SongSort.defaultOrder || SongSort.ascending => _cTitle,
        SongSort.descending => (a, b) => _cTitle(b, a),
        SongSort.artist => _cArtist,
        SongSort.album => _cAlbum,
        SongSort.year => _cYear,
        SongSort.dateAdded => _cDateAdded,
        SongSort.dateModified => _cDateModified,
        SongSort.composer => _cComposer,
      };

  void _resort() {
    _sortedAll = List<SongModel>.of(songs)..sort(_comparator());
  }

  // ---------- Grupos y filtro ----------

  void _buildGroups() {
    _groups[LibraryTab.folders] = _buildFolderGroups();
    _groups[LibraryTab.albums] = _groupBy(
      (s) => _clean(s.album, 'Álbum desconocido'),
      sortSongs: (a, b) => (a.track ?? 0).compareTo(b.track ?? 0),
    );
    _groups[LibraryTab.artists] =
        _groupBy((s) => _clean(s.artist, 'Artista desconocido'));
    _groups[LibraryTab.genres] =
        _groupBy((s) => _clean(s.genre, 'Sin género'));
  }

  List<SongGroup> _buildFolderGroups() {
    final byDir = <String, List<SongModel>>{};
    for (final s in songs) {
      final path = s.data.replaceAll('\\', '/');
      final lastSlash = path.lastIndexOf('/');
      final dir = lastSlash > 0 ? path.substring(0, lastSlash) : '';
      byDir.putIfAbsent(dir, () => []).add(s);
    }

    final groups = <SongGroup>[];
    for (final entry in byDir.entries) {
      final list = entry.value..sort(_cTitle);
      groups.add(SongGroup(_folderName(entry.key), list));
    }

    groups.sort((a, b) => normalize(a.name).compareTo(normalize(b.name)));
    return groups;
  }

  String _folderName(String dirPath) {
    if (dirPath.isEmpty) return 'Sin carpeta';
    final slash = dirPath.lastIndexOf('/');
    final name = slash >= 0 ? dirPath.substring(slash + 1) : dirPath;
    if (name.isEmpty || name == '0') return 'Almacenamiento interno';
    return name;
  }

  List<SongGroup> _groupBy(
    String Function(SongModel) key, {
    int Function(SongModel, SongModel)? sortSongs,
  }) {
    final map = <String, List<SongModel>>{};
    for (final s in songs) {
      map.putIfAbsent(key(s), () => []).add(s);
    }
    if (sortSongs != null) {
      for (final list in map.values) {
        list.sort(sortSongs);
      }
    }
    return map.entries.map((e) => SongGroup(e.key, e.value)).toList()
      ..sort((a, b) => normalize(a.name).compareTo(normalize(b.name)));
  }

  void _applyFilter() {
    final q = _normQuery;
    if (tab == LibraryTab.songs) {
      visibleSongs = q.isEmpty
          ? _sortedAll
          : _sortedAll
              .where((s) => (_haystack[s.id] ?? '').contains(q))
              .toList();
    } else {
      // Favoritos y playlists se filtran en su propia vista
      final all = _groups[tab] ?? const <SongGroup>[];
      visibleGroups = q.isEmpty
          ? all
          : all.where((g) => normalize(g.name).contains(q)).toList();
    }
  }

  // ---------- Permisos ----------

  Future<bool> _requestPermission() async {
    if (Platform.isIOS) {
      return (await Permission.mediaLibrary.request()).isGranted;
    }

    if (await Permission.audio.isGranted) return true;

    // Al arrancar, la Activity a veces aún no está lista: reintenta
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        var status = await Permission.audio.request();
        if (!status.isGranted) {
          status = await Permission.storage.request();
        }
        return status.isGranted;
      } on PlatformException {
        await Future.delayed(const Duration(milliseconds: 400));
      }
    }
    return false;
  }

  // Android 13+ pide permiso para mostrar notificaciones
  Future<void> _requestNotificationPermission() async {
    if (!Platform.isAndroid) return;
    try {
      if (await Permission.notification.isDenied) {
        await Permission.notification.request();
      }
    } catch (e) {
      debugPrint('Error al pedir permiso de notificaciones: $e');
    }
  }
}
