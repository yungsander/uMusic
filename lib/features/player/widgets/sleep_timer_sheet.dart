import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/aero.dart';
import '../providers/player_provider.dart';

Future<void> showSleepTimerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const SleepTimerSheet(),
  );
}

class SleepTimerSheet extends StatelessWidget {
  const SleepTimerSheet({super.key});

  static String formatDuration(Duration d) {
    final totalSeconds = d.inSeconds.clamp(0, 86400);
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final player = context.watch<PlayerProvider>();
    final remaining = player.sleepRemaining;
    final stopAtEnd = player.sleepAtTrackEnd;
    final isActive = remaining != null || stopAtEnd;

    const presets = [10, 15, 30, 45, 60];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
          decoration: BoxDecoration(
            color: c.isDark
                ? const Color(0xEE0C243B)
                : const Color(0xF2F3FBFE),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: c.border, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: c.textSecondary.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(Icons.bedtime_rounded, color: c.primary),
                  const SizedBox(width: 10),
                  Text(
                    'Temporizador de apagado',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (isActive) ...[
                GlassTile(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              stopAtEnd
                                  ? 'Se detendrá al finalizar la pista'
                                  : 'Apagado en ${formatDuration(remaining!)}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: c.primary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'El volumen bajará suavemente antes de pausar',
                              style: TextStyle(
                                fontSize: 12,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!stopAtEnd) ...[
                        TextButton(
                          onPressed: () =>
                              player.addSleepTime(const Duration(minutes: 5)),
                          child: const Text('+5 min'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mins in presets)
                    ChoiceChip(
                      label: Text('$mins min'),
                      selected: false,
                      onSelected: (_) {
                        player.startSleepTimer(Duration(minutes: mins));
                        Navigator.of(context).pop();
                      },
                    ),
                  ChoiceChip(
                    avatar: const Icon(Icons.skip_next_rounded, size: 18),
                    label: const Text('Fin de esta canción'),
                    selected: stopAtEnd,
                    onSelected: (_) {
                      player.setSleepAtTrackEnd(true);
                      Navigator.of(context).pop();
                    },
                  ),
                ],
              ),
              if (isActive) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      player.cancelSleepTimer();
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.timer_off_outlined, size: 18),
                    label: const Text('Cancelar temporizador'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}