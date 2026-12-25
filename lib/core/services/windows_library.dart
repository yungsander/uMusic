// lib/core/services/windows_library.dart
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:on_audio_query/on_audio_query.dart';

/// Biblioteca para Windows: recorre una carpeta y arma los mismos SongModel
/// que entrega on_audio_query en Android, así el resto de la app no cambia.
class WindowsLibrary {
  static const _extensions = {'mp3', 'm4a', 'flac', 'ogg', 'opus', 'wav'};

  static String get defaultFolder =>
      '${Platform.environment['USERPROFILE']}\\Music';

  static Future<List<SongModel>> scan([String? folder]) async {
    final root = folder ?? defaultFolder;
    // En otro isolate para que la ventana no se congele mientras escanea.
    final maps = await Isolate.run(() => _scanSync(root));
    return maps.map(SongModel.new).toList();
  }

  /// Carátula incrustada en el archivo, o null si no trae.
  static Future<Uint8List?> embeddedArtwork(String path) => Isolate.run(() {
        try {
          final pictures =
              readMetadata(File(path), getImage: true).pictures;
          return pictures.isEmpty ? null : pictures.first.bytes;
        } catch (_) {
          return null;
        }
      });

  static List<Map<String, Object?>> _scanSync(String root) {
    final result = <Map<String, Object?>>[];
    final pending = <Directory>[Directory(root)];

    while (pending.isNotEmpty) {
      final List<FileSystemEntity> entries;
      try {
        entries = pending.removeLast().listSync(followLinks: false);
      } on FileSystemException {
        continue; // carpeta inexistente o sin permiso
      }

      for (final entry in entries) {
        if (entry is Directory) {
          pending.add(entry);
        } else if (entry is File) {
          final ext = entry.path.split('.').last.toLowerCase();
          if (_extensions.contains(ext)) result.add(_read(entry, ext));
        }
      }
    }

    result.sort((a, b) => (a['title'] as String)
        .toLowerCase()
        .compareTo((b['title'] as String).toLowerCase()));
    return result;
  }

  static Map<String, Object?> _read(File file, String ext) {
    final fileName = file.path.split(Platform.pathSeparator).last;
    final baseName = fileName.substring(0, fileName.length - ext.length - 1);

    AudioMetadata? meta;
    try {
      meta = readMetadata(file, getImage: false);
    } catch (_) {
      // Etiquetas dañadas: se muestra con el nombre del archivo.
    }

    var size = 0;
    var modified = 0;
    try {
      final stat = file.statSync();
      size = stat.size;
      modified = stat.modified.millisecondsSinceEpoch ~/ 1000;
    } catch (_) {}

    final title = meta?.title?.trim();

    return {
      '_id': _stableId(file.path),
      '_data': file.path,
      '_uri': null, // el reproductor usa Uri.file(data)
      '_display_name': fileName,
      '_display_name_wo_ext': baseName,
      '_size': size,
      'file_extension': ext,
      'title': (title == null || title.isEmpty) ? baseName : title,
      'artist': meta?.artist,
      'album': meta?.album,
      'album_id': null,
      'genre': (meta?.genres.isEmpty ?? true) ? null : meta!.genres.first,
      'duration': meta?.duration?.inMilliseconds,
      'track': meta?.trackNumber,
      'year': meta?.year?.year,
      'date_added': modified,
      'date_modified': modified,
      'is_music': true,
    };
  }

  /// Mismo archivo, mismo id entre sesiones (favoritos y listas se conservan).
  static int _stableId(String path) {
    var hash = 0x811c9dc5; // FNV-1a
    for (final unit in path.toLowerCase().codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xFFFFFFFF;
    }
    return hash & 0x7FFFFFFF;
  }
}
