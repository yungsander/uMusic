import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';
import '../audio/audio_settings_screen.dart';
import '../library/providers/library_provider.dart';
import 'settings_screen.dart';

enum _Option { theme, audio, settings, refresh, about }

class OptionsMenuButton extends StatelessWidget {
  const OptionsMenuButton({super.key});

  Future<void> _onSelected(BuildContext context, _Option option) async {
    switch (option) {
      case _Option.theme:
        // El círculo nace en el centro del botón del menú
        final box = context.findRenderObject() as RenderBox;
        final origin = box.localToGlobal(box.size.center(Offset.zero));
        final controller = context.read<ThemeController>();
        // Espera a que termine de cerrarse el menú para no salir en la captura
        await Future.delayed(const Duration(milliseconds: 450));
        // Un cuadro más, para asegurarse de que el menú ya no esté en pantalla
        await WidgetsBinding.instance.endOfFrame;
        controller.toggle(origin);
      case _Option.audio:
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AudioSettingsScreen()),
        );
      case _Option.settings:
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SettingsScreen()),
        );
      case _Option.refresh:
        final lib = context.read<LibraryProvider>();
        await lib.load();
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Biblioteca actualizada · ${lib.songs.length} canciones',
              ),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
      case _Option.about:
        showAboutDialog(
          context: context,
          applicationName: 'uMusic',
          applicationVersion: '1.0.0',
          applicationLegalese: 'Reproductor de música local',
        );
    }
  }

  Widget _item(AeroColors c, IconData icon, String label) {
    return Row(
      children: [
        Icon(icon, size: 20, color: c.textSecondary),
        const SizedBox(width: 12),
        Text(label, style: TextStyle(color: c.textPrimary)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;

    return PopupMenuButton<_Option>(
      tooltip: 'Opciones',
      icon: const Icon(Icons.more_horiz),
      offset: const Offset(0, 48),
      elevation: 8,
      color: c.isDark ? const Color(0xFF0E2A44) : const Color(0xFFF4FBFD),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.border),
      ),
      onSelected: (option) => _onSelected(context, option),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: _Option.theme,
          child: _item(
            c,
            c.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            c.isDark ? 'Tema claro' : 'Tema oscuro',
          ),
        ),
        PopupMenuItem(
          value: _Option.audio,
          child: _item(c, Icons.graphic_eq, 'Audio'),
        ),
        PopupMenuItem(
          value: _Option.settings,
          child: _item(c, Icons.settings_outlined, 'Ajustes'),
        ),
        PopupMenuItem(
          value: _Option.refresh,
          child: _item(c, Icons.refresh, 'Actualizar biblioteca'),
        ),
        PopupMenuItem(
          value: _Option.about,
          child: _item(c, Icons.info_outline, 'Acerca de uMusic'),
        ),
      ],
    );
  }
}