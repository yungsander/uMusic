import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/aero.dart';
import '../library/providers/library_provider.dart';

class FolderFilterScreen extends StatelessWidget {
  const FolderFilterScreen({super.key});

  static bool _isNoiseFolder(FolderEntry f) {
    final lower = '${f.name} ${f.displayPath}'.toLowerCase();
    const keywords = [
      'whatsapp',
      'telegram',
      'recording',
      'grabacion',
      'voice',
      'call',
      'ringtone',
      'alarm',
      'notification',
      'discord',
      'messenger',
    ];
    return keywords.any(lower.contains);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final lib = context.watch<LibraryProvider>();
    final folders = lib.allFolders;
    final activeCount = folders.where((f) => f.isIncluded).length;

    return AeroScaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text(
          'Carpetas de música',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        actions: [
          if (folders.any((f) => !f.isIncluded))
            TextButton(
              onPressed: () => lib.setExcludedFolders({}),
              child: const Text('Mostrar todas'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 32),
        children: [
          GlassTile(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$activeCount de ${folders.length} carpetas visibles',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Las carpetas desactivadas se ocultan de toda la biblioteca.',
                  style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                ),
                if (folders.any(_isNoiseFolder)) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final nextExcluded = folders
                            .where((f) => !f.isIncluded || _isNoiseFolder(f))
                            .map((f) => f.path)
                            .toSet();
                        lib.setExcludedFolders(nextExcluded);
                      },
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                      label: const Text(
                        'Ocultar WhatsApp, Telegram y grabaciones',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final folder in folders) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassTile(
                onTap: () => lib.toggleFolder(folder.path),
                child: Row(
                  children: [
                    Icon(
                      folder.isIncluded
                          ? Icons.folder_rounded
                          : Icons.folder_off_outlined,
                      color: folder.isIncluded ? c.primary : c.textSecondary,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            folder.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${folder.songCount} ${folder.songCount == 1 ? 'pista' : 'pistas'} · ${folder.displayPath}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: folder.isIncluded,
                      activeThumbColor: c.primary,
                      onChanged: (_) => lib.toggleFolder(folder.path),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}