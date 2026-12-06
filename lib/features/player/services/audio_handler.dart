import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

/// Contrato para delegar los controles externos (notificación, pantalla de
/// bloqueo, Bluetooth) hacia PlayerProvider sin importaciones circulares.
abstract class ExternalPlaybackDelegate {
  Future<void> handleExternalPlay();
  Future<void> handleExternalPause();
  Future<void> handleExternalSeek(Duration position);
  Future<void> handleExternalNext();
  Future<void> handleExternalPrevious();
}

/// Conecta just_audio con la notificación y la pantalla de bloqueo.
class UMusicAudioHandler extends BaseAudioHandler with SeekHandler {
  /// Efectos de audio de Android conectados al reproductor mediante el pipeline.
  final AndroidEqualizer equalizer = AndroidEqualizer();
  final AndroidLoudnessEnhancer loudnessEnhancer = AndroidLoudnessEnhancer();

  late final AudioPlayer player = AudioPlayer(
    audioPipeline: AudioPipeline(
      androidAudioEffects: [equalizer, loudnessEnhancer],
    ),
  );

  ExternalPlaybackDelegate? _delegate;

  UMusicAudioHandler() {
    player.playbackEventStream.listen((event) {
      playbackState.add(_transform(event));
    });

    // La notificación muestra los datos de la canción actual
    player.sequenceStateStream.listen((state) {
      final tag = state.currentSource?.tag;
      if (tag is MediaItem) mediaItem.add(tag);
    });
  }

  /// Vincula PlayerProvider una vez inicializado en main.dart.
  void bindDelegate(ExternalPlaybackDelegate delegate) {
    _delegate = delegate;
  }

  PlaybackState _transform(PlaybackEvent event) {
    return PlaybackState(
      // Botones de la notificación: sin "detener"
      controls: [
        MediaControl.skipToPrevious,
        if (player.playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[player.processingState]!,
      playing: player.playing,
      updatePosition: player.position,
      bufferedPosition: player.bufferedPosition,
      speed: player.speed,
      queueIndex: event.currentIndex,
    );
  }

  @override
  Future<void> play() =>
      _delegate != null ? _delegate!.handleExternalPlay() : player.play();

  @override
  Future<void> pause() =>
      _delegate != null ? _delegate!.handleExternalPause() : player.pause();

  @override
  Future<void> seek(Duration position) => _delegate != null
      ? _delegate!.handleExternalSeek(position)
      : player.seek(position);

  @override
  Future<void> skipToNext() => _delegate != null
      ? _delegate!.handleExternalNext()
      : player.seekToNext();

  @override
  Future<void> skipToPrevious() => _delegate != null
      ? _delegate!.handleExternalPrevious()
      : player.seekToPrevious();

  @override
  Future<void> stop() async {
    // Ya no hay botón de detener. Si el sistema lo pide (por ejemplo al
    // descartar la notificación), delega a pausa para cancelar crossfade/fades.
    await pause();
  }
}