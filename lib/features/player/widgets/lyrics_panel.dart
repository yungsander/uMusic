import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/aero.dart';
import '../providers/player_provider.dart';
import '../services/lyrics_service.dart';

class LyricsPanel extends StatefulWidget {
  final SongModel song;
  final double side;
  final VoidCallback onClose;
  final bool isFullScreen;
  final VoidCallback? onToggleFullScreen;

  const LyricsPanel({
    super.key,
    required this.song,
    required this.side,
    required this.onClose,
    this.isFullScreen = false,
    this.onToggleFullScreen,
  });

  @override
  State<LyricsPanel> createState() => _LyricsPanelState();
}

class _LyricsPanelState extends State<LyricsPanel>
    with SingleTickerProviderStateMixin {
  final ScrollController _scroll = ScrollController();
  final ValueNotifier<Duration> _smoothPos = ValueNotifier(Duration.zero);
  final GlobalKey _activeLineKey = GlobalKey();

  late final Ticker _ticker;
  PlayerProvider? _player;
  StreamSubscription<Duration>? _posSub;
  bool _wasPlaying = false;

  Duration _anchorPos = Duration.zero;
  DateTime _anchorTime = DateTime.now();

  LyricsData? _data;
  bool _loading = true;
  bool _exporting = false;
  int _activeIndex = -1;
  bool _userScrolling = false;
  Timer? _resumeAutoScroll;
  int _offsetMs = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _bindPlayer();
    _loadOffset();
    final mem = LyricsService.getMemoryCached(widget.song.id);
    if (mem != null) {
      _data = mem;
      _loading = false;
      _updateTickerState();
      _scheduleInitialCenter();
    } else {
      _load();
    }
  }

  void _scheduleInitialCenter() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _data == null || !_data!.isSynced) return;
      final effectivePos = _smoothPos.value + Duration(milliseconds: _offsetMs);
      final idx = _findActiveLine(_data!.lines, effectivePos);
      if (idx >= 0) {
        _syncScroll(idx, immediate: true);
      }
    });
  }

  Future<void> _loadOffset() async {
    final songId = widget.song.id;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getInt('umusic_lyric_offset_$songId') ?? 0;
      if (!mounted || widget.song.id != songId) return;
      if (saved != _offsetMs) {
        setState(() {
          _offsetMs = saved;
          _activeIndex = -1;
        });
        if (_data != null && !_loading) {
          _scheduleInitialCenter();
        }
      }
    } catch (_) {}
  }

  Future<void> _changeOffset(int deltaMs) async {
    final next = (_offsetMs + deltaMs).clamp(-15000, 15000);
    setState(() {
      _offsetMs = next;
      _activeIndex = -1;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('umusic_lyric_offset_${widget.song.id}', next);
    } catch (_) {}
  }

  Future<void> _exportLrc() async {
    final data = _data;
    if (data == null || data.isEmpty || _exporting) return;

    setState(() => _exporting = true);
    HapticFeedback.lightImpact();

    try {
      final file = await LyricsService.exportLrcFile(
        widget.song,
        data,
        offsetMs: _offsetMs,
      );
      final refreshed = LyricsService.getMemoryCached(widget.song.id);

      // Como el offset ya quedó grabado en las marcas de tiempo del .lrc,
      // reiniciamos el desplazamiento a 0s para evitar doble desfase.
      if (_offsetMs != 0) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('umusic_lyric_offset_${widget.song.id}');
      }

      if (!mounted) return;
      setState(() {
        if (refreshed != null) _data = refreshed;
        _offsetMs = 0;
        _activeIndex = -1;
      });

      final fileName = file.path.split('/').last;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Letra exportada: $fileName'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo exportar la letra: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _bindPlayer() {
    final player = context.read<PlayerProvider>();
    _player = player;
    _wasPlaying = player.isPlaying;
    player.addListener(_onPlayerChanged);
    _posSub = player.positionStream.listen((pos) {
      _anchorPos = pos;
      _anchorTime = DateTime.now();
      _smoothPos.value = pos;
    });
  }

  void _onPlayerChanged() {
    final playing = _player?.isPlaying ?? false;
    if (playing != _wasPlaying) {
      _wasPlaying = playing;
      _updateTickerState();
    }
  }

  void _onTick(Duration _) {
    final data = _data;
    if (data == null || !data.isSynced) return;
    if (!(_player?.isPlaying ?? false)) return;

    final elapsed = DateTime.now().difference(_anchorTime);
    final capped = elapsed > const Duration(milliseconds: 350)
        ? const Duration(milliseconds: 350)
        : elapsed;
    _smoothPos.value = _anchorPos + capped;
  }

  void _updateTickerState() {
    final playing = _player?.isPlaying ?? false;
    final shouldRun = _data != null && _data!.isSynced && playing;
    if (shouldRun && !_ticker.isActive) {
      _anchorPos = _smoothPos.value;
      _anchorTime = DateTime.now();
      _ticker.start();
    } else if (!shouldRun && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void didUpdateWidget(covariant LyricsPanel old) {
    super.didUpdateWidget(old);
    if (old.song.id != widget.song.id) {
      _activeIndex = -1;
      _anchorPos = Duration.zero;
      _smoothPos.value = Duration.zero;
      _offsetMs = 0;
      _loadOffset();
      final mem = LyricsService.getMemoryCached(widget.song.id);
      if (mem != null) {
        setState(() {
          _data = mem;
          _loading = false;
        });
        _updateTickerState();
        _scheduleInitialCenter();
      } else {
        _load();
      }
    } else if (old.isFullScreen != widget.isFullScreen) {
      _scheduleInitialCenter();
    }
  }

  @override
  void dispose() {
    _player?.removeListener(_onPlayerChanged);
    _ticker.dispose();
    _posSub?.cancel();
    _resumeAutoScroll?.cancel();
    _smoothPos.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _data = null;
    });
    _updateTickerState();

    final res = await LyricsService.loadForSong(widget.song);
    if (!mounted) return;
    setState(() {
      _data = res;
      _loading = false;
    });
    _updateTickerState();
    _scheduleInitialCenter();
  }

  int _findActiveLine(List<LyricLine> lines, Duration effectivePos) {
    final target = effectivePos + const Duration(milliseconds: 120);
    var idx = -1;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].time <= target) {
        idx = i;
      } else {
        break;
      }
    }
    return idx;
  }

  double _lineProgress(
    List<LyricLine> lines,
    int index,
    Duration effectivePos,
    Duration? totalDuration,
  ) {
    if (index < 0 || index >= lines.length) return 0.0;

    final startMs = lines[index].time.inMilliseconds;
    final nextStartMs = (index + 1 < lines.length)
        ? lines[index + 1].time.inMilliseconds
        : (totalDuration?.inMilliseconds ?? (startMs + 4000));

    final gapMs = math.max(600, nextStartMs - startMs);
    final charCount = lines[index].text.length;
    final naturalMs = math.max(1500, math.min(6500, charCount * 105));
    final effectiveMs = math.min(gapMs, naturalMs);

    final elapsedMs = (effectivePos.inMilliseconds + 120) - startMs;
    return (elapsedMs / effectiveMs).clamp(0.0, 1.0);
  }

  void _syncScroll(int nextIndex, {bool immediate = false}) {
    if (!immediate && nextIndex == _activeIndex) return;
    _activeIndex = nextIndex;
    if (_userScrolling || nextIndex < 0) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _userScrolling) return;
      final ctx = _activeLineKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: immediate
              ? const Duration(milliseconds: 180)
              : const Duration(milliseconds: 340),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _openManualSearch() async {
    final picked = await showModalBottomSheet<LyricsCandidate>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _LyricsSearchSheet(song: widget.song),
    );
    if (picked == null || !mounted) return;

    final saved = await LyricsService.saveCandidate(widget.song.id, picked);
    if (!mounted || saved == null) return;
    setState(() {
      _data = saved;
      _activeIndex = -1;
    });
    _updateTickerState();
    _scheduleInitialCenter();
  }

  ButtonStyle _compactBtnStyle({double width = 28}) {
    return IconButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: Size(width, 32),
      maximumSize: Size(width, 32),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final player = _player ?? context.read<PlayerProvider>();
    final isSynced = _data?.isSynced == true;
    final hasLyrics = _data != null && !_data!.isEmpty;

    final card = GlassCard(
      padding: EdgeInsets.fromLTRB(
        widget.isFullScreen ? 20 : 14,
        8,
        8,
        12,
      ),
      radius: 28,
      child: Column(
        children: [
          SizedBox(
            height: 34,
            child: Row(
              children: [
                Icon(Icons.lyrics_rounded, size: 18, color: c.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    isSynced
                        ? (_offsetMs == 0
                            ? 'Sincronizada'
                            : 'Sync ${_offsetMs > 0 ? '+' : ''}${(_offsetMs / 1000).toStringAsFixed(1)}s')
                        : 'Letra',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: c.textSecondary,
                    ),
                  ),
                ),
                if (isSynced) ...[
                  IconButton(
                    tooltip: 'Atrasar letra 0.5s',
                    style: _compactBtnStyle(width: 26),
                    icon: Icon(
                      Icons.remove_rounded,
                      size: 18,
                      color: c.textSecondary,
                    ),
                    onPressed: () => _changeOffset(-500),
                  ),
                  IconButton(
                    tooltip: 'Adelantar letra 0.5s',
                    style: _compactBtnStyle(width: 26),
                    icon: Icon(
                      Icons.add_rounded,
                      size: 18,
                      color: c.textSecondary,
                    ),
                    onPressed: () => _changeOffset(500),
                  ),
                ],
                if (widget.isFullScreen) ...[
                  if (hasLyrics)
                    IconButton(
                      tooltip: 'Exportar archivo .lrc',
                      style: _compactBtnStyle(width: 30),
                      icon: _exporting
                          ? SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: c.primary,
                              ),
                            )
                          : Icon(
                              Icons.save_alt_rounded,
                              size: 18,
                              color: c.textPrimary,
                            ),
                      onPressed: _exporting ? null : _exportLrc,
                    ),
                  IconButton(
                    tooltip: 'Buscar letra manualmente',
                    style: _compactBtnStyle(width: 30),
                    icon: Icon(
                      Icons.search_rounded,
                      size: 19,
                      color: c.textPrimary,
                    ),
                    onPressed: _openManualSearch,
                  ),
                ] else
                  PopupMenuButton<String>(
                    tooltip: 'Más opciones de letra',
                    padding: EdgeInsets.zero,
                    onSelected: (value) {
                      if (value == 'search') {
                        _openManualSearch();
                      } else if (value == 'export') {
                        _exportLrc();
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem<String>(
                        value: 'search',
                        child: Row(
                          children: [
                            Icon(Icons.search_rounded, size: 19),
                            SizedBox(width: 10),
                            Text('Buscar letra'),
                          ],
                        ),
                      ),
                      if (hasLyrics)
                        const PopupMenuItem<String>(
                          value: 'export',
                          child: Row(
                            children: [
                              Icon(Icons.save_alt_rounded, size: 19),
                              SizedBox(width: 10),
                              Text('Exportar .lrc'),
                            ],
                          ),
                        ),
                    ],
                    child: SizedBox(
                      width: 28,
                      height: 32,
                      child: Center(
                        child: _exporting
                            ? SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: c.primary,
                                ),
                              )
                            : Icon(
                                Icons.more_vert_rounded,
                                size: 19,
                                color: c.textPrimary,
                              ),
                      ),
                    ),
                  ),
                if (widget.onToggleFullScreen != null)
                  IconButton(
                    tooltip: widget.isFullScreen
                        ? 'Salir de pantalla completa'
                        : 'Karaoke a pantalla completa',
                    style: _compactBtnStyle(width: 28),
                    icon: Icon(
                      widget.isFullScreen
                          ? Icons.fullscreen_exit_rounded
                          : Icons.fullscreen_rounded,
                      size: 20,
                      color: c.textPrimary,
                    ),
                    onPressed: widget.onToggleFullScreen,
                  ),
                IconButton(
                  tooltip: 'Volver a la portada',
                  style: _compactBtnStyle(width: 28),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 19,
                    color: c.textPrimary,
                  ),
                  onPressed: widget.onClose,
                ),
              ],
            ),
          ),
          Divider(height: 1, color: c.border),
          const SizedBox(height: 4),
          Expanded(
            child: _buildBody(c, player),
          ),
        ],
      ),
    );

    if (widget.isFullScreen) {
      return card;
    }

    return SizedBox(
      width: widget.side,
      height: widget.side,
      child: card,
    );
  }

  Widget _buildBody(AeroColors c, PlayerProvider player) {
    if (_loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(height: 12),
            Text(
              'Buscando letra...',
              style: TextStyle(fontSize: 13, color: c.textSecondary),
            ),
          ],
        ),
      );
    }

    final data = _data;
    if (data == null || data.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.music_off_rounded,
                size: 34,
                color: c.textSecondary,
              ),
              const SizedBox(height: 8),
              Text(
                'No encontramos la letra automáticamente',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _openManualSearch,
                icon: const Icon(Icons.search_rounded, size: 18),
                label: const Text('Buscar por nombre'),
              ),
            ],
          ),
        ),
      );
    }

    final totalDuration = widget.song.duration != null
        ? Duration(milliseconds: widget.song.duration!)
        : null;

    return ValueListenableBuilder<Duration>(
      valueListenable: _smoothPos,
      builder: (context, rawPos, _) {
        final effectivePos = rawPos + Duration(milliseconds: _offsetMs);
        final currentIdx =
            data.isSynced ? _findActiveLine(data.lines, effectivePos) : -1;
        final progress = data.isSynced
            ? _lineProgress(data.lines, currentIdx, effectivePos, totalDuration)
            : 0.0;

        if (data.isSynced) {
          _syncScroll(currentIdx);
        }

        return NotificationListener<UserScrollNotification>(
          onNotification: (_) {
            _userScrolling = true;
            _resumeAutoScroll?.cancel();
            _resumeAutoScroll = Timer(const Duration(seconds: 3), () {
              _userScrolling = false;
            });
            return false;
          },
          child: SingleChildScrollView(
            controller: _scroll,
            padding: EdgeInsets.symmetric(
              vertical: widget.isFullScreen
                  ? MediaQuery.sizeOf(context).height * 0.24
                  : widget.side * 0.42,
              horizontal: widget.isFullScreen ? 8 : 4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < data.lines.length; i++)
                  Builder(
                    builder: (_) {
                      final line = data.lines[i];
                      final isCurrent = data.isSynced && i == currentIdx;
                      final isPast = data.isSynced && i < currentIdx;

                      return InkWell(
                        key: isCurrent ? _activeLineKey : null,
                        borderRadius: BorderRadius.circular(14),
                        onTap: data.isSynced
                            ? () {
                                _userScrolling = false;
                                final seekTarget = line.time -
                                    Duration(milliseconds: _offsetMs);
                                player.seek(
                                  seekTarget.isNegative
                                      ? Duration.zero
                                      : seekTarget,
                                );
                              }
                            : null,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: widget.isFullScreen ? 12 : 9,
                            horizontal: 4,
                          ),
                          child: _KaraokeLyricLine(
                            text: line.text,
                            isSynced: data.isSynced,
                            isCurrent: isCurrent,
                            isPast: isPast,
                            progress:
                                isCurrent ? progress : (isPast ? 1.0 : 0.0),
                            isFullScreen: widget.isFullScreen,
                            aero: c,
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Renderiza cada verso con barrido progresivo de luz aislado por renglón.
class _KaraokeLyricLine extends StatelessWidget {
  final String text;
  final bool isSynced;
  final bool isCurrent;
  final bool isPast;
  final double progress;
  final bool isFullScreen;
  final AeroColors aero;

  const _KaraokeLyricLine({
    required this.text,
    required this.isSynced,
    required this.isCurrent,
    required this.isPast,
    required this.progress,
    required this.isFullScreen,
    required this.aero,
  });

  @override
  Widget build(BuildContext context) {
    if (!isSynced) {
      return Text(
        text,
        textAlign: TextAlign.left,
        style: TextStyle(
          fontSize: isFullScreen ? 19 : 17,
          fontWeight: FontWeight.w600,
          height: 1.38,
          color: aero.textPrimary.withValues(alpha: 0.92),
        ),
      );
    }

    final dimColor = aero.isDark
        ? Colors.white.withValues(alpha: isPast ? 0.25 : 0.34)
        : aero.textPrimary.withValues(alpha: isPast ? 0.28 : 0.38);

    final baseStyle = TextStyle(
      fontSize: isFullScreen
          ? (isCurrent ? 25 : 20.5)
          : (isCurrent ? 21 : 18.5),
      fontWeight: FontWeight.w700,
      height: 1.32,
      letterSpacing: -0.2,
      color: dimColor,
    );

    if (!isCurrent) {
      return Text(
        text,
        textAlign: TextAlign.left,
        style: baseStyle,
      );
    }

    final litColor = aero.isDark ? Colors.white : aero.primary;
    final glowColor = aero.isDark
        ? Colors.white.withValues(alpha: 0.45)
        : aero.primary.withValues(alpha: 0.28);

    final litStyle = baseStyle.copyWith(
      color: litColor,
      shadows: [
        Shadow(color: glowColor, blurRadius: 8),
        Shadow(
          color: aero.primary.withValues(alpha: aero.isDark ? 0.32 : 0.14),
          blurRadius: 14,
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final painter = TextPainter(
          text: TextSpan(text: text, style: baseStyle),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: maxW);

        final metrics = painter.computeLineMetrics();
        if (metrics.length <= 1) {
          return _buildSingleLineSweep(
            lineText: text,
            lineProg: progress.clamp(0.0, 1.0),
            baseStyle: baseStyle,
            litStyle: litStyle,
          );
        }

        // Separa el texto exacto que cae en cada renglón
        final lineStrings = <String>[];
        var startOffset = 0;
        for (var i = 0; i < metrics.length; i++) {
          final m = metrics[i];
          int endOffset;
          if (i == metrics.length - 1) {
            endOffset = text.length;
          } else {
            final pos = painter.getPositionForOffset(
              Offset(m.left + m.width - 1, m.baseline - (m.ascent * 0.4)),
            );
            endOffset = pos.offset.clamp(startOffset, text.length);
            if (endOffset <= startOffset) {
              endOffset = (startOffset + 1).clamp(0, text.length);
            }
          }
          lineStrings.add(text.substring(startOffset, endOffset).trimRight());
          startOffset = endOffset;
          while (startOffset < text.length && text[startOffset] == ' ') {
            startOffset++;
          }
        }

        var totalWidth = 0.0;
        for (final m in metrics) {
          totalWidth += m.width;
        }
        final litDistance =
            progress.clamp(0.0, 1.0) * math.max(1.0, totalWidth);
        var accumulated = 0.0;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < metrics.length; i++)
              Builder(
                builder: (_) {
                  final w = metrics[i].width;
                  final lineProg = w > 0
                      ? ((litDistance - accumulated) / w).clamp(0.0, 1.0)
                      : 0.0;
                  accumulated += w;

                  return _buildSingleLineSweep(
                    lineText: lineStrings[i],
                    lineProg: lineProg,
                    baseStyle: baseStyle,
                    litStyle: litStyle,
                  );
                },
              ),
          ],
        );
      },
    );
  }

  Widget _buildSingleLineSweep({
    required String lineText,
    required double lineProg,
    required TextStyle baseStyle,
    required TextStyle litStyle,
  }) {
    if (lineProg <= 0.0) {
      return Text(lineText, maxLines: 1, style: baseStyle);
    }
    if (lineProg >= 1.0) {
      return Text(lineText, maxLines: 1, style: litStyle);
    }

    const feather = 0.18;
    final s0 = ((lineProg * (1.0 + feather)) - feather).clamp(0.0, 1.0);
    final s1 = (lineProg * (1.0 + feather)).clamp(0.0, 1.0);

    return Stack(
      children: [
        Text(lineText, maxLines: 1, style: baseStyle),
        ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const [
                Colors.white,
                Colors.white,
                Colors.transparent,
                Colors.transparent,
              ],
              stops: [0.0, s0, s1, 1.0],
            ).createShader(bounds);
          },
          child: Text(lineText, maxLines: 1, style: litStyle),
        ),
      ],
    );
  }
}

class _LyricsSearchSheet extends StatefulWidget {
  final SongModel song;
  const _LyricsSearchSheet({required this.song});

  @override
  State<_LyricsSearchSheet> createState() => _LyricsSearchSheetState();
}

class _LyricsSearchSheetState extends State<_LyricsSearchSheet> {
  late final TextEditingController _controller;
  List<LyricsCandidate> _results = const [];
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    final cleaned = LyricsService.cleanMetadata(widget.song);
    final initial = [cleaned.artist, cleaned.title]
        .where((s) => s.isNotEmpty)
        .join(' ');
    _controller = TextEditingController(text: initial);
    _search();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() => _searching = true);
    final list = await LyricsService.searchCandidates(_controller.text);
    if (!mounted) return;
    setState(() {
      _results = list;
      _searching = false;
    });
  }

  String _fmtSec(int sec) {
    if (sec <= 0) return '';
    final m = sec ~/ 60;
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, 14 + bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          color: c.isDark
              ? const Color(0xF00C243B)
              : const Color(0xF5F3FBFE),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: c.border, width: 1.2),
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
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Nombre de la canción o artista',
                isDense: true,
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search_rounded),
                  onPressed: _search,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_searching)
              const Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              )
            else if (_results.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Sin resultados. Prueba escribiendo solo el título.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textSecondary),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _results.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final item = _results[i];
                    final dur = _fmtSec(item.durationSeconds);
                    return GlassTile(
                      onTap: () => Navigator.of(context).pop(item),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.trackName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: c.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${item.artistName}${dur.isNotEmpty ? ' · $dur' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: c.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: item.hasSynced
                                  ? c.primary.withValues(alpha: 0.18)
                                  : c.placeholder,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              item.hasSynced ? 'LRC' : 'Texto',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: item.hasSynced
                                    ? c.primary
                                    : c.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}