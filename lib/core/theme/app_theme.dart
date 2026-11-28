import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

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
}

/// Acceso rápido a la paleta según el tema activo: context.aero
extension AeroContext on BuildContext {
  AeroColors get aero => Theme.of(this).brightness == Brightness.dark
      ? AeroColors.dark
      : AeroColors.light;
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