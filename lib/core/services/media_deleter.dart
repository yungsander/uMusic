import 'package:flutter/services.dart';

/// Pide al sistema Android que borre un audio del dispositivo.
class MediaDeleter {
  static const _channel = MethodChannel('com.example.umusic/media');

  /// Devuelve true solo si el usuario aprobó y el archivo se borró.
  static Future<bool> deleteAudio(int id) async {
    try {
      final ok = await _channel.invokeMethod<bool>('deleteAudio', {'id': id});
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}