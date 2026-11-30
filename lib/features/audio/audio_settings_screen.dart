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