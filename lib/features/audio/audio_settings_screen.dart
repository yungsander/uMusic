import 'package:just_audio/just_audio.dart' show AndroidEqualizerBand;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/aero.dart';
import 'audio_settings.dart';

const Map<String, List<double>> _presets = {
  'Plano': [0, 0, 0, 0, 0],
  'Graves': [6, 4, 0, 0, 0],
  'Agudos': [0, 0, 0, 4, 6],
  'Voz': [-2, 0, 4, 3, -1],
  'Rock': [5, 3, -2, 3, 5],
};

const List<double> _speedPresets = [0.75, 1.0, 1.25, 1.5];
const List<double> _pitchPresets = [0.85, 1.0, 1.15];

class AudioSettingsScreen extends StatelessWidget {
  const AudioSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AeroScaffold(
      appBar: AppBar(
        title: const Text(
          'Audio',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: const [
          _CrossfadeCard(),
          SizedBox(height: 16),
          _PlaybackEffectsCard(),
          SizedBox(height: 16),
          _EqualizerCard(),
        ],
      ),
    );
  }
}

SliderThemeData _sliderTheme(BuildContext context, AeroColors c) {
  return SliderTheme.of(context).copyWith(
    trackHeight: 4,
    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
    overlayShape: SliderComponentShape.noOverlay,
    activeTrackColor: c.primary,
    inactiveTrackColor: c.border,
    thumbColor: c.primary,
  );
}

// ---------- Crossfade ----------

class _CrossfadeCard extends StatelessWidget {
  const _CrossfadeCard();

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final settings = context.watch<AudioSettings>();
    final seconds = settings.crossfadeSeconds;
    final overlap = settings.crossfadeOverlap;

    return GlassCard(
      blur: false,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.swap_horiz, color: c.textSecondary),
              const SizedBox(width: 10),
              Text(
                'Crossfade',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                seconds == 0 ? 'Desactivado' : '$seconds s',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: seconds == 0 ? c.textSecondary : c.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            overlap
                ? 'La canción siguiente empieza mientras termina la actual.'
                : 'Al final de cada canción el volumen baja, y la siguiente entra subiendo.',
            style: TextStyle(fontSize: 13, color: c.textSecondary),
          ),
          SliderTheme(
            data: _sliderTheme(context, c),
            child: Slider(
              value: seconds.toDouble(),
              min: 0,
              max: AudioSettings.maxCrossfade.toDouble(),
              divisions: AudioSettings.maxCrossfade,
              onChanged: (v) => settings.setCrossfade(v.round(), persist: false),
              onChangeEnd: (_) => settings.save(),
            ),
          ),
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Superponer canciones',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Experimental. Si notas cortes o ruidos, desactívalo para usar el fundido simple.',
                      style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              Switch(
                value: overlap,
                onChanged: settings.setCrossfadeOverlap,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------- Velocidad, tono y Loudness Enhancer ----------

class _PlaybackEffectsCard extends StatelessWidget {
  const _PlaybackEffectsCard();

  String _formatFactor(double value) {
    final oneDecimal = (value * 100).round() % 10 == 0;
    return '${value.toStringAsFixed(oneDecimal ? 1 : 2)}x';
  }

  String _formatGain(double db) {
    if (db <= 0.05) return 'Desactivado';
    final isWhole = db == db.roundToDouble();
    return '+${db.toStringAsFixed(isWhole ? 0 : 1)} dB';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final settings = context.watch<AudioSettings>();
    final speed = settings.speed;
    final pitch = settings.pitch;
    final loudness = settings.loudnessGain;

    return GlassCard(
      blur: false,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.speed_rounded, color: c.textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Velocidad y tono',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ),
              if (settings.hasCustomPlaybackEffects)
                TextButton(
                  onPressed: settings.resetPlaybackEffects,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: Text(
                    'Restablecer',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.primary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Velocidad
          Row(
            children: [
              Text(
                'Velocidad',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                _formatFactor(speed),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: (speed - 1.0).abs() < 0.01
                      ? c.textSecondary
                      : c.primary,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: _sliderTheme(context, c),
            child: Slider(
              value: speed,
              min: AudioSettings.minSpeed,
              max: AudioSettings.maxSpeed,
              divisions: 30,
              onChanged: (v) => settings.setSpeed(v, persist: false),
              onChangeEnd: (_) => settings.save(),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final preset in _speedPresets)
                _FactorChip(
                  label: _formatFactor(preset),
                  selected: (speed - preset).abs() < 0.01,
                  onTap: () => settings.setSpeed(preset),
                ),
            ],
          ),

          const SizedBox(height: 16),

          // Tono (Pitch)
          Row(
            children: [
              Text(
                'Tono (Pitch)',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                _formatFactor(pitch),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: (pitch - 1.0).abs() < 0.01
                      ? c.textSecondary
                      : c.primary,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: _sliderTheme(context, c),
            child: Slider(
              value: pitch,
              min: AudioSettings.minPitch,
              max: AudioSettings.maxPitch,
              divisions: 30,
              onChanged: (v) => settings.setPitch(v, persist: false),
              onChangeEnd: (_) => settings.save(),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final preset in _pitchPresets)
                _FactorChip(
                  label: _formatFactor(preset),
                  selected: (pitch - preset).abs() < 0.01,
                  onTap: () => settings.setPitch(preset),
                ),
            ],
          ),

          if (settings.loudnessSupported) ...[
            const Divider(height: 28),
            Row(
              children: [
                Icon(Icons.volume_up_rounded, size: 20, color: c.textSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Realce de volumen',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                ),
                Text(
                  _formatGain(loudness),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: loudness > 0.05 ? c.primary : c.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Amplifica pistas grabadas a bajo nivel mediante Loudness Enhancer.',
              style: TextStyle(fontSize: 12.5, color: c.textSecondary),
            ),
            SliderTheme(
              data: _sliderTheme(context, c),
              child: Slider(
                value: loudness,
                min: 0.0,
                max: AudioSettings.maxLoudnessGain,
                divisions: 30,
                onChanged: (v) => settings.setLoudnessGain(v, persist: false),
                onChangeEnd: (_) => settings.save(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FactorChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FactorChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.aero;

    return ActionChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? c.primary : c.textPrimary,
        ),
      ),
      backgroundColor:
          selected ? c.primary.withValues(alpha: 0.16) : c.chipFill,
      side: BorderSide(
        color: selected ? c.primary : c.glassBorder,
      ),
      onPressed: onTap,
    );
  }
}

// ---------- Ecualizador ----------

class _EqualizerCard extends StatelessWidget {
  const _EqualizerCard();

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final settings = context.watch<AudioSettings>();
    final params = settings.equalizerParams;

    return GlassCard(
      blur: false,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.equalizer, color: c.textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Ecualizador',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ),
              if (settings.equalizerSupported)
                Switch(
                  value: settings.eqEnabled,
                  onChanged: params == null ? null : settings.setEqEnabled,
                ),
            ],
          ),
          if (!settings.equalizerSupported)
            Text(
              'El ecualizador solo está disponible en Android.',
              style: TextStyle(fontSize: 13, color: c.textSecondary),
            )
          else if (params == null)
            Text(
              'Reproduce una canción para poder ajustar el ecualizador.',
              style: TextStyle(fontSize: 13, color: c.textSecondary),
            )
          else ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in _presets.entries)
                  ActionChip(
                    label: Text(
                      entry.key,
                      style: TextStyle(color: c.textPrimary),
                    ),
                    backgroundColor: c.chipFill,
                    side: BorderSide(color: c.glassBorder),
                    onPressed: () => settings.applyPreset(entry.value),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 230,
              child: Row(
                children: [
                  for (final band in params.bands)
                    Expanded(
                      child: _BandSlider(
                        band: band,
                        min: params.minDecibels,
                        max: params.maxDecibels,
                        enabled: settings.eqEnabled,
                        onEnd: settings.saveGains,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BandSlider extends StatelessWidget {
  final AndroidEqualizerBand band;
  final double min;
  final double max;
  final bool enabled;
  final VoidCallback onEnd;

  const _BandSlider({
    required this.band,
    required this.min,
    required this.max,
    required this.enabled,
    required this.onEnd,
  });

  String _frequency(double hz) {
    if (hz >= 1000) {
      final k = hz / 1000;
      return '${k.toStringAsFixed(k == k.roundToDouble() ? 0 : 1)}k';
    }
    return hz.round().toString();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;

    return StreamBuilder<double>(
      stream: band.gainStream,
      initialData: band.gain,
      builder: (context, snapshot) {
        final gain = (snapshot.data ?? 0).clamp(min, max).toDouble();

        return Column(
          children: [
            Text(
              '${gain >= 0 ? '+' : ''}${gain.toStringAsFixed(0)}',
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            ),
            Expanded(
              child: RotatedBox(
                quarterTurns: 3,
                child: SliderTheme(
                  data: _sliderTheme(context, c),
                  child: Slider(
                    value: gain,
                    min: min,
                    max: max,
                    onChanged: enabled ? band.setGain : null,
                    onChangeEnd: (_) => onEnd(),
                  ),
                ),
              ),
            ),
            Text(
              _frequency(band.centerFrequency),
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            ),
          ],
        );
      },
    );
  }
}