import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../audio/audio_settings.dart';

/// Crossfade real: mientras la canción actual llega al final, un reproductor
/// auxiliar sigue tocando esa cola y el principal ya empezó la siguiente.
class CrossfadeEngine {
  /// Tiempo que tarda el auxiliar en empezar a sonar, en milisegundos.
  /// Si al empezar la mezcla se oye un eco o un pequeño salto, prueba con
  /// valores entre 0 y 120.
  static const int _ghostLatencyMs = 40;

  final AudioPlayer main;
  final AudioSettings settings;
  final SongModel? Function() currentSong;
  final AudioSource Function(SongModel) buildSource;
  final bool Function() canAdvance;

  CrossfadeEngine({
    required this.main,
    required this.settings,
    required this.currentSong,
    required this.buildSource,
    required this.canAdvance,
  }) {
    settings.addListener(_onSettingsChanged);
  }

  // El auxiliar se crea solo cuando hace falta
  final AndroidEqualizer _ghostEq = AndroidEqualizer();
  final AndroidLoudnessEnhancer _ghostLoudness = AndroidLoudnessEnhancer();
  AudioPlayer? _ghostPlayer;
  AudioPlayer get _ghost => _ghostPlayer ??= AudioPlayer(
        handleInterruptions: false,
        handleAudioSessionActivation: false,
        audioPipeline: AudioPipeline(
          androidAudioEffects: [_ghostEq, _ghostLoudness],
        ),
      );

  int? _preparedSongId;
  int _preparedFadeMs = 0;
  bool _preparing = false;
  bool _active = false;
  int _runId = 0; // se incrementa para invalidar lo que esté en curso
  Timer? _triggerTimer;
  Timer? _rampTimer;

  /// Verdadero mientras dura la mezcla.
  bool get active => _active;

  void _onSettingsChanged() {
    if (_ghostPlayer != null &&
        (_preparing || _preparedSongId != null || _active)) {
      unawaited(_mirrorAudioEffects());
    }
  }

  /// Se llama con cada actualización de posición del reproductor principal.
  void onPosition(Duration position) {
    if (_active || _preparing) return;

    final fadeMs = settings.crossfadeSeconds * 1000;
    final song = currentSong();
    final total = main.duration;
    if (fadeMs == 0 || song == null || total == null) return;
    if (!main.playing || !canAdvance()) return;
    // La canción tiene que ser lo bastante larga
    if (total.inMilliseconds < fadeMs * 2 + 8000) return;

    final remaining = total.inMilliseconds - position.inMilliseconds;

    // 1) Prepara el auxiliar con el final de esta canción
    if (_preparedSongId != song.id || _preparedFadeMs != fadeMs) {
      if (remaining <= fadeMs + 6000 && remaining > fadeMs + 800) {
        _prepare(song, total, fadeMs);
      }
      return;
    }

    // 2) Programa el inicio de la mezcla con precisión (compensando velocidad)
    if (_triggerTimer == null && remaining <= fadeMs + 1000) {
      final speed = settings.speed > 0 ? settings.speed : 1.0;
      final rawDelay = remaining - fadeMs - _ghostLatencyMs;
      final delay = math.max(0, (rawDelay / speed).round());
      _triggerTimer = Timer(Duration(milliseconds: delay), () {
        _triggerTimer = null;
        _start(total, fadeMs);
      });
    }
  }

  Future<void> _prepare(SongModel song, Duration total, int fadeMs) async {
    _preparing = true;
    final run = _runId;
    try {
      final ghost = _ghost;
      await ghost.setVolume(0);
      await ghost.setAudioSource(
        buildSource(song),
        initialPosition: Duration(milliseconds: total.inMilliseconds - fadeMs),
        preload: true,
      );
      await _mirrorAudioEffects();
      if (run != _runId) return;
      _preparedSongId = song.id;
      _preparedFadeMs = fadeMs;
    } catch (e) {
      debugPrint('Crossfade: no se pudo preparar el auxiliar: $e');
      _preparedSongId = null;
    } finally {
      if (run == _runId) _preparing = false;
    }
  }

  Future<void> _start(Duration total, int fadeMs) async {
    if (_active || !main.playing || !canAdvance()) return;
    final song = currentSong();
    if (song == null || song.id != _preparedSongId) return;

    _active = true;
    final run = ++_runId;
    try {
      final ghost = _ghost;

      // Si el temporizador llegó tarde, alinea el auxiliar con lo que suena
      final startMs = total.inMilliseconds - fadeMs;
      final lateMs = main.position.inMilliseconds - startMs;
      if (lateMs > 60) {
        await ghost.seek(
          Duration(
            milliseconds: main.position.inMilliseconds + _ghostLatencyMs,
          ),
        );
        if (run != _runId) return;
      }

      // Traspaso corto (80 ms): la cola pasa del principal al auxiliar
      unawaited(ghost.play());
      for (var i = 1; i <= 4; i++) {
        await Future.delayed(const Duration(milliseconds: 20));
        if (run != _runId) return;
        final t = i / 4;
        await ghost.setVolume(t);
        await main.setVolume(1 - t);
      }

      // El principal salta a la siguiente canción, todavía en silencio
      await main.seekToNext();
      if (run != _runId) return;

      // Mezcla larga: lo que queda de la cola dura hasta que el auxiliar termina
      final speed = settings.speed > 0 ? settings.speed : 1.0;
      final audioTailMs = (total.inMilliseconds - ghost.position.inMilliseconds)
          .clamp(300, fadeMs);
      final realTailMs = math.max(250, (audioTailMs / speed).round());
      await _ramp(run, realTailMs);
    } catch (e) {
      debugPrint('Crossfade: error durante la mezcla: $e');
    } finally {
      if (run == _runId) await _finish();
    }
  }

  /// Sube el volumen del principal y baja el del auxiliar (potencia constante).
  Future<void> _ramp(int run, int durationMs) {
    final done = Completer<void>();
    final clock = Stopwatch()..start();

    _rampTimer?.cancel();
    _rampTimer = Timer.periodic(const Duration(milliseconds: 40), (timer) {
      if (run != _runId) {
        timer.cancel();
        if (!done.isCompleted) done.complete();
        return;
      }

      final t =
          (clock.elapsedMilliseconds / durationMs).clamp(0.0, 1.0).toDouble();
      unawaited(main.setVolume(math.sin(t * math.pi / 2)));
      unawaited(_ghost.setVolume(math.cos(t * math.pi / 2)));

      if (t >= 1.0) {
        timer.cancel();
        if (!done.isCompleted) done.complete();
      }
    });

    return done.future;
  }

  Future<void> _finish() async {
    _rampTimer?.cancel();
    _active = false;
    _preparedSongId = null;
    try {
      await _ghostPlayer?.stop();
    } catch (_) {}
    try {
      await main.setVolume(1);
    } catch (_) {}
  }

  /// Copia ecualizador, realce de volumen, velocidad y tono al auxiliar.
  Future<void> _mirrorAudioEffects() async {
    final ghost = _ghostPlayer;
    if (ghost == null) return;

    try {
      await ghost.setSpeed(settings.speed);
      await ghost.setPitch(settings.pitch);
    } catch (e) {
      debugPrint('Crossfade: no se pudo copiar velocidad/tono: $e');
    }

    if (defaultTargetPlatform != TargetPlatform.android) return;

    try {
      final active = settings.loudnessGain > 0.05;
      await _ghostLoudness.setTargetGain(settings.loudnessGain);
      await _ghostLoudness.setEnabled(active);
    } catch (e) {
      debugPrint('Crossfade: no se pudo copiar Loudness Enhancer: $e');
    }

    try {
      final params = await _ghostEq.parameters;
      final gains = settings.currentGains();
      if (settings.eqEnabled &&
          gains != null &&
          gains.length == params.bands.length) {
        for (var i = 0; i < gains.length; i++) {
          await params.bands[i].setGain(
            gains[i].clamp(params.minDecibels, params.maxDecibels).toDouble(),
          );
        }
        await _ghostEq.setEnabled(true);
      } else {
        await _ghostEq.setEnabled(false);
      }
    } catch (e) {
      debugPrint('Crossfade: no se pudo copiar el ecualizador: $e');
    }
  }

  /// Corta cualquier mezcla en curso, descarta lo preparado y deja el volumen en 1.
  Future<void> cancel() async {
    _runId++;
    _triggerTimer?.cancel();
    _triggerTimer = null;
    _rampTimer?.cancel();
    _preparing = false;
    _preparedSongId = null;

    final wasActive = _active;
    _active = false;
    if (wasActive) {
      try {
        await _ghostPlayer?.stop();
      } catch (_) {}
    }
    try {
      await main.setVolume(1);
    } catch (_) {}
  }

  /// Se llama cuando cambia la canción por otro motivo que la mezcla.
  void reset() {
    if (_active) return;
    _runId++;
    _triggerTimer?.cancel();
    _triggerTimer = null;
    _preparing = false;
    _preparedSongId = null;
  }

  void dispose() {
    settings.removeListener(_onSettingsChanged);
    _triggerTimer?.cancel();
    _rampTimer?.cancel();
    _ghostPlayer?.dispose();
  }
}