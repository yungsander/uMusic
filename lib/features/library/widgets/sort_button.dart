import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../models/song_sort.dart';
import '../providers/library_provider.dart';

class SortButton extends StatelessWidget {
  const SortButton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final current = context.select<LibraryProvider, SongSort>((p) => p.sort);

    return PopupMenuButton<SongSort>(
      tooltip: 'Ordenar por',
      icon: const Icon(Icons.sort),
      offset: const Offset(0, 48),
      elevation: 8,
      color: c.isDark ? const Color(0xFF0E2A44) : const Color(0xFFF4FBFD),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.border),
      ),
      onSelected: context.read<LibraryProvider>().setSort,
      itemBuilder: (_) => [
        for (final option in SongSort.values)
          PopupMenuItem<SongSort>(
            value: option,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    option.label,
                    style: TextStyle(
                      color: option == current ? c.primary : c.textPrimary,
                      fontWeight:
                          option == current ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                if (option == current)
                  Icon(Icons.check, size: 18, color: c.primary),
              ],
            ),
          ),
      ],
    );
  }
}