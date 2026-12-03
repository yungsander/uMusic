import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/aero.dart';
import '../library/providers/library_provider.dart';
import 'folder_filter_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final lib = context.watch<LibraryProvider>();
    final folders = lib.allFolders;
    final visibleFolders = folders.where((f) => f.isIncluded).length;
    final hiddenSongs = lib.totalDetectedSongs - lib.songs.length;

    return AeroScaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text(
          'Ajustes',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 32),
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 8),
            child: Text(
              'BIBLIOTECA',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
                color: c.textSecondary,
              ),
            ),
          ),
          GlassTile(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const FolderFilterScreen(),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.folder_special_rounded, color: c.primary),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Carpetas de música',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$visibleFolders de ${folders.length} carpetas activas'
                        '${hiddenSongs > 0 ? ' ($hiddenSongs audios ocultos)' : ''}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: c.textSecondary),
              ],
            ),
          ),
          const SizedBox(height: 10),
          GlassTile(
            onTap: () => lib.setIgnoreShortAudio(!lib.ignoreShortAudio),
            child: Row(
              children: [
                Icon(Icons.timer_off_outlined, color: c.primary),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ocultar audios cortos',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Ignora pistas de 30 segundos o menos (tonos o notas de voz)',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: lib.ignoreShortAudio,
                  activeThumbColor: c.primary,
                  onChanged: lib.setIgnoreShortAudio,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}