import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Offset, ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

class ThemeController extends ChangeNotifier {
  static const _key = 'umusic_theme_mode_v1';
  static const _dynamicKey = 'umusic_dynamic_colors_v1';

  ThemeMode mode = ThemeMode.light;
  bool dynamicColors = true;

  /// Función registrada por ThemeRevealHost para animar el cambio.
  Future<void> Function(Offset origin, VoidCallback apply)? _reveal;

  void attachReveal(Future<void> Function(Offset origin, VoidCallback apply) fn) {
    _reveal = fn;
  }

  void detachReveal() => _reveal = null;

  /// Se llama antes de abrir la app, para no mostrar un destello del otro tema.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      mode = prefs.getString(_key) == 'dark' ? ThemeMode.dark : ThemeMode.light;
      dynamicColors = prefs.getBool(_dynamicKey) ?? true;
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

  Future<void> setDynamicColors(bool value) async {
    if (value == dynamicColors) return;
    dynamicColors = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_dynamicKey, value);
    } catch (e) {
      debugPrint('Error al guardar colores dinámicos: $e');
    }
  }

  /// Alterna entre claro y oscuro con la animación circular desde [origin].
  Future<void> toggle(Offset origin) async {
    final next = mode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    final reveal = _reveal;
    if (reveal == null) {
      await setMode(next);
      return;
    }
    await reveal(origin, () {
      setMode(next);
    });
  }
}