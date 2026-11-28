import 'package:material_ui/material_ui.dart' show
    BuildContext,
    Colors,
    Column,
    Divider,
    Icon,
    IconData,
    Icons,
    ListTile,
    MainAxisSize,
    Navigator,
    StatelessWidget,
    Text,
    TextStyle,
    ThemeMode,
    Widget,
    FontWeight,
    showModalBottomSheet;
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/aero.dart';
import '../../core/theme/theme_contoller.dart';

Future<void> showThemeSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (_) => const GlassSheetFrame(child: _ThemeOptions()),
  );
}

class _ThemeOptions extends StatelessWidget {
  const _ThemeOptions();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ThemeController>();
    final c = context.aero;

    Widget option(String title, String subtitle, IconData icon, ThemeMode mode) {
      final selected = controller.mode == mode;
      return ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: Icon(
          selected ? Icons.check_circle : Icons.circle_outlined,
          color: selected ? c.primary : c.textSecondary,
        ),
        onTap: () {
          controller.setMode(mode);
          Navigator.of(context).pop();
        },
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const ListTile(
          title: Text(
            'Apariencia',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        const Divider(height: 1),
        option(
          'Claro',
          'Fondo aqua y verde claro',
          Icons.light_mode_outlined,
          ThemeMode.light,
        ),
        option(
          'Oscuro',
          'Fondo azul marino y turquesa',
          Icons.dark_mode_outlined,
          ThemeMode.dark,
        ),
      ],
    );
  }
}