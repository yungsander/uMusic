import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import '../../widgets/song_artwork.dart' show ArtworkPalette;

/// Colores del tema claro. Se conserva mientras se migran las pantallas
/// que aún no usan context.aero.
class AppColors {
  static const skyTop = Color(0xFF0B5FD8);
  static const skyMid = Color(0xFF2F9BF0);
  static const aqua = Color(0xFF1CC0D4);
  static const seaGreen = Color(0xFF5CCB7A);

  static const background = Color(0xFFEAF9F5);
  static const surface = Color(0x80FFFFFF);
  static const border = Color(0x2E0B3C5D);
  static const textPrimary = Color(0xFF0B3C5D);
  static const textSecondary = Color(0xB30B3C5D);
  static const primary = Color(0xFF1FA463);
}

/// Paleta completa de un tema (claro u oscuro).
class AeroColors {
  final bool isDark;

  // Texto, líneas y acento
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color primary;
  final Color onPrimary;
  final Color playIcon;

  // Vidrio
  final Color glassBorder;
  final List<Color> glassFill;
  final List<Color> glassFillActive;
  final List<Color> panelBlur;
  final List<Color> panelSolid;
  final Color chipFill;
  final Color placeholder;
  final Color shadow;
  final Color shadowStrong;

  // Fondo
  final List<Color> sky;
  final Color glow;
  final Color ribbonA;
  final Color ribbonB;
  final Color ribbonC;
  final double ribbonAlpha;
  final Color bubbleTint;

  const AeroColors({
    required this.isDark,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.primary,
    required this.onPrimary,
    required this.playIcon,
    required this.glassBorder,
    required this.glassFill,
    required this.glassFillActive,
    required this.panelBlur,
    required this.panelSolid,
    required this.chipFill,
    required this.placeholder,
    required this.shadow,
    required this.shadowStrong,
    required this.sky,
    required this.glow,
    required this.ribbonA,
    required this.ribbonB,
    required this.ribbonC,
    required this.ribbonAlpha,
    required this.bubbleTint,
  });

  static const light = AeroColors(
    isDark: false,
    textPrimary: Color(0xFF0B3C5D),
    textSecondary: Color(0xB30B3C5D),
    border: Color(0x2E0B3C5D),
    primary: Color(0xFF1FA463),
    onPrimary: Color(0xFFFFFFFF),
    playIcon: Color(0xFF0B5FD8),
    glassBorder: Color(0xB3FFFFFF),
    glassFill: [Color(0xB8FFFFFF), Color(0x73FFFFFF)],
    glassFillActive: [Color(0xCCEFFBE3), Color(0x80C9EBA6)],
    panelBlur: [Color(0x55FFFFFF), Color(0x1FFFFFFF)],
    panelSolid: [Color(0xE6F4FBFD), Color(0xCCE3F4F8)],
    chipFill: Color(0x99FFFFFF),
    placeholder: Color(0x99FFFFFF),
    shadow: Color(0x1F0B5C80),
    shadowStrong: Color(0x33062E7A),
    sky: [Color(0xFFC4EEF4), Color(0xFFF2FCFA), Color(0xFFDDF4C9)],
    glow: Color(0xFFFFFFFF),
    ribbonA: Color(0xFF2DB5D6),
    ribbonB: Color(0xFF3FB8D6),
    ribbonC: Color(0xFF6DB83A),
    ribbonAlpha: 1.0,
    bubbleTint: Color(0xFF3FB8D6),
  );

  static const dark = AeroColors(
    isDark: true,
    textPrimary: Color(0xFFEAF6FB),
    textSecondary: Color(0xB3EAF6FB),
    border: Color(0x33FFFFFF),
    primary: Color(0xFF7BE35B),
    onPrimary: Color(0xFF062033),
    playIcon: Color(0xFF0A2A4A),
    glassBorder: Color(0x2EFFFFFF),
    glassFill: [Color(0x26FFFFFF), Color(0x0FFFFFFF)],
    glassFillActive: [Color(0x407BE35B), Color(0x1A7BE35B)],
    panelBlur: [Color(0x2EFFFFFF), Color(0x0FFFFFFF)],
    panelSolid: [Color(0xF2123352), Color(0xF20C2339)],
    chipFill: Color(0x26FFFFFF),
    placeholder: Color(0x26FFFFFF),
    shadow: Color(0x66000000),
    shadowStrong: Color(0x80000000),
    sky: [Color(0xFF061A33), Color(0xFF0A2E4F), Color(0xFF0B3B3D)],
    glow: Color(0x6622D3EE),
    ribbonA: Color(0xFF22D3EE),
    ribbonB: Color(0xFF38BDF8),
    ribbonC: Color(0xFF7BE35B),
    ribbonAlpha: 0.8,
    bubbleTint: Color(0xFF22D3EE),
  );

  static Color _tuneHsl(
    Color base, {
    required double minLight,
    required double maxLight,
    required double minSat,
    required double maxSat,
  }) {
    final hsl = HSLColor.fromColor(base);
    return hsl
        .withLightness(hsl.lightness.clamp(minLight, maxLight))
        .withSaturation(hsl.saturation.clamp(minSat, maxSat))
        .toColor();
  }

  /// Genera una variante Frutiger Aero a partir de la paleta de una portada,
  /// manteniendo el contraste de texto y controles en modo claro y oscuro.
  factory AeroColors.fromPalette(
    ArtworkPalette palette, {
    required bool isDark,
  }) {
    final base = isDark ? dark : light;
    final dom = palette.dominant;
    final vib = palette.vibrant;
    final sec = palette.secondary;

    if (palette.isMonochrome) {
      if (isDark) {
        const silverAccent = Color(0xFF93C5FD);
        return AeroColors(
          isDark: true,
          textPrimary: base.textPrimary,
          textSecondary: base.textSecondary,
          border: base.border,
          primary: silverAccent,
          onPrimary: const Color(0xFF0B192C),
          playIcon: const Color(0xFF0F233C),
          glassBorder: base.glassBorder,
          glassFill: base.glassFill,
          glassFillActive: [
            silverAccent.withValues(alpha: 0.25),
            silverAccent.withValues(alpha: 0.10),
          ],
          panelBlur: base.panelBlur,
          panelSolid: const [Color(0xF2152336), Color(0xF20D1726)],
          chipFill: base.chipFill,
          placeholder: base.placeholder,
          shadow: base.shadow,
          shadowStrong: base.shadowStrong,
          sky: const [
            Color(0xFF0B1320),
            Color(0xFF162436),
            Color(0xFF1B2B3A),
          ],
          glow: const Color(0x55BAE6FD),
          ribbonA: const Color(0xFF7DD3FC),
          ribbonB: const Color(0xFFCBD5E1),
          ribbonC: const Color(0xFF93C5FD),
          ribbonAlpha: 0.72,
          bubbleTint: const Color(0xFFBAE6FD),
        );
      }

      const slateAccent = Color(0xFF1D6FA5);
      return AeroColors(
        isDark: false,
        textPrimary: base.textPrimary,
        textSecondary: base.textSecondary,
        border: base.border,
        primary: slateAccent,
        onPrimary: Colors.white,
        playIcon: const Color(0xFF0E4D78),
        glassBorder: base.glassBorder,
        glassFill: base.glassFill,
        glassFillActive: [
          slateAccent.withValues(alpha: 0.20),
          slateAccent.withValues(alpha: 0.08),
        ],
        panelBlur: base.panelBlur,
        panelSolid: base.panelSolid,
        chipFill: base.chipFill,
        placeholder: base.placeholder,
        shadow: base.shadow,
        shadowStrong: base.shadowStrong,
        sky: const [
          Color(0xFFD6E6F2),
          Color(0xFFF5FAFD),
          Color(0xFFE2ECF4),
        ],
        glow: Colors.white,
        ribbonA: const Color(0xFF5FA8D3),
        ribbonB: const Color(0xFF8ECAE6),
        ribbonC: const Color(0xFF76B5C5),
        ribbonAlpha: 0.9,
        bubbleTint: const Color(0xFF6BB5D8),
      );
    }

    if (isDark) {
      final primary = _tuneHsl(
        vib,
        minLight: 0.64,
        maxLight: 0.78,
        minSat: 0.65,
        maxSat: 0.92,
      );
      final onPrimary = _tuneHsl(
        dom,
        minLight: 0.10,
        maxLight: 0.16,
        minSat: 0.45,
        maxSat: 0.75,
      );
      final skyTop = _tuneHsl(
        dom,
        minLight: 0.09,
        maxLight: 0.13,
        minSat: 0.45,
        maxSat: 0.70,
      );
      final skyMid = _tuneHsl(
        vib,
        minLight: 0.12,
        maxLight: 0.17,
        minSat: 0.45,
        maxSat: 0.72,
      );
      final skyBottom = _tuneHsl(
        sec,
        minLight: 0.11,
        maxLight: 0.16,
        minSat: 0.40,
        maxSat: 0.68,
      );
      final ribbonA = _tuneHsl(
        dom,
        minLight: 0.54,
        maxLight: 0.66,
        minSat: 0.70,
        maxSat: 0.92,
      );
      final ribbonB = _tuneHsl(
        vib,
        minLight: 0.60,
        maxLight: 0.72,
        minSat: 0.75,
        maxSat: 0.95,
      );
      final ribbonC = _tuneHsl(
        sec,
        minLight: 0.58,
        maxLight: 0.70,
        minSat: 0.70,
        maxSat: 0.92,
      );

      return AeroColors(
        isDark: true,
        textPrimary: base.textPrimary,
        textSecondary: base.textSecondary,
        border: base.border,
        primary: primary,
        onPrimary: onPrimary,
        playIcon: onPrimary,
        glassBorder: base.glassBorder,
        glassFill: base.glassFill,
        glassFillActive: [
          primary.withValues(alpha: 0.28),
          vib.withValues(alpha: 0.12),
        ],
        panelBlur: base.panelBlur,
        panelSolid: [
          Color.lerp(base.panelSolid[0], skyMid, 0.45)!,
          Color.lerp(base.panelSolid[1], skyTop, 0.45)!,
        ],
        chipFill: base.chipFill,
        placeholder: base.placeholder,
        shadow: base.shadow,
        shadowStrong: base.shadowStrong,
        sky: [skyTop, skyMid, skyBottom],
        glow: ribbonB.withValues(alpha: 0.42),
        ribbonA: ribbonA,
        ribbonB: ribbonB,
        ribbonC: ribbonC,
        ribbonAlpha: 0.84,
        bubbleTint: ribbonB,
      );
    }

    final primary = _tuneHsl(
      vib,
      minLight: 0.33,
      maxLight: 0.45,
      minSat: 0.58,
      maxSat: 0.88,
    );
    final playIcon = _tuneHsl(
      dom,
      minLight: 0.30,
      maxLight: 0.42,
      minSat: 0.62,
      maxSat: 0.90,
    );
    final skyTop = _tuneHsl(
      dom,
      minLight: 0.87,
      maxLight: 0.92,
      minSat: 0.42,
      maxSat: 0.65,
    );
    final skyMid = _tuneHsl(
      vib,
      minLight: 0.94,
      maxLight: 0.97,
      minSat: 0.30,
      maxSat: 0.50,
    );
    final skyBottom = _tuneHsl(
      sec,
      minLight: 0.88,
      maxLight: 0.93,
      minSat: 0.40,
      maxSat: 0.62,
    );
    final ribbonA = _tuneHsl(
      dom,
      minLight: 0.48,
      maxLight: 0.58,
      minSat: 0.65,
      maxSat: 0.86,
    );
    final ribbonB = _tuneHsl(
      vib,
      minLight: 0.50,
      maxLight: 0.62,
      minSat: 0.68,
      maxSat: 0.90,
    );
    final ribbonC = _tuneHsl(
      sec,
      minLight: 0.48,
      maxLight: 0.60,
      minSat: 0.65,
      maxSat: 0.86,
    );

    return AeroColors(
      isDark: false,
      textPrimary: base.textPrimary,
      textSecondary: base.textSecondary,
      border: base.border,
      primary: primary,
      onPrimary: Colors.white,
      playIcon: playIcon,
      glassBorder: base.glassBorder,
      glassFill: base.glassFill,
      glassFillActive: [
        primary.withValues(alpha: 0.22),
        vib.withValues(alpha: 0.10),
      ],
      panelBlur: base.panelBlur,
      panelSolid: [
        Color.lerp(base.panelSolid[0], skyMid, 0.35)!,
        Color.lerp(base.panelSolid[1], skyTop, 0.35)!,
      ],
      chipFill: base.chipFill,
      placeholder: base.placeholder,
      shadow: base.shadow,
      shadowStrong: base.shadowStrong,
      sky: [skyTop, skyMid, skyBottom],
      glow: Color.lerp(Colors.white, ribbonB, 0.22)!,
      ribbonA: ribbonA,
      ribbonB: ribbonB,
      ribbonC: ribbonC,
      ribbonAlpha: 0.96,
      bubbleTint: ribbonB,
    );
  }

  static List<Color> _lerpList(List<Color> a, List<Color> b, double t) {
    final count = a.length < b.length ? a.length : b.length;
    return [
      for (var i = 0; i < count; i++) Color.lerp(a[i], b[i], t)!,
    ];
  }

  static AeroColors lerp(AeroColors a, AeroColors b, double t) {
    if (t <= 0.0) return a;
    if (t >= 1.0) return b;
    return AeroColors(
      isDark: t < 0.5 ? a.isDark : b.isDark,
      textPrimary: Color.lerp(a.textPrimary, b.textPrimary, t)!,
      textSecondary: Color.lerp(a.textSecondary, b.textSecondary, t)!,
      border: Color.lerp(a.border, b.border, t)!,
      primary: Color.lerp(a.primary, b.primary, t)!,
      onPrimary: Color.lerp(a.onPrimary, b.onPrimary, t)!,
      playIcon: Color.lerp(a.playIcon, b.playIcon, t)!,
      glassBorder: Color.lerp(a.glassBorder, b.glassBorder, t)!,
      glassFill: _lerpList(a.glassFill, b.glassFill, t),
      glassFillActive: _lerpList(a.glassFillActive, b.glassFillActive, t),
      panelBlur: _lerpList(a.panelBlur, b.panelBlur, t),
      panelSolid: _lerpList(a.panelSolid, b.panelSolid, t),
      chipFill: Color.lerp(a.chipFill, b.chipFill, t)!,
      placeholder: Color.lerp(a.placeholder, b.placeholder, t)!,
      shadow: Color.lerp(a.shadow, b.shadow, t)!,
      shadowStrong: Color.lerp(a.shadowStrong, b.shadowStrong, t)!,
      sky: _lerpList(a.sky, b.sky, t),
      glow: Color.lerp(a.glow, b.glow, t)!,
      ribbonA: Color.lerp(a.ribbonA, b.ribbonA, t)!,
      ribbonB: Color.lerp(a.ribbonB, b.ribbonB, t)!,
      ribbonC: Color.lerp(a.ribbonC, b.ribbonC, t)!,
      ribbonAlpha: a.ribbonAlpha + (b.ribbonAlpha - a.ribbonAlpha) * t,
      bubbleTint: Color.lerp(a.bubbleTint, b.bubbleTint, t)!,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AeroColors &&
        other.isDark == isDark &&
        other.primary == primary &&
        other.playIcon == playIcon &&
        other.ribbonA == ribbonA &&
        other.ribbonB == ribbonB &&
        other.ribbonC == ribbonC &&
        other.glow == glow &&
        other.sky[0] == sky[0] &&
        other.sky[1] == sky[1] &&
        other.sky[2] == sky[2];
  }

  @override
  int get hashCode => Object.hash(
        isDark,
        primary,
        playIcon,
        ribbonA,
        ribbonB,
        ribbonC,
        glow,
        sky[0],
        sky[1],
        sky[2],
      );
}

class AeroColorsTween extends Tween<AeroColors> {
  AeroColorsTween({required super.begin, required super.end});

  @override
  AeroColors lerp(double t) => AeroColors.lerp(begin!, end!, t);
}

/// Permite sobrescribir localmente la paleta Aero (por ejemplo, según portada).
class AeroThemeScope extends InheritedWidget {
  final AeroColors colors;

  const AeroThemeScope({
    super.key,
    required this.colors,
    required super.child,
  });

  static AeroColors? of(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<AeroThemeScope>()
        ?.colors;
  }

  @override
  bool updateShouldNotify(covariant AeroThemeScope oldWidget) =>
      oldWidget.colors != colors;
}

/// Interpola suavemente los colores Aero y el color primario de Material
/// cuando cambia la paleta de portada o se activan/desactivan los colores dinámicos.
class DynamicAeroScope extends StatefulWidget {
  final ArtworkPalette? palette;
  final Widget child;
  final Duration duration;

  const DynamicAeroScope({
    super.key,
    required this.palette,
    required this.child,
    this.duration = const Duration(milliseconds: 520),
  });

  @override
  State<DynamicAeroScope> createState() => _DynamicAeroScopeState();
}

class _DynamicAeroScopeState extends State<DynamicAeroScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late AeroColorsTween _tween;
  late AeroColors _current;
  bool? _isDark;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..addListener(_onTick);
  }

  AeroColors _resolveTarget(ArtworkPalette? palette, bool isDark) {
    return palette == null
        ? (isDark ? AeroColors.dark : AeroColors.light)
        : AeroColors.fromPalette(palette, isDark: isDark);
  }

  void _animateTo(AeroColors target) {
    if (_tween.end == target) return;
    _tween = AeroColorsTween(begin: _current, end: target);
    _controller
      ..value = 0.0
      ..forward();
  }

  void _onTick() {
    final t = Curves.easeOutCubic.transform(_controller.value);
    setState(() {
      _current = _tween.lerp(t);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final target = _resolveTarget(widget.palette, isDark);

    if (_isDark == null) {
      _isDark = isDark;
      _current = target;
      _tween = AeroColorsTween(begin: target, end: target);
      return;
    }

    // Al cambiar entre modo claro y oscuro, ThemeRevealHost ya hace la onda
    // circular; aplicamos la paleta destino al instante para que no quede a medias.
    if (_isDark != isDark) {
      _isDark = isDark;
      _controller.stop();
      _current = target;
      _tween = AeroColorsTween(begin: target, end: target);
      return;
    }

    _animateTo(target);
  }

  @override
  void didUpdateWidget(covariant DynamicAeroScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (oldWidget.palette != widget.palette && _isDark != null) {
      _animateTo(_resolveTarget(widget.palette, _isDark!));
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseTheme = Theme.of(context);
    final colors = _current;

    return AeroThemeScope(
      colors: colors,
      child: Theme(
        data: baseTheme.copyWith(
          colorScheme: baseTheme.colorScheme.copyWith(
            primary: colors.primary,
            onPrimary: colors.onPrimary,
          ),
          iconTheme: IconThemeData(color: colors.textPrimary),
          dividerColor: colors.border,
          appBarTheme: baseTheme.appBarTheme.copyWith(
            foregroundColor: colors.textPrimary,
          ),
        ),
        child: widget.child,
      ),
    );
  }
}

/// Acceso rápido a la paleta según el tema activo: context.aero
extension AeroContext on BuildContext {
  AeroColors get aero =>
      AeroThemeScope.of(this) ??
      (Theme.of(this).brightness == Brightness.dark
          ? AeroColors.dark
          : AeroColors.light);
}

ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? AeroColors.dark : AeroColors.light;

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.isDark ? const Color(0xFF22D3EE) : AppColors.aqua,
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
    ),
    scaffoldBackgroundColor: Colors.transparent,
  );

  return base.copyWith(
    textTheme: GoogleFonts.outfitTextTheme(base.textTheme).apply(
      bodyColor: c.textPrimary,
      displayColor: c.textPrimary,
    ),
    iconTheme: IconThemeData(color: c.textPrimary),
    dividerColor: c.border,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: c.textPrimary,
    ),
  );
}

ThemeData buildLightTheme() => buildTheme(Brightness.light);
ThemeData buildDarkTheme() => buildTheme(Brightness.dark);