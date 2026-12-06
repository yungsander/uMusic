import 'dart:io';
import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';

/// Valores actuales de las etiquetas de una canción.
class TagValues {
  final String title;
  final String artist;
  final String album;
  final int? year;

  const TagValues({
    required this.title,
    required this.artist,
    required this.album,
    this.year,
  });
}

/// Lee y escribe las etiquetas (título, artista, portada...) del archivo.
class TagEditor {
  static const _channel = MethodChannel('com.example.umusic/media');

  /// Formatos en los que la librería puede escribir etiquetas.
  static const _writable = {'mp3', 'm4a', 'mp4', 'flac', 'ape'};

  static String _extension(SongModel song) {
    final path = song.data;
    final dot = path.lastIndexOf('.');
    return dot < 0 ? '' : path.substring(dot + 1).toLowerCase();
  }

  static bool canEdit(SongModel song) => _writable.contains(_extension(song));

  static String formatLabel(SongModel song) {
    final ext = _extension(song);
    return ext.isEmpty ? 'de este formato' : '.$ext';
  }

  /// Android 11+ exige el permiso especial de "acceso a todos los archivos".
  static Future<bool> ensureAccess() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    if (await Permission.manageExternalStorage.isGranted) return true;
    final status = await Permission.manageExternalStorage.request();
    return status.isGranted;
  }

  /// Lee las etiquetas actuales; si falla, usa lo que ya conoce la biblioteca.
  static Future<TagValues> read(SongModel song) async {
    String clean(String? v) => (v == null || v == '<unknown>') ? '' : v;

    var title = song.title;
    var artist = clean(song.artist);
    var album = clean(song.album);
    int? year;

    try {
      final meta = await Future.sync(
        () => readMetadata(File(song.data), getImage: false),
      );
      final t = meta.title;
      final a = meta.artist;
      final al = meta.album;
      if (t != null && t.isNotEmpty) title = t;
      if (a != null && a.isNotEmpty) artist = a;
      if (al != null && al.isNotEmpty) album = al;
      year = meta.year?.year;
    } catch (e) {
      debugPrint('No se pudieron leer las etiquetas: $e');
    }

    return TagValues(title: title, artist: artist, album: album, year: year);
  }

  static Future<void> save(
    SongModel song, {
    required String title,
    required String artist,
    required String album,
    int? year,
    Uint8List? cover,
  }) async {
    final file = File(song.data);
    if (!await file.exists()) {
      throw FileSystemException('El archivo no existe', song.data);
    }

    try {
      await Future.sync(
        () => updateMetadata(file, (metadata) {
          metadata.setTitle(title);
          metadata.setArtist(artist);
          metadata.setAlbum(album);
          if (year != null) metadata.setYear(DateTime(year));
          if (cover != null && cover.isNotEmpty) {
            metadata.setPictures([
              Picture(cover, _mimeType(cover), PictureType.coverFront),
            ]);
          }
        }),
      );
    } on FileSystemException catch (e) {
      throw Exception(
        'Sin permiso de escritura en ${song.data} (${e.osError?.message ?? e.message})',
      );
    }

    await _scan(song.data);
  }

  static String _mimeType(Uint8List bytes) {
    final isJpeg = bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    return isJpeg ? 'image/jpeg' : 'image/png';
  }

  static Future<void> _scan(String path) async {
    try {
      await _channel
          .invokeMethod<bool>('scanFile', {'path': path})
          .timeout(const Duration(seconds: 4), onTimeout: () => false);
    } on PlatformException catch (e) {
      debugPrint('No se pudo actualizar la biblioteca de Android: $e');
    } on MissingPluginException {
      // Sin canal nativo (por ejemplo, en otra plataforma)
    }
  }
}