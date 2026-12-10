import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:audio_service/audio_service.dart' show MediaItem;
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/utils/song_utils.dart';
import '../../audio/audio_settings.dart';
import '../../collections/providers/playlists_provider.dart';
import '../services/audio_handler.dart';
import '../services/crossfade_engine.dart';

class PlayerProvider extends ChangeNotifier
    implements ExternalPlaybackDelegate {
  static const _queueKey = 'umusic_queue_v1';
  static const _stateKey = 'umusic_playback_v1';

  final AudioPlayer _player;
  final AudioSettings _settings;
  final PlaylistsProvider? _collections;
  final Random _random = Random();
  late final CrossfadeEngine _engine;
  Timer? _ticker;

  // Para el fundido simple y para detectar cambios en los ajustes
  double _lastVolume = 1.0;
  int _lastFadeSeconds = 0;
  bool _lastOverlap = true;
  double _lastSpeed = 1.0;
  double _lastPitch = 1.0;

  // Seguimiento de estadísticas de escucha
  int? _trackedSongId;
  int _songListenedMs = 0;
  bool _songPlayCounted = false;
  Duration? _lastPosForStats;
  bool _statsDirty = false;

  // Temporizador de apagado
  DateTime? _sleepEndTime;
  Timer? _sleepTimer;
  bool _sleepAtTrackEnd = false;

  List<SongModel> _queue = [];
  List<SongModel> _original = [];
  int _loadId = 0;
  bool _loading = false; // cargando una cola nueva
  bool _busy = false; // editando la cola (mover, quitar, mezclar)

  SongModel? current;
  bool isPlaying = false;
  bool shuffle = false;
  LoopMode loopMode = LoopMode.off;

  List<SongModel> get queue => _queue;
  int get currentQueueIndex => _queue.indexWhere((s) => s.id == current?.id);

  Duration? get sleepRemaining {
    final end = _sleepEndTime;
    if (end == null) return null;
    final diff = end.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  bool get sleepAtTrackEnd => _sleepAtTrackEnd;
  bool get hasSleepTimer => _sleepEndTime != null || _sleepAtTrackEnd;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;

  PlayerProvider(
    UMusicAudioHandler handler,
    this._settings, [
    this._collections,
  ]) : _player = handler.player {
    handler.bindDelegate(this);
    _lastFadeSeconds = _settings.crossfadeSeconds;
    _lastOverlap = _settings.crossfadeOverlap;
    _lastSpeed = _settings.speed;
    _lastPitch = _settings.pitch;

    _engine = CrossfadeEngine(
      main: _player,
      settings: _settings,
      currentSong: () => current,
      buildSource: _source,
      canAdvance: () =>
          !_loading &&
          !_busy &&
          !_sleepAtTrackEnd &&
          loopMode != LoopMode.one &&
          _player.hasNext,
    );

    _player.playerStateStream.listen((state) {
      final wasPlaying = isPlaying;
      final completed = state.processingState == ProcessingState.completed;
      isPlaying = state.playing && !completed;
      if (completed) {
        if (_sleepAtTrackEnd) {
          unawaited(_finishSleepTimer());
        } else if (state.playing) {
          // Sincroniza el estado real de pausa en just_audio y en la notificación
          unawaited(_player.pause());
        }
      }
      notifyListeners();
      if (wasPlaying && !isPlaying) {
        _lastPosForStats = null;
        if (_statsDirty) {
          _statsDirty = false;
          unawaited(_collections?.flushStats());
        }
        // Si estaba mezclando, la mezcla se corta al pausar
        unawaited(_engine.cancel());
        _savePlayback();
      }
    });

    _player.currentIndexStream.listen((index) {
      // Durante cargas o ediciones se ignoran los índices intermedios
      if (_loading || _busy) return;
      if (index == null || index >= _queue.length) return;
      if (index != _player.currentIndex) return;
      final changed = current?.id != _queue[index].id;
      current = _queue[index];
      if (_sleepAtTrackEnd && changed) {
        unawaited(_finishSleepTimer());
        return;
      }
      notifyListeners();
      _savePlayback();
      _engine.reset(); // no hace nada si el cambio lo provocó la mezcla
    });

    _player.playbackEventStream.listen(
      (_) {},
      onError: (Object e, StackTrace st) {
        debugPrint('Error del reproductor: $e');
      },
    );

    // Mientras suena, guarda la posición y las estadísticas cada 5 segundos
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      if (isPlaying) _savePlayback();
      if (_statsDirty) {
        _statsDirty = false;
        unawaited(_collections?.flushStats());
      }
    });

    // Crossfade y estadísticas de reproducción
    _player.positionStream.listen((position) {
      _trackListening(position);

      final inSleepFade =
          sleepRemaining != null && sleepRemaining!.inMilliseconds <= 10000;
      if (_settings.crossfadeOverlap && !inSleepFade) {
        _engine.onPosition(position);
      } else {
        _applyFade(position);
      }
    });
    _settings.addListener(_onSettingsChanged);
  }

  void _trackListening(Duration position) {
    final song = current;
    final collections = _collections;
    if (!isPlaying || song == null || collections == null) {
      _lastPosForStats = null;
      return;
    }

    if (_trackedSongId != song.id) {
      _trackedSongId = song.id;
      _songListenedMs = 0;
      _songPlayCounted = false;
      _lastPosForStats = position;
      return;
    }

    final prev = _lastPosForStats;
    _lastPosForStats = position;
    if (prev == null) return;

    final deltaMs = position.inMilliseconds - prev.inMilliseconds;
    if (deltaMs > 0 && deltaMs <= 2500) {
      _songListenedMs += deltaMs;
      collections.addListeningTime(deltaMs);
      _statsDirty = true;

      final totalMs = song.duration ?? _player.duration?.inMilliseconds ?? 0;
      final thresholdMs = totalMs > 0
          ? max(2000, min(10000, (totalMs * 0.4).round()))
          : 10000;

      if (!_songPlayCounted && _songListenedMs >= thresholdMs) {
        _songPlayCounted = true;
        collections.recordPlay(song.id);
      }
    } else if (deltaMs < -2000 &&
        _songPlayCounted &&
        position.inMilliseconds < 1500) {
      // Si la canción se repite desde el inicio, permite contabilizar la nueva vuelta
      _songListenedMs = 0;
      _songPlayCounted = false;
    }
  }

  Future<void> _applyPlaybackParams() async {
    try {
      await _player.setSpeed(_settings.speed);
      await _player.setPitch(_settings.pitch);
    } catch (e) {
      debugPrint('Error al aplicar velocidad o tono: $e');
    }
  }

  // ---------- Temporizador de apagado ----------

  void startSleepTimer(Duration duration) {
    _sleepTimer?.cancel();
    _sleepAtTrackEnd = false;
    _restoreLoopAfterSleep();
    _sleepEndTime = DateTime.now().add(duration);
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _onSleepTick();
    });
    notifyListeners();
  }

  void addSleepTime(Duration extra) {
    final end = _sleepEndTime;
    if (end == null) {
      startSleepTimer(extra);
      return;
    }
    _sleepEndTime = end.add(extra);
    if ((_sleepEndTime!.difference(DateTime.now())).inSeconds > 10 &&
        _lastVolume < 1.0 &&
        _settings.crossfadeOverlap) {
      _lastVolume = 1.0;
      _player.setVolume(1.0);
    }
    notifyListeners();
  }

  void setSleepAtTrackEnd(bool value) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndTime = null;
    _sleepAtTrackEnd = value;
    if (_lastVolume < 1.0 && _settings.crossfadeOverlap) {
      _lastVolume = 1.0;
      _player.setVolume(1.0);
    }
    if (value) {
      unawaited(_engine.cancel());
      if (loopMode == LoopMode.one) {
        unawaited(_player.setLoopMode(LoopMode.off));
      }
    } else {
      _restoreLoopAfterSleep();
    }
    notifyListeners();
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndTime = null;
    _sleepAtTrackEnd = false;
    _restoreLoopAfterSleep();
    if (_lastVolume < 1.0) {
      _lastVolume = 1.0;
      _player.setVolume(1.0);
    }
    notifyListeners();
  }

  void _restoreLoopAfterSleep() {
    if (loopMode == LoopMode.one) {
      unawaited(_player.setLoopMode(LoopMode.one));
    }
  }

  double _sleepVolumeMultiplier() {
    final rem = sleepRemaining;
    if (rem == null || rem.inMilliseconds > 10000) return 1.0;
    final t = (rem.inMilliseconds / 10000.0).clamp(0.0, 1.0);
    return t * t;
  }

  void _onSleepTick() {
    final rem = sleepRemaining;
    if (rem == null) return;
    if (rem <= Duration.zero) {
      unawaited(_finishSleepTimer());
      return;
    }
    if (rem.inMilliseconds <= 10000 && isPlaying) {
      unawaited(_engine.cancel());
      if (_settings.crossfadeOverlap) {
        final target = _sleepVolumeMultiplier();
        if ((target - _lastVolume).abs() >= 0.02 || target <= 0.0) {
          _lastVolume = target;
          _player.setVolume(target);
        }
      } else {
        _applyFade(_player.position);
      }
    }
    notifyListeners();
  }

  Future<void> _finishSleepTimer() async {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndTime = null;
    _sleepAtTrackEnd = false;
    _restoreLoopAfterSleep();
    notifyListeners();

    await _engine.cancel();
    if (_player.playing) {
      await _player.pause();
    }
    _lastVolume = 1.0;
    await _player.setVolume(1.0);
    _savePlayback();
  }

  // ---------- Fundido simple y actualización de parámetros ----------

  void _onSettingsChanged() {
    if ((_settings.speed - _lastSpeed).abs() >= 0.001) {
      _lastSpeed = _settings.speed;
      unawaited(_player.setSpeed(_settings.speed));
    }
    if ((_settings.pitch - _lastPitch).abs() >= 0.001) {
      _lastPitch = _settings.pitch;
      unawaited(_player.setPitch(_settings.pitch));
    }

    final fadeChanged = _settings.crossfadeSeconds != _lastFadeSeconds ||
        _settings.crossfadeOverlap != _lastOverlap;
    if (!fadeChanged) return;
    _lastFadeSeconds = _settings.crossfadeSeconds;
    _lastOverlap = _settings.crossfadeOverlap;

    // Vuelve el volumen a 1 y descarta lo que estaba preparado
    unawaited(_engine.cancel());
    _lastVolume = 1.0;
    if (!_settings.crossfadeOverlap) _applyFade(_player.position);
  }

  /// Baja el volumen en los últimos segundos de cada canción y lo sube
  /// en los primeros de la siguiente.
  void _applyFade(Duration position) {
    final fade = _settings.crossfadeSeconds;
    final total = _player.duration;

    var target = 1.0;
    if (!(_settings.crossfadeOverlap) &&
        fade > 0 &&
        total != null &&
        total.inMilliseconds > fade * 2000) {
      final f = fade * 1000.0;
      final p = position.inMilliseconds.toDouble();
      final remaining = total.inMilliseconds - p;
      final t = min(1.0, min(p / f, remaining / f)).clamp(0.0, 1.0).toDouble();
      target = t * t; // curva suave
    }

    target *= _sleepVolumeMultiplier();

    if ((target - _lastVolume).abs() >= 0.02 ||
        (target >= 1.0 && _lastVolume < 1.0) ||
        (target <= 0.0 && _lastVolume > 0.0)) {
      _lastVolume = target;
      _player.setVolume(target);
    }
  }

  // ---------- Metadatos para la notificación ----------

  MediaItem _mediaItem(SongModel s) {
    final dur = s.duration;
    final album = s.album;
    return MediaItem(
      id: s.id.toString(),
      title: s.title,
      artist: s.artistName,
      album: (album == null || album == '<unknown>') ? null : album,
      duration: (dur != null && dur > 0) ? Duration(milliseconds: dur) : null,
      artUri: s.albumId != null
          ? Uri.parse('content://media/external/audio/albumart/${s.albumId}')
          : null,
    );
  }

  AudioSource _source(SongModel s) {
    final uri = s.uri;
    return AudioSource.uri(
      uri != null ? Uri.parse(uri) : Uri.file(s.data),
      tag: _mediaItem(s),
    );
  }

  // ---------- Guardar y restaurar la sesión ----------

  Future<void> _saveQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _queueKey,
        jsonEncode({
          'queue': _queue.map((s) => s.id).toList(),
          'original': _original.map((s) => s.id).toList(),
        }),
      );
    } catch (e) {
      debugPrint('Error al guardar la cola: $e');
    }
  }

  Future<void> _savePlayback() async {
    final song = current;
    if (song == null || _loading) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _stateKey,
        jsonEncode({
          'currentId': song.id,
          'positionMs': _player.position.inMilliseconds,
          'shuffle': shuffle,
          'loop': loopMode.index,
        }),
      );
    } catch (e) {
      debugPrint('Error al guardar el estado: $e');
    }
  }

  /// Carga la última cola, canción y posición, sin empezar a sonar.
  /// [resolve] convierte identificadores en canciones de la biblioteca.
  Future<void> restoreSession(
    List<SongModel> Function(Iterable<int>) resolve,
  ) async {
    if (current != null) return; // el usuario ya empezó a reproducir algo

    try {
      final prefs = await SharedPreferences.getInstance();
      final queueRaw = prefs.getString(_queueKey);
      final stateRaw = prefs.getString(_stateKey);
      if (queueRaw == null || stateRaw == null) return;

      final queueData = jsonDecode(queueRaw) as Map<String, dynamic>;
      final state = jsonDecode(stateRaw) as Map<String, dynamic>;

      final songs = resolve(
        ((queueData['queue'] as List?) ?? []).map((e) => e as int),
      );
      if (songs.isEmpty) return;

      final savedId = state['currentId'];
      var index = songs.indexWhere((s) => s.id == savedId);
      final found = index >= 0;
      if (!found) index = 0;
      final position = Duration(
        milliseconds: found ? (state['positionMs'] as int? ?? 0) : 0,
      );

      shuffle = state['shuffle'] as bool? ?? false;
      final loopIndex = state['loop'] as int? ?? 0;
      loopMode = LoopMode
          .values[loopIndex.clamp(0, LoopMode.values.length - 1).toInt()];
      _original = shuffle
          ? resolve(((queueData['original'] as List?) ?? []).map((e) => e as int))
          : [];

      final id = ++_loadId;
      _loading = true;
      _queue = songs;
      current = songs[index];
      notifyListeners();

      try {
        await _player.setAudioSources(
          songs.map(_source).toList(),
          initialIndex: index,
          initialPosition: position,
        );
        if (id != _loadId) return;
        await _player.setLoopMode(loopMode);
        await _applyPlaybackParams();
        _settings.initEqualizer();
      } on PlayerInterruptedException {
        return;
      } finally {
        if (id == _loadId) _loading = false;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('No se pudo restaurar la sesión: $e');
    }
  }

  // ---------- Reproducción ----------

  Future<void> playQueue(List<SongModel> songs, int index) async {
    unawaited(_engine.cancel());
    final id = ++_loadId;
    _loading = true;

    List<SongModel> order;
    int startIndex;
    if (shuffle) {
      // La canción elegida va primero; el resto se mezcla
      _original = List.of(songs);
      final rest = List.of(songs)..removeAt(index);
      rest.shuffle(_random);
      order = [songs[index], ...rest];
      startIndex = 0;
    } else {
      _original = [];
      order = List.of(songs);
      startIndex = index;
    }

    _queue = order;
    current = order[startIndex];
    notifyListeners();

    try {
      await _player.setAudioSources(
        order.map(_source).toList(),
        initialIndex: startIndex,
      );
      if (id != _loadId) return;
      current = order[startIndex];
      _loading = false;
      notifyListeners();
      _saveQueue();
      _savePlayback();
      await _applyPlaybackParams();
      _settings.initEqualizer();

      // Sin await: play() solo termina cuando la reproducción se pausa o acaba
      _player.play().catchError((Object e) {
        debugPrint('Error al reproducir: $e');
      });
    } on PlayerInterruptedException {
      // Empezó otra carga: se ignora
    } catch (e) {
      debugPrint('Error al reproducir: $e');
    } finally {
      if (id == _loadId) _loading = false;
    }
  }

  /// Reproduce una lista en orden aleatorio, empezando por una canción al azar.
  Future<void> playShuffled(List<SongModel> songs) async {
    if (songs.isEmpty) return;
    shuffle = true;
    await playQueue(songs, _random.nextInt(songs.length));
  }

  Future<void> play() async {
    if (_queue.isEmpty) return;
    if (_player.processingState == ProcessingState.completed) {
      await playAt(0);
      return;
    }
    await _player.play();
  }

  Future<void> pause() async {
    await _engine.cancel();
    await _player.pause();
  }

  void togglePlay() {
    if (isPlaying) {
      unawaited(pause());
    } else {
      unawaited(play());
    }
  }

  void _ensurePlaying() {
    if (_queue.isEmpty || _player.playing) return;
    _player.play().catchError((Object e) {
      debugPrint('Error al reproducir: $e');
    });
  }

  Future<void> next() async {
    await _engine.cancel();
    if (_player.hasNext) {
      await _player.seekToNext();
      _ensurePlaying();
    } else if (loopMode == LoopMode.all && _queue.isNotEmpty) {
      await playAt(0);
    }
  }

  Future<void> previous() async {
    await _engine.cancel();
    if (_player.hasPrevious) {
      await _player.seekToPrevious();
      _ensurePlaying();
    } else {
      await _player.seek(Duration.zero);
      _ensurePlaying();
    }
  }

  Future<void> seek(Duration position) async {
    await _engine.cancel();
    _lastPosForStats = position;
    await _player.seek(position);
    if (!_settings.crossfadeOverlap) {
      _applyFade(position);
    } else if (_lastVolume < 1.0 &&
        (sleepRemaining == null || sleepRemaining!.inMilliseconds > 10000)) {
      _lastVolume = 1.0;
      await _player.setVolume(1.0);
    }
  }

  // ---------- Controles externos (notificación, bloqueo, Bluetooth) ----------

  @override
  Future<void> handleExternalPlay() => play();

  @override
  Future<void> handleExternalPause() => pause();

  @override
  Future<void> handleExternalSeek(Duration position) => seek(position);

  @override
  Future<void> handleExternalNext() => next();

  @override
  Future<void> handleExternalPrevious() => previous();

  // ---------- Aleatorio y repetición ----------

  Future<void> toggleShuffle() async {
    shuffle = !shuffle;
    notifyListeners();
    if (_queue.length < 2) {
      _savePlayback();
      return;
    }

    final i = _player.currentIndex;
    if (i == null) return;
    final oldLength = _queue.length;

    _busy = true;
    try {
      if (shuffle) {
        _original = List.of(_queue);
        final after = _queue.sublist(i + 1)..shuffle(_random);
        _queue = [..._queue.sublist(0, i + 1), ...after];
        notifyListeners();
        if (after.isNotEmpty) {
          await _player.removeAudioSourceRange(i + 1, oldLength);
          await _player.addAudioSources(after.map(_source).toList());
        }
      } else {
        // Restaura el orden original, conservando solo lo que sigue en la cola
        final present = _queue.map((s) => s.id).toSet();
        final restored =
            _original.where((s) => present.contains(s.id)).toList();
        final k = restored.indexWhere((s) => s.id == current?.id);
        if (k < 0) return;
        final before = restored.sublist(0, k);
        final after = restored.sublist(k + 1);
        _queue = restored;
        _original = [];
        notifyListeners();
        if (i + 1 < oldLength) {
          await _player.removeAudioSourceRange(i + 1, oldLength);
        }
        if (i > 0) await _player.removeAudioSourceRange(0, i);
        if (before.isNotEmpty) {
          await _player.insertAudioSources(0, before.map(_source).toList());
        }
        if (after.isNotEmpty) {
          await _player.addAudioSources(after.map(_source).toList());
        }
      }
    } catch (e) {
      debugPrint('Error al cambiar el aleatorio: $e');
    } finally {
      _busy = false;
      notifyListeners();
      _saveQueue();
      _savePlayback();
    }
  }

  Future<void> cycleLoop() async {
    loopMode = switch (loopMode) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    final effectiveLoop = (_sleepAtTrackEnd && loopMode == LoopMode.one)
        ? LoopMode.off
        : loopMode;
    await _player.setLoopMode(effectiveLoop);
    notifyListeners();
    _savePlayback();
  }

  // ---------- Cola ----------

  /// Salta a una canción de la cola.
  Future<void> playAt(int index) async {
    if (index < 0 || index >= _queue.length) return;
    await _engine.cancel();
    current = _queue[index];
    notifyListeners();
    await _player.seek(Duration.zero, index: index);
    _ensurePlaying();
    _savePlayback();
  }

  /// Cambia de lugar una canción (recibe los índices de ReorderableListView).
  Future<void> moveInQueue(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex -= 1;
    if (oldIndex == newIndex) return;
    if (oldIndex < 0 || oldIndex >= _queue.length) return;

    _busy = true;
    final item = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, item);
    notifyListeners();
    try {
      await _player.moveAudioSource(oldIndex, newIndex);
    } catch (e) {
      debugPrint('Error al mover en la cola: $e');
    } finally {
      _busy = false;
      notifyListeners();
      _saveQueue();
    }
  }

  /// Quita una canción de la cola (la que está sonando no se puede quitar).
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    if (index == _player.currentIndex) return;

    _busy = true;
    _queue.removeAt(index);
    notifyListeners();
    try {
      await _player.removeAudioSourceAt(index);
    } catch (e) {
      debugPrint('Error al quitar de la cola: $e');
    } finally {
      _busy = false;
      notifyListeners();
      _saveQueue();
    }
  }

  /// Agrega una canción al final de la cola. Devuelve false si ya estaba.
  Future<bool> addToQueue(SongModel song) async {
    if (_queue.isEmpty || current == null) {
      await playQueue([song], 0);
      return true;
    }
    if (_queue.any((s) => s.id == song.id)) return false;

    _busy = true;
    try {
      _queue.add(song);
      if (shuffle) _original.add(song);
      notifyListeners();
      await _player.addAudioSource(_source(song));
      _saveQueue();
      return true;
    } catch (e) {
      debugPrint('Error al agregar a la cola: $e');
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Pone una canción justo después de la que suena.
  /// Si ya estaba en la cola, la mueve a ese lugar.
  Future<void> playNext(SongModel song) async {
    if (_queue.isEmpty || current == null) {
      await playQueue([song], 0);
      return;
    }

    final cur = _player.currentIndex ?? currentQueueIndex;
    final existing = _queue.indexWhere((s) => s.id == song.id);
    if (existing == cur) return; // ya es la que suena

    _busy = true;
    try {
      if (existing >= 0) {
        var target = cur + 1;
        if (existing < target) target -= 1;
        if (existing == target) return; // ya está justo después
        final item = _queue.removeAt(existing);
        _queue.insert(target, item);
        notifyListeners();
        await _player.moveAudioSource(existing, target);
      } else {
        _queue.insert(cur + 1, song);
        if (shuffle) _original.add(song);
        notifyListeners();
        await _player.insertAudioSource(cur + 1, _source(song));
      }
      _saveQueue();
    } catch (e) {
      debugPrint('Error al reproducir a continuación: $e');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Limpia la cola cuando una canción se borró del dispositivo.
  Future<void> handleDeleted(int songId) async {
    await _engine.cancel();
    _original.removeWhere((s) => s.id == songId);

    final index = _queue.indexWhere((s) => s.id == songId);
    if (index < 0) return;

    // Era lo único que había en la cola
    if (_queue.length == 1) {
      _loadId++;
      _loading = false;
      try {
        await _player.stop();
      } catch (e) {
        debugPrint('Error al detener: $e');
      }
      _queue = [];
      _original = [];
      current = null;
      notifyListeners();
      _saveQueue();
      return;
    }
    // Si es la que suena, pasa primero a otra
    if (index == _player.currentIndex) {
      final target = index < _queue.length - 1 ? index + 1 : index - 1;
      try {
        await _player.seek(Duration.zero, index: target);
      } catch (e) {
        debugPrint('Error al saltar de canción: $e');
      }
    }
    await removeFromQueue(index);
  }

  /// Reemplaza datos de canciones ya cargadas (por ejemplo, tras editar
  /// sus etiquetas) para que la cola y el mini reproductor se actualicen.
  void updateSongs(Iterable<SongModel> fresh) {
    final byId = {for (final s in fresh) s.id: s};
    if (byId.isEmpty) return;

    for (var i = 0; i < _queue.length; i++) {
      final s = byId[_queue[i].id];
      if (s != null) _queue[i] = s;
    }
    for (var i = 0; i < _original.length; i++) {
      final s = byId[_original[i].id];
      if (s != null) _original[i] = s;
    }
    final c = current;
    if (c != null && byId.containsKey(c.id)) current = byId[c.id];
    notifyListeners();
  }

  @override
  void dispose() {
    if (_statsDirty) {
      unawaited(_collections?.flushStats());
    }
    _settings.removeListener(_onSettingsChanged);
    _ticker?.cancel();
    _sleepTimer?.cancel();
    _engine.dispose();
    _player.dispose();
    super.dispose();
  }
}