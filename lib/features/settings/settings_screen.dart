import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';
import '../../widgets/aero.dart';
import '../audio/audio_settings_screen.dart';
import '../library/providers/library_provider.dart';
import 'about_screen.dart' show AeroScrollBehavior;
import 'folder_filter_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Widget _sectionLabel(AeroColors c, String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
          color: c.textSecondary,
        ),
      ),
    );
  }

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
      body: ScrollConfiguration(
        behavior: const AeroScrollBehavior(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 32),
          children: [
            _sectionLabel(c, 'APARIENCIA'),
            const _ThemeTile(),
            const SizedBox(height: 10),
            const _DynamicColorsTile(),
            const SizedBox(height: 20),
            _sectionLabel(c, 'AUDIO'),
            GlassTile(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const AudioSettingsScreen(),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.graphic_eq, color: c.primary),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Audio y ecualizador',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Bandas de frecuencia, presets y crossfade',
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
            const SizedBox(height: 20),
            _sectionLabel(c, 'BIBLIOTECA'),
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
      ),
    );
  }
}

class _ThemeTile extends StatefulWidget {
  const _ThemeTile();

  @override
  State<_ThemeTile> createState() => _ThemeTileState();
}

class _ThemeTileState extends State<_ThemeTile> {
  final GlobalKey _switchKey = GlobalKey();
  bool _isDark = false;
  bool _switching = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_switching) {
      _isDark = context.aero.isDark;
    }
  }

  Future<void> _toggle() async {
    if (_switching) return;
    _switching = true;

    // 1) Mueve primero el interruptor con su animación normal
    setState(() => _isDark = !_isDark);
    await Future.delayed(const Duration(milliseconds: 190));
    if (!mounted) return;

    // 2) Lanza la onda circular desde el centro del interruptor
    final box = _switchKey.currentContext?.findRenderObject() as RenderBox?;
    final origin = box != null
        ? box.localToGlobal(box.size.center(Offset.zero))
        : MediaQuery.sizeOf(context).center(Offset.zero);

    await context.read<ThemeController>().toggle(origin);
    if (mounted) {
      setState(() {
        _switching = false;
        _isDark = context.aero.isDark;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;

    return GlassTile(
      onTap: _toggle,
      child: Row(
        children: [
          Icon(
            _isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            color: c.primary,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tema oscuro',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _isDark
                      ? 'Activado · Frutiger Aero oscuro'
                      : 'Desactivado · Frutiger Aero claro',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            key: _switchKey,
            value: _isDark,
            activeThumbColor: c.primary,
            onChanged: (_) => _toggle(),
          ),
        ],
      ),
    );
  }
}

class _DynamicColorsTile extends StatelessWidget {
  const _DynamicColorsTile();

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final theme = context.watch<ThemeController>();
    final enabled = theme.dynamicColors;

    return GlassTile(
      onTap: () => theme.setDynamicColors(!enabled),
      child: Row(
        children: [
          Icon(
            Icons.palette_outlined,
            color: c.primary,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Colores dinámicos',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  enabled
                      ? 'Activado · Adapta la interfaz a la carátula'
                      : 'Desactivado · Paleta Frutiger Aero clásica',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: enabled,
            activeThumbColor: c.primary,
            onChanged: theme.setDynamicColors,
          ),
        ],
      ),
    );
  }
}