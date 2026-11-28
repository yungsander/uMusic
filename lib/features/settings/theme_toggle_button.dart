import 'package:flutter/rendering.dart' show RenderBox;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';

class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = context.aero.isDark;

    return IconButton(
      tooltip: isDark ? 'Tema claro' : 'Tema oscuro',
      onPressed: () {
        // El círculo nace en el centro del botón
        final box = context.findRenderObject() as RenderBox;
        final origin = box.localToGlobal(box.size.center(Offset.zero));
        context.read<ThemeController>().toggle(origin);
      },
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        switchInCurve: Curves.easeOutBack,
        transitionBuilder: (child, anim) => RotationTransition(
          turns: Tween<double>(begin: 0.75, end: 1.0).animate(anim),
          child: ScaleTransition(
            scale: anim,
            child: FadeTransition(opacity: anim, child: child),
          ),
        ),
        child: Icon(
          isDark ? Icons.dark_mode : Icons.light_mode,
          key: ValueKey(isDark),
        ),
      ),
    );
  }
}