import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ajustes de audio: crossfade y ecualizador.
class AudioSettings extends ChangeNotifier {
  static const _storageKey = 'umusic_audio_v1';
  static const maxCrossfade = 12;

  final AndroidEqualizer equalizer;

  AudioSettings(this.equalizer);

  int crossfadeSeconds = 0;

  /// true: mezcla real (las canciones se superponen).
  /// false: fundido simple (baja y sube).
  bool crossfadeOverlap = true;

  bool eqEnabled = false;
  List<double> _savedGains = [];

  AndroidEqualizerParameters? _params;
  bool _eqInitializing = false;

  /// El ecualizador de just_audio solo funciona en Android.
  bool get equalizerSupported =>
      defaultTargetPlatform == TargetPlatform.android;

  /// Solo está disponible cuando ya se cargó alguna canción.
  AndroidEqualizerParameters? get equalizerParams => _params;

  /// Ganancia actual de cada banda, o null si el ecualizador aún no existe.
  List<double>? currentGains() => _params?.bands.map((b) => b.gain).toList();

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      crossfadeSeconds =
          ((data['crossfade'] as int?) ?? 0).clamp(0, maxCrossfade).toInt();
      crossfadeOverlap = data['overlap'] as bool? ?? true;
      eqEnabled = data['eqEnabled'] as bool? ?? false;
      _savedGains = ((data['gains'] as List?) ?? [])
          .map((e) => (e as num).toDouble())
          .toList();
    } catch (e) {
      debugPrint('Error al cargar los ajustes de audio: $e');
    }
  }

  Future<void> save() => _save();

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode({
          'crossfade': crossfadeSeconds,
          'overlap': crossfadeOverlap,
          'eqEnabled': eqEnabled,
          'gains': _savedGains,
        }),
      );
    } catch (e) {
      debugPrint('Error al guardar los ajustes de audio: $e');
    }
  }

  // ---------- Crossfade ----------

  void setCrossfade(int seconds, {bool persist = true}) {
    crossfadeSeconds = seconds.clamp(0, maxCrossfade).toInt();
    notifyListeners();
    if (persist) _save();
  }

  void setCrossfadeOverlap(bool value) {
    crossfadeOverlap = value;
    notifyListeners();
    _save();
  }

  // ---------- Ecualizador ----------

  /// Se llama cuando el reproductor ya cargó una canción: recién ahí el
  /// ecualizador existe en el sistema. Aplica lo que se había guardado.
  Future<void> initEqualizer() async {
    if (!equalizerSupported || _params != null || _eqInitializing) return;
    _eqInitializing = true;
    try {
      final params = await equalizer.parameters;
      if (_savedGains.length == params.bands.length) {
        for (var i = 0; i < params.bands.length; i++) {
          final gain = _savedGains[i]
              .clamp(params.minDecibels, params.maxDecibels)
              .toDouble();
          await params.bands[i].setGain(gain);
        }
      }
      await equalizer.setEnabled(eqEnabled);
      _params = params;
      notifyListeners();
    } catch (e) {
      debugPrint('Error al iniciar el ecualizador: $e');
    } finally {
      _eqInitializing = false;
    }
  }

  Future<void> setEqEnabled(bool value) async {
    eqEnabled = value;
    notifyListeners();
    try {
      await equalizer.setEnabled(value);
    } catch (e) {
      debugPrint('Error al cambiar el ecualizador: $e');
    }
    await _save();
  }

  /// Guarda la ganancia actual de cada banda.
  Future<void> saveGains() async {
    final params = _params;
    if (params != null) {
      _savedGains = params.bands.map((b) => b.gain).toList();
    }
    await _save();
  }

  /// Aplica un ajuste rápido. [shape] se reparte entre las bandas del equipo.
  Future<void> applyPreset(List<double> shape) async {
    final params = _params;
    if (params == null) return;

    final n = params.bands.length;
    for (var i = 0; i < n; i++) {
      final t = n == 1 ? 0.0 : i / (n - 1);
      final pos = t * (shape.length - 1);
      final lo = pos.floor();
      final hi = math.min(lo + 1, shape.length - 1);
      final value = shape[lo] + (shape[hi] - shape[lo]) * (pos - lo);
      await params.bands[i].setGain(
        value.clamp(params.minDecibels, params.maxDecibels).toDouble(),
      );
    }

    if (!eqEnabled) await setEqEnabled(true);
    await saveGains();
    notifyListeners();
  }
}