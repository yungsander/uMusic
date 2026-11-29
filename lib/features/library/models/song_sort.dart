/// Opciones para ordenar la lista de canciones, en el orden del menú.
enum SongSort {
  defaultOrder,
  ascending,
  descending,
  artist,
  album,
  year,
  dateAdded,
  dateModified,
  composer,
}

extension SongSortLabel on SongSort {
  String get label {
    switch (this) {
      case SongSort.defaultOrder:
        return 'Predeterminado';
      case SongSort.ascending:
        return 'Ascendente';
      case SongSort.descending:
        return 'Descendente';
      case SongSort.artist:
        return 'Artista';
      case SongSort.album:
        return 'Álbum';
      case SongSort.year:
        return 'Año';
      case SongSort.dateAdded:
        return 'Fecha agregada';
      case SongSort.dateModified:
        return 'Fecha de modificación';
      case SongSort.composer:
        return 'Compositores';
    }
  }
}