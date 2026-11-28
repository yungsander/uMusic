import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

class ThemeController extends ChangeNotifier {
  static const _key = 'umusic_theme_mode_v1';

  ThemeMode mode = ThemeMode.light;

  /// Se llama antes de abrir la app, para no mostrar un destello del otro tema.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      mode = prefs.getString(_key) == 'dark' ? ThemeMode.dark : ThemeMode.light;
    } catch (e) {
      debugPrint('Error al cargar el tema: $e');
    }
  }

  Future<void> setMode(ThemeMode newMode) async {
    if (newMode == mode) return;
    mode = newMode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        newMode == ThemeMode.dark ? 'dark' : 'light',
      );
    } catch (e) {
      debugPrint('Error al guardar el tema: $e');
    }
  }
}