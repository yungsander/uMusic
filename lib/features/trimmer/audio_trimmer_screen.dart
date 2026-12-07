import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:provider/provider.dart';
import '../../core/services/audio_trimmer.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/song_utils.dart';
import '../../widgets/aero.dart';
import '../../widgets/song_artwork.dart';
import '../library/providers/library_provider.dart';
import '../player/providers/player_provider.dart';

class AudioTrimmerScreen extends StatefulWidget {
  final SongModel song;

  const AudioTrimmerScreen({super.key, required this.song});

  @override
  State<AudioTrimmerScreen> createState() => _AudioTrimmerScreenState();
}

class _AudioTrimmerScreenState extends State<AudioTrimmerScreen> {
  static const int _minClipMs = 1500;
  static const List<int> _fadeOptionsSec = [0, 1, 2, 3];

  final AudioPlayer _previewPlayer = AudioPlayer();
  late final TextEditingController _nameController;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<PlayerState>? _stateSub;

  List<double> _peaks = const [];
  bool _loadingWaveform = true;
  bool _readyToPreview = false;
  bool _isPreviewPlaying = false;
  bool _saving = false;

  int _totalMs = 0;
  int _startMs = 0;
  int _endMs = 15000;
  int _cursorMs = 0;

  int _fadeInMs = 1000;
  int _fadeOutMs = 2000;

  TrimOutputKind _kind = TrimOutputKind.ringtone;
  bool _setAsDefault = true;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: '${widget.song.title} (Tono)',
    );
    _totalMs = widget.song.duration ?? 0;
    _initRangeDefaults();
    _initAudioAndWaveform();
  }

  void _initRangeDefaults() {
    if (_totalMs <= 0) return;
    _startMs = 0;
    _endMs = math.min(_totalMs, 30000);
    if (_endMs - _startMs < _minClipMs) {
      _endMs = _totalMs;
    }
    _cursorMs = _startMs;
  }

  double _previewVolumeFor(int posMs) {
    final clipMs = math.max(1, _endMs - _startMs);
    var inMs = _fadeInMs;
    var outMs = _fadeOutMs;
    if (inMs + outMs > clipMs) {
      final ratio = clipMs / (inMs + outMs);
      inMs = (inMs * ratio).round();
      outMs = (outMs * ratio).round();
    }

    var gain = 1.0;
    final elapsed = posMs - _startMs;
    if (inMs > 0 && elapsed < inMs) {
      final t = (elapsed / inMs).clamp(0.0, 1.0);
      final s = math.sin(t * math.pi * 0.5);
      gain *= s * s;
    }

    final remaining = _endMs - posMs;
    if (outMs > 0 && remaining < outMs) {
      final t = (remaining / outMs).clamp(0.0, 1.0);
      final s = math.sin(t * math.pi * 0.5);
      gain *= s * s;
    }
    return gain.clamp(0.0, 1.0);
  }

  Future<void> _initAudioAndWaveform() async {
    final uri = widget.song.uri;
    final source = uri != null
        ? AudioSource.uri(Uri.parse(uri))
        : AudioSource.uri(Uri.file(widget.song.data));

    final waveformFuture = AudioTrimmer.extractWaveform(widget.song, samples: 96);

    try {
      final loadedDuration = await _previewPlayer.setAudioSource(source);
      if (_totalMs <= 0 && loadedDuration != null) {
        _totalMs = loadedDuration.inMilliseconds;
        _initRangeDefaults();
      }
      _readyToPreview = true;
    } catch (e) {
      debugPrint('Error cargando preescucha en recortador: $e');
    }

    _stateSub = _previewPlayer.playerStateStream.listen((state) {
      if (!mounted) return;
      final playing =
          state.playing && state.processingState != ProcessingState.completed;
      if (playing != _isPreviewPlaying) {
        setState(() => _isPreviewPlaying = playing);
      }
    });

    _posSub = _previewPlayer.positionStream.listen((pos) {
      if (!mounted || !_isPreviewPlaying) return;
      final ms = pos.inMilliseconds;
      if (ms >= _endMs) {
        unawaited(_previewPlayer.setVolume(_previewVolumeFor(_startMs)));
        unawaited(_previewPlayer.seek(Duration(milliseconds: _startMs)));
        setState(() => _cursorMs = _startMs);
      } else {
        final clamped = ms.clamp(_startMs, _endMs).toInt();
        unawaited(_previewPlayer.setVolume(_previewVolumeFor(clamped)));
        setState(() => _cursorMs = clamped);
      }
    });

    final peaks = await waveformFuture;
    if (!mounted) return;
    setState(() {
      _peaks = peaks;
      _loadingWaveform = false;
    });
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _stateSub?.cancel();
    _previewPlayer.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _togglePreview() async {
    if (!_readyToPreview || _totalMs <= 0) return;
    if (_isPreviewPlaying) {
      await _previewPlayer.pause();
      await _previewPlayer.setVolume(1.0);
      return;
    }

    final mainPlayer = context.read<PlayerProvider>();
    if (mainPlayer.isPlaying) {
      await mainPlayer.pause();
    }

    final startFrom =
        (_cursorMs >= _startMs && _cursorMs < _endMs - 300) ? _cursorMs : _startMs;
    await _previewPlayer.setVolume(_previewVolumeFor(startFrom));
    await _previewPlayer.seek(Duration(milliseconds: startFrom));
    await _previewPlayer.play();
  }

  void _updateRange(int newStart, int newEnd, {bool seekPreview = false}) {
    if (_totalMs <= 0) return;
    final clampedStart =
        newStart.clamp(0, math.max(0, _totalMs - _minClipMs)).toInt();
    final clampedEnd = newEnd
        .clamp(
          math.min(_totalMs, clampedStart + _minClipMs),
          _totalMs,
        )
        .toInt();

    setState(() {
      _startMs = clampedStart;
      _endMs = clampedEnd;
      if (_cursorMs < _startMs || _cursorMs > _endMs) {
        _cursorMs = _startMs;
      }
    });

    if (seekPreview && _isPreviewPlaying) {
      unawaited(_previewPlayer.setVolume(_previewVolumeFor(_startMs)));
      unawaited(_previewPlayer.seek(Duration(milliseconds: _startMs)));
    }
  }

  void _applyPresetDuration(int seconds) {
    if (_totalMs <= 0) return;
    HapticFeedback.selectionClick();
    final targetSpan = math.min(_totalMs, seconds * 1000);
    var nextStart = _startMs;
    var nextEnd = nextStart + targetSpan;
    if (nextEnd > _totalMs) {
      nextEnd = _totalMs;
      nextStart = math.max(0, nextEnd - targetSpan);
    }
    _updateRange(nextStart, nextEnd, seekPreview: true);
  }

  void _scrubTo(int ms) {
    final target = ms.clamp(_startMs, _endMs).toInt();
    setState(() => _cursorMs = target);
    if (_readyToPreview) {
      unawaited(_previewPlayer.setVolume(_previewVolumeFor(target)));
      unawaited(_previewPlayer.seek(Duration(milliseconds: target)));
    }
  }

  String _formatPrecise(int ms) {
    final totalTenths = (ms / 100).round();
    final tenths = totalTenths % 10;
    final totalSecs = totalTenths ~/ 10;
    final mins = totalSecs ~/ 60;
    final secs = totalSecs % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}.$tenths';
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Future<void> _exportClip() async {
    if (_saving || _totalMs <= 0) return;
    if (_isPreviewPlaying) {
      await _previewPlayer.pause();
      await _previewPlayer.setVolume(1.0);
    }

    if (_kind.canSetAsDefault && _setAsDefault) {
      final allowed = await AudioTrimmer.canWriteSettings();
      if (!allowed) {
        if (!mounted) return;
        final openSettings = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Permiso para cambiar tonos'),
            content: const Text(
              'Android requiere activar «Modificar ajustes del sistema» '
              'para asignar este recorte como tono predeterminado.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Solo guardar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Abrir permiso'),
              ),
            ],
          ),
        );
        if (openSettings == true) {
          await AudioTrimmer.openWriteSettings();
          return;
        }
        setState(() => _setAsDefault = false);
      }
    }

    setState(() => _saving = true);
    try {
      final exported = await AudioTrimmer.trim(
        song: widget.song,
        startMs: _startMs,
        endMs: _endMs,
        fadeInMs: _fadeInMs,
        fadeOutMs: _fadeOutMs,
        title: _nameController.text,
        kind: _kind,
      );

      var appliedDefault = false;
      if (_kind.canSetAsDefault && _setAsDefault) {
        appliedDefault = await AudioTrimmer.setAsDefaultRingtone(
          uri: exported.uri,
          kind: _kind,
        );
      }

      if (_kind == TrimOutputKind.music && mounted) {
        await context.read<LibraryProvider>().load();
      }

      if (!mounted) return;
      final summary = appliedDefault
          ? 'Guardado y asignado como ${_kind.label.toLowerCase()}'
          : 'Guardado en ${exported.folder}/${exported.fileName}';
      _showSnack(summary);
      Navigator.of(context).pop();
    } catch (e) {
      _showSnack('No se pudo recortar el audio: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final clipMs = math.max(0, _endMs - _startMs);

    return AeroScaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text(
          'Recortar audio',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
        children: [
          // Cabecera de la canción
          GlassCard(
            blur: false,
            radius: 22,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                SongArtwork(id: widget.song.id, size: 52, radius: 14),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${widget.song.artistName} · Duración total ${_formatPrecise(_totalMs)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Forma de onda interactiva + preescucha
          GlassCard(
            blur: false,
            radius: 24,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _timeChip(c, 'Inicio', _formatPrecise(_startMs)),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: c.primary.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: c.primary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        'Selección: ${_formatPrecise(clipMs)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: c.primary,
                        ),
                      ),
                    ),
                    _timeChip(c, 'Fin', _formatPrecise(_endMs)),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 132,
                  child: _loadingWaveform || _totalMs <= 0
                      ? Center(
                          child: CircularProgressIndicator(color: c.primary),
                        )
                      : _InteractiveWaveform(
                          peaks: _peaks,
                          totalMs: _totalMs,
                          startMs: _startMs,
                          endMs: _endMs,
                          cursorMs: _cursorMs,
                          fadeInMs: _fadeInMs,
                          fadeOutMs: _fadeOutMs,
                          onRangeChanged: (s, e) => _updateRange(s, e),
                          onScrub: _scrubTo,
                        ),
                ),
                const SizedBox(height: 14),

                // Ajuste fino +/- 0.5s y botón de preescucha
                Row(
                  children: [
                    _nudgeButton(
                      c,
                      label: '-0.5s',
                      onTap: () => _updateRange(_startMs - 500, _endMs,
                          seekPreview: true),
                    ),
                    const SizedBox(width: 6),
                    _nudgeButton(
                      c,
                      label: '+0.5s',
                      onTap: () => _updateRange(_startMs + 500, _endMs,
                          seekPreview: true),
                    ),
                    const Spacer(),
                    IconButton.filled(
                      iconSize: 28,
                      style: IconButton.styleFrom(
                        backgroundColor: c.primary,
                        foregroundColor: c.onPrimary,
                        padding: const EdgeInsets.all(12),
                      ),
                      onPressed: _togglePreview,
                      icon: Icon(
                        _isPreviewPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
                    const Spacer(),
                    _nudgeButton(
                      c,
                      label: '-0.5s',
                      onTap: () => _updateRange(_startMs, _endMs - 500,
                          seekPreview: true),
                    ),
                    const SizedBox(width: 6),
                    _nudgeButton(
                      c,
                      label: '+0.5s',
                      onTap: () => _updateRange(_startMs, _endMs + 500,
                          seekPreview: true),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    _presetPill(c, '15 s', () => _applyPresetDuration(15)),
                    _presetPill(c, '30 s', () => _applyPresetDuration(30)),
                    _presetPill(
                      c,
                      'Todo',
                      () => _updateRange(0, _totalMs, seekPreview: true),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Fundido de entrada y salida
          GlassCard(
            blur: false,
            radius: 22,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.auto_graph_rounded, size: 18, color: c.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Fundido suave',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _fadeSelectorRow(
                  c,
                  label: 'Entrada (Fade-in)',
                  selectedMs: _fadeInMs,
                  onSelected: (ms) {
                    HapticFeedback.selectionClick();
                    setState(() => _fadeInMs = ms);
                  },
                ),
                const SizedBox(height: 10),
                _fadeSelectorRow(
                  c,
                  label: 'Salida (Fade-out)',
                  selectedMs: _fadeOutMs,
                  onSelected: (ms) {
                    HapticFeedback.selectionClick();
                    setState(() => _fadeOutMs = ms);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Tipo de salida y nombre del archivo
          GlassCard(
            blur: false,
            radius: 22,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Destino del recorte',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in TrimOutputKind.values)
                      ChoiceChip(
                        label: Text(option.label),
                        selected: _kind == option,
                        selectedColor: c.primary.withValues(alpha: 0.24),
                        labelStyle: TextStyle(
                          fontWeight: _kind == option
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color:
                              _kind == option ? c.primary : c.textPrimary,
                        ),
                        onSelected: (_) {
                          setState(() {
                            _kind = option;
                            final base = widget.song.title;
                            _nameController.text = switch (option) {
                              TrimOutputKind.ringtone => '$base (Tono)',
                              TrimOutputKind.notification =>
                                '$base (Notificación)',
                              TrimOutputKind.alarm => '$base (Alarma)',
                              TrimOutputKind.music => '$base (Recorte)',
                            };
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _nameController,
                  style: TextStyle(color: c.textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Nombre del archivo',
                    labelStyle: TextStyle(color: c.textSecondary),
                    filled: true,
                    fillColor: c.chipFill,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: c.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: c.border),
                    ),
                  ),
                ),
                if (_kind.canSetAsDefault) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _setAsDefault,
                    activeThumbColor: c.primary,
                    title: Text(
                      'Establecer como ${_kind.label.toLowerCase()}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    onChanged: (v) => setState(() => _setAsDefault = v),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),

          FilledButton.icon(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: _saving || _loadingWaveform ? null : _exportClip,
            icon: _saving
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: c.onPrimary,
                    ),
                  )
                : const Icon(Icons.content_cut_rounded),
            label: Text(
              _saving ? 'Exportando recorte...' : 'Guardar recorte',
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fadeSelectorRow(
    AeroColors c, {
    required String label,
    required int selectedMs,
    required ValueChanged<int> onSelected,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: c.textSecondary,
            ),
          ),
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final sec in _fadeOptionsSec)
              _fadeOptionChip(
                c,
                text: '${sec}s',
                selected: selectedMs == sec * 1000,
                onTap: () => onSelected(sec * 1000),
              ),
          ],
        ),
      ],
    );
  }

  Widget _fadeOptionChip(
    AeroColors c, {
    required String text,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? c.primary : c.chipFill,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: selected ? c.primary : c.border,
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? c.onPrimary : c.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _timeChip(AeroColors c, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: c.textSecondary),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: c.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _nudgeButton(
    AeroColors c, {
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: c.chipFill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: c.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _presetPill(AeroColors c, String text, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: c.chipFill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.border),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: c.textSecondary,
          ),
        ),
      ),
    );
  }
}

enum _DragTarget { none, start, end, body }

class _InteractiveWaveform extends StatefulWidget {
  final List<double> peaks;
  final int totalMs;
  final int startMs;
  final int endMs;
  final int cursorMs;
  final int fadeInMs;
  final int fadeOutMs;
  final void Function(int startMs, int endMs) onRangeChanged;
  final void Function(int ms) onScrub;

  const _InteractiveWaveform({
    required this.peaks,
    required this.totalMs,
    required this.startMs,
    required this.endMs,
    required this.cursorMs,
    required this.fadeInMs,
    required this.fadeOutMs,
    required this.onRangeChanged,
    required this.onScrub,
  });

  @override
  State<_InteractiveWaveform> createState() => _InteractiveWaveformState();
}

class _InteractiveWaveformState extends State<_InteractiveWaveform> {
  _DragTarget _target = _DragTarget.none;

  void _onPanStart(DragStartDetails details, double width) {
    if (width <= 0 || widget.totalMs <= 0) return;
    final x = details.localPosition.dx;
    final startX = (widget.startMs / widget.totalMs) * width;
    final endX = (widget.endMs / widget.totalMs) * width;

    const hitRadius = 26.0;
    final distStart = (x - startX).abs();
    final distEnd = (x - endX).abs();

    if (distStart <= hitRadius && distStart <= distEnd) {
      _target = _DragTarget.start;
      HapticFeedback.selectionClick();
    } else if (distEnd <= hitRadius) {
      _target = _DragTarget.end;
      HapticFeedback.selectionClick();
    } else {
      _target = _DragTarget.body;
      final tappedMs = ((x / width).clamp(0.0, 1.0) * widget.totalMs).round();
      widget.onScrub(tappedMs);
    }
  }

  void _onPanUpdate(DragUpdateDetails details, double width) {
    if (width <= 0 || widget.totalMs <= 0) return;
    final x = details.localPosition.dx.clamp(0.0, width);
    final ms = ((x / width) * widget.totalMs).round();

    switch (_target) {
      case _DragTarget.start:
        widget.onRangeChanged(ms, widget.endMs);
      case _DragTarget.end:
        widget.onRangeChanged(widget.startMs, ms);
      case _DragTarget.body:
        widget.onScrub(ms);
      case _DragTarget.none:
        break;
    }
  }

  void _onTapDown(TapDownDetails details, double width) {
    if (width <= 0 || widget.totalMs <= 0) return;
    final x = details.localPosition.dx.clamp(0.0, width);
    final ms = ((x / width) * widget.totalMs).round();
    widget.onScrub(ms);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _onTapDown(d, width),
          onPanStart: (d) => _onPanStart(d, width),
          onPanUpdate: (d) => _onPanUpdate(d, width),
          onPanEnd: (_) => _target = _DragTarget.none,
          child: CustomPaint(
            size: Size(width, constraints.maxHeight),
            painter: _WaveformPainter(
              peaks: widget.peaks,
              startRatio: widget.startMs / widget.totalMs,
              endRatio: widget.endMs / widget.totalMs,
              cursorRatio: widget.cursorMs / widget.totalMs,
              fadeInRatio: widget.fadeInMs / widget.totalMs,
              fadeOutRatio: widget.fadeOutMs / widget.totalMs,
              colors: c,
            ),
          ),
        );
      },
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final List<double> peaks;
  final double startRatio;
  final double endRatio;
  final double cursorRatio;
  final double fadeInRatio;
  final double fadeOutRatio;
  final AeroColors colors;

  const _WaveformPainter({
    required this.peaks,
    required this.startRatio,
    required this.endRatio,
    required this.cursorRatio,
    required this.fadeInRatio,
    required this.fadeOutRatio,
    required this.colors,
  });

  double _visualGainAt(double ratio) {
    final span = math.max(0.0001, endRatio - startRatio);
    var inSpan = fadeInRatio;
    var outSpan = fadeOutRatio;
    if (inSpan + outSpan > span) {
      final scale = span / (inSpan + outSpan);
      inSpan *= scale;
      outSpan *= scale;
    }

    var gain = 1.0;
    final elapsed = ratio - startRatio;
    if (inSpan > 0 && elapsed < inSpan) {
      final t = (elapsed / inSpan).clamp(0.0, 1.0);
      final s = math.sin(t * math.pi * 0.5);
      gain *= s * s;
    }

    final remaining = endRatio - ratio;
    if (outSpan > 0 && remaining < outSpan) {
      final t = (remaining / outSpan).clamp(0.0, 1.0);
      final s = math.sin(t * math.pi * 0.5);
      gain *= s * s;
    }
    return gain;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final startX = (startRatio.clamp(0.0, 1.0)) * size.width;
    final endX = (endRatio.clamp(0.0, 1.0)) * size.width;
    final cursorX = (cursorRatio.clamp(0.0, 1.0)) * size.width;

    // Fondo translúcido del segmento seleccionado
    final selectionRect = Rect.fromLTRB(startX, 10, endX, size.height - 10);
    canvas.drawRRect(
      RRect.fromRectAndRadius(selectionRect, const Radius.circular(12)),
      Paint()..color = colors.primary.withValues(alpha: 0.14),
    );

    // Barras de forma de onda (con rampa visual en zonas de fundido)
    final count = peaks.length;
    if (count > 0) {
      final step = size.width / count;
      final barWidth = math.max(2.0, step * 0.56);
      final maxBarHeight = size.height - 32;
      final centerY = size.height / 2;

      final activePaint = Paint()..color = colors.primary;
      final inactivePaint = Paint()
        ..color = colors.textSecondary.withValues(alpha: 0.28);

      for (var i = 0; i < count; i++) {
        final ratio = (i + 0.5) / count;
        final cx = ratio * size.width;
        final inside = cx >= startX && cx <= endX;
        final envelope = inside ? (0.28 + 0.72 * _visualGainAt(ratio)) : 1.0;
        final h = math.max(4.0, peaks[i] * envelope * maxBarHeight);
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, centerY), width: barWidth, height: h),
          Radius.circular(barWidth / 2),
        );
        canvas.drawRRect(rect, inside ? activePaint : inactivePaint);
      }
    }

    // Cursor de preescucha
    if (cursorX >= startX && cursorX <= endX) {
      canvas.drawLine(
        Offset(cursorX, 12),
        Offset(cursorX, size.height - 12),
        Paint()
          ..color = colors.textPrimary
          ..strokeWidth = 2.0,
      );
    }

    // Tiradores de inicio y fin
    _drawHandle(canvas, startX, size.height, isStart: true);
    _drawHandle(canvas, endX, size.height, isStart: false);
  }

  void _drawHandle(Canvas canvas, double x, double height, {required bool isStart}) {
    final linePaint = Paint()
      ..color = colors.primary
      ..strokeWidth = 2.5;
    canvas.drawLine(Offset(x, 6), Offset(x, height - 6), linePaint);

    final knobY = isStart ? 14.0 : height - 14.0;
    canvas.drawCircle(
      Offset(x, knobY),
      8.5,
      Paint()..color = colors.primary,
    );
    canvas.drawCircle(
      Offset(x, knobY),
      3.5,
      Paint()..color = colors.onPrimary,
    );
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter old) =>
      old.peaks != peaks ||
      old.startRatio != startRatio ||
      old.endRatio != endRatio ||
      old.cursorRatio != cursorRatio ||
      old.fadeInRatio != fadeInRatio ||
      old.fadeOutRatio != fadeOutRatio ||
      old.colors != colors;
}