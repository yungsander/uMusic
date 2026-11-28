import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../core/theme/app_theme.dart';

/// Una burbuja: posición como proporción de la pantalla (0 a 1) y diámetro en px.
class BubbleSpec {
  final double x;
  final double y;
  final double size;
  final double opacity;
  const BubbleSpec(this.x, this.y, this.size, {this.opacity = 1});
}

/// Edita esta lista para cambiar las burbujas.
const List<BubbleSpec> kBubbles = [
  BubbleSpec(0.82, 0.12, 46),
  BubbleSpec(0.92, 0.22, 18),
  BubbleSpec(0.14, 0.30, 28),
  BubbleSpec(0.70, 0.55, 64),
  BubbleSpec(0.10, 0.78, 38),
  BubbleSpec(0.85, 0.88, 22),
];

/// Fondo de ondas con burbujas encima (cambia según el tema).
class AeroBackground extends StatelessWidget {
  final List<BubbleSpec> bubbles;
  const AeroBackground({super.key, this.bubbles = kBubbles});

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(painter: _WavePainter(c), size: Size.infinite),
        ),
        CustomPaint(painter: _BubblePainter(bubbles, c)),
      ],
    );
  }
}

class _BubblePainter extends CustomPainter {
  final List<BubbleSpec> bubbles;
  final AeroColors c;
  const _BubblePainter(this.bubbles, this.c);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 400;
    final k = c.isDark ? 0.6 : 1.0;

    for (final b in bubbles) {
      final center = Offset(size.width * b.x, size.height * b.y);
      final r = b.size * scale / 2;
      final rect = Rect.fromCircle(center: center, radius: r);
      final o = b.opacity * k;

      // Cuerpo casi transparente, más claro hacia el borde
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0x00FFFFFF),
              c.bubbleTint.withValues(alpha: 0.10 * o),
              Color.fromRGBO(255, 255, 255, 0.45 * o),
            ],
            stops: const [0.0, 0.75, 1.0],
          ).createShader(rect),
      );

      // Borde
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Color.fromRGBO(255, 255, 255, 0.85 * o),
      );

      // Brillo principal arriba a la izquierda
      canvas.drawOval(
        Rect.fromCenter(
          center: center.translate(-r * 0.38, -r * 0.42),
          width: r * 0.5,
          height: r * 0.28,
        ),
        Paint()..color = Color.fromRGBO(255, 255, 255, 0.9 * o),
      );

      // Reflejo suave abajo a la derecha
      canvas.drawArc(
        rect.deflate(r * 0.14),
        0.15,
        0.9,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.08
          ..strokeCap = StrokeCap.round
          ..color = Color.fromRGBO(255, 255, 255, 0.55 * o),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BubblePainter oldDelegate) =>
      oldDelegate.bubbles != bubbles || oldDelegate.c != c;
}

/// Una cinta: dos bordes (curvas de Bézier con 4 puntos, en proporciones 0 a 1)
/// y muchas líneas finas interpoladas entre ellos.
class _Ribbon {
  final List<Offset> a;
  final List<Offset> b;
  final int colorIndex; // 0, 1 o 2: ribbonA, ribbonB, ribbonC
  final int lines;
  const _Ribbon(this.a, this.b, this.colorIndex, {this.lines = 90});
}

class _WavePainter extends CustomPainter {
  final AeroColors c;
  const _WavePainter(this.c);

  static const List<_Ribbon> _ribbons = [
    // Cinta grande, a lo largo del lado izquierdo
    _Ribbon(
      [Offset(-0.10, -0.05), Offset(-0.15, 0.45), Offset(0.20, 0.95), Offset(1.15, 1.00)],
      [Offset(0.30, -0.05), Offset(-0.05, 0.40), Offset(0.30, 0.85), Offset(1.15, 0.90)],
      0,
    ),
    // Cinta interior, rodea la zona luminosa
    _Ribbon(
      [Offset(0.55, -0.05), Offset(0.05, 0.20), Offset(0.15, 0.75), Offset(0.85, 1.10)],
      [Offset(1.10, 0.15), Offset(0.40, 0.15), Offset(0.25, 0.70), Offset(1.10, 0.95)],
      1,
    ),
    // Cinta verde, más fina
    _Ribbon(
      [Offset(0.80, -0.05), Offset(0.20, 0.15), Offset(0.10, 0.60), Offset(0.60, 1.10)],
      [Offset(0.95, -0.05), Offset(0.30, 0.20), Offset(0.20, 0.65), Offset(0.75, 1.10)],
      2,
      lines: 60,
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;

    // Base del fondo
    canvas.drawRect(
      full,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: c.sky,
          stops: const [0.0, 0.55, 1.0],
        ).createShader(full),
    );

    // Zona luminosa a la derecha
    canvas.drawRect(
      full,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.7, 0.1),
          radius: 0.8,
          colors: [c.glow, c.glow.withValues(alpha: 0)],
        ).createShader(full),
    );

    final colors = [c.ribbonA, c.ribbonB, c.ribbonC];
    Offset scale(Offset o) => Offset(o.dx * size.width, o.dy * size.height);

    for (final r in _ribbons) {
      for (var i = 0; i < r.lines; i++) {
        final t = i / (r.lines - 1);
        final p = List.generate(
          4,
          (k) => scale(Offset.lerp(r.a[k], r.b[k], t)!),
        );

        // Más opacas en los bordes de la cinta, casi transparentes al centro
        final edge = (2 * t - 1).abs();
        final alpha = (0.10 + 0.40 * edge * edge) * c.ribbonAlpha;

        final path = Path()
          ..moveTo(p[0].dx, p[0].dy)
          ..cubicTo(p[1].dx, p[1].dy, p[2].dx, p[2].dy, p[3].dx, p[3].dy);

        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..isAntiAlias = true
            ..color = colors[r.colorIndex].withValues(alpha: alpha),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter oldDelegate) => oldDelegate.c != c;
}

/// Scaffold con el fondo Aero detrás.
class AeroScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? bottomNavigationBar;

  const AeroScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.bottomNavigationBar,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(
          child: RepaintBoundary(child: AeroBackground()),
        ),
        Scaffold(
          backgroundColor: Colors.transparent,
          appBar: appBar,
          body: body,
          bottomNavigationBar: bottomNavigationBar,
        ),
      ],
    );
  }
}

/// Panel de vidrio. Con blur: false es más liviano.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool blur;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 24,
    this.blur = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final shape = BorderRadius.circular(radius);

    final panel = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: shape,
        border: Border.all(color: c.border),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: blur ? c.panelBlur : c.panelSolid,
        ),
      ),
      child: child,
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(
            color: c.shadowStrong,
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: blur
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: panel,
              )
            : panel,
      ),
    );
  }
}

/// Marco común de los paneles inferiores (bottom sheets).
class GlassSheetFrame extends StatelessWidget {
  final Widget child;
  const GlassSheetFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: GlassCard(
          blur: false,
          radius: 28,
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    );
  }
}

/// Fila de vidrio sin desenfoque (rápida en listas) con efecto al presionar.
class GlassTile extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool highlighted;
  final double radius;
  final EdgeInsetsGeometry padding;

  const GlassTile({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.highlighted = false,
    this.radius = 22,
    this.padding = const EdgeInsets.all(10),
  });

  @override
  State<GlassTile> createState() => _GlassTileState();
}

class _GlassTileState extends State<GlassTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final hl = widget.highlighted;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: widget.padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(
              color: hl ? c.primary.withValues(alpha: 0.7) : c.glassBorder,
              width: hl ? 1.5 : 1,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: hl ? c.glassFillActive : c.glassFill,
            ),
            boxShadow: [
              BoxShadow(
                color: c.shadow,
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}