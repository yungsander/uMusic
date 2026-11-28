import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../core/theme/theme_controller.dart';

/// Envuelve la app y anima el cambio de tema con un círculo que se expande.
class ThemeRevealHost extends StatefulWidget {
  final Widget child;
  const ThemeRevealHost({super.key, required this.child});

  @override
  State<ThemeRevealHost> createState() => _ThemeRevealHostState();
}

class _ThemeRevealHostState extends State<ThemeRevealHost>
    with SingleTickerProviderStateMixin {
  final GlobalKey _boundaryKey = GlobalKey();
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  late final ThemeController _controller;

  ui.Image? _snapshot;
  Offset _origin = Offset.zero;

  @override
  void initState() {
    super.initState();
    _controller = context.read<ThemeController>();
    _controller.attachReveal(_run);
  }

  @override
  void dispose() {
    _controller.detachReveal();
    _anim.dispose();
    _snapshot?.dispose();
    super.dispose();
  }

  Future<void> _run(Offset origin, VoidCallback apply) async {
    if (_snapshot != null) return; // ya hay una animación en curso

    final boundary =
        _boundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) {
      apply();
      return;
    }

    final dpr = MediaQuery.devicePixelRatioOf(context);
    ui.Image image;
    try {
      image = await boundary.toImage(pixelRatio: dpr);
    } catch (_) {
      apply();
      return;
    }
    if (!mounted) {
      image.dispose();
      return;
    }

    // 1) Se muestra la foto del tema actual encima de todo
    setState(() {
      _snapshot = image;
      _origin = origin;
    });

    // 2) Debajo cambia el tema al instante
    apply();

    // 3) El círculo se expande y deja ver el tema nuevo
    await _anim.forward(from: 0);
    if (!mounted) return;

    final old = _snapshot;
    setState(() => _snapshot = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  double _maxRadius(Size size, Offset o) {
    final corners = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ];
    return corners.map((c) => (c - o).distance).reduce(math.max);
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(key: _boundaryKey, child: widget.child),
        if (snapshot != null)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _anim,
                builder: (context, _) {
                  final size = MediaQuery.sizeOf(context);
                  final t = Curves.easeInOutCubic.transform(_anim.value);
                  final radius = _maxRadius(size, _origin) * t;
                  return ClipPath(
                    clipper: _HoleClipper(_origin, radius),
                    child: RawImage(image: snapshot, fit: BoxFit.fill),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// Recorta la pantalla dejando un agujero circular que va creciendo.
class _HoleClipper extends CustomClipper<Path> {
  final Offset center;
  final double radius;
  _HoleClipper(this.center, this.radius);

  @override
  Path getClip(Size size) {
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addOval(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldReclip(_HoleClipper old) =>
      old.radius != radius || old.center != center;
}