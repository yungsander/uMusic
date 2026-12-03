import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../providers/library_provider.dart';

class CategoryChips extends StatelessWidget {
  const CategoryChips({super.key});

  static const _labels = {
    LibraryTab.songs: 'Canciones',
    LibraryTab.favorites: 'Favoritos',
    LibraryTab.playlists: 'Playlists',
    LibraryTab.albums: 'Álbumes',
    LibraryTab.artists: 'Artistas',
    LibraryTab.genres: 'Géneros',
    LibraryTab.folders: 'Carpetas',
  };

  @override
  Widget build(BuildContext context) {
    final tab = context.select<LibraryProvider, LibraryTab>((p) => p.tab);

    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        children: [
          for (final t in LibraryTab.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _Chip(
                label: _labels[t]!,
                selected: t == tab,
                onTap: () => context.read<LibraryProvider>().setTab(t),
              ),
            ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.aero;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: selected ? c.primary : c.chipFill,
          border: Border.all(color: selected ? c.primary : c.glassBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: selected ? c.onPrimary : c.textPrimary,
          ),
        ),
      ),
    );
  }
}