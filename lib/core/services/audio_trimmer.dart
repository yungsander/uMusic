import 'package:flutter/services.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../utils/song_utils.dart';

enum TrimOutputKind {
  ringtone,
  notification,
  alarm,
  music,
}

extension TrimOutputKindInfo on TrimOutputKind {
  String get wireValue => switch (this) {
        TrimOutputKind.ringtone => 'ringtone',
        TrimOutputKind.notification => 'notification',
        TrimOutputKind.alarm => 'alarm',
        TrimOutputKind.music => 'music',
      };

  String get label => switch (this) {
        TrimOutputKind.ringtone => 'Tono de llamada',
        TrimOutputKind.notification => 'Notificación',
        TrimOutputKind.alarm => 'Alarma',
        TrimOutputKind.music => 'Clip de música',
      };

  bool get canSetAsDefault => this != TrimOutputKind.music;
}

class TrimmedAudioResult {
  final String uri;
  final String fileName;
  final String folder;

  const TrimmedAudioResult({
    required this.uri,
    required this.fileName,
    required this.folder,
  });
}

class AudioTrimmer {
  static const _channel = MethodChannel('com.example.umusic/media');

  static Future<List<double>> extractWaveform(
    SongModel song, {
    int samples = 96,
  }) async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'extractWaveform',
        {
          'path': song.data,
          'songId': song.id,
          'samples': samples,
        },
      );
      if (raw == null || raw.isEmpty) {
        return List<double>.filled(samples, 0.45);
      }
      return raw.map((e) => (e as num).toDouble()).toList();
    } catch (_) {
      return List<double>.filled(samples, 0.45);
    }
  }

  static Future<TrimmedAudioResult> trim({
    required SongModel song,
    required int startMs,
    required int endMs,
    int fadeInMs = 0,
    int fadeOutMs = 0,
    required String title,
    required TrimOutputKind kind,
  }) async {
    final map = await _channel.invokeMapMethod<String, dynamic>(
      'trimAudio',
      {
        'path': song.data,
        'songId': song.id,
        'startMs': startMs,
        'endMs': endMs,
        'fadeInMs': fadeInMs,
        'fadeOutMs': fadeOutMs,
        'title': title,
        'artist': song.artistName,
        'kind': kind.wireValue,
      },
    );
    if (map == null || map['uri'] == null) {
      throw PlatformException(
        code: 'TRIM_EMPTY',
        message: 'No se pudo generar el archivo recortado',
      );
    }
    return TrimmedAudioResult(
      uri: map['uri'] as String,
      fileName: (map['fileName'] as String?) ?? '$title.m4a',
      folder: (map['folder'] as String?) ?? '',
    );
  }

  static Future<bool> canWriteSettings() async {
    final ok = await _channel.invokeMethod<bool>('canWriteSettings');
    return ok ?? false;
  }

  static Future<void> openWriteSettings() async {
    await _channel.invokeMethod<void>('openWriteSettings');
  }

  static Future<bool> setAsDefaultRingtone({
    required String uri,
    required TrimOutputKind kind,
  }) async {
    final ok = await _channel.invokeMethod<bool>(
      'setRingtone',
      {
        'uri': uri,
        'kind': kind.wireValue,
      },
    );
    return ok ?? false;
  }
}