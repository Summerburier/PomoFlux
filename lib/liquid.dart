import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// A narrow curved specular edge. Paints over the existing backdrop blur
/// without distorting the glyphs or rebuilding the tabs on pointer motion.
class LiquidSurface extends StatefulWidget {
  final Widget child;
  final bool enabled, dark;
  final double radius;
  const LiquidSurface({
    super.key,
    required this.enabled,
    required this.dark,
    required this.radius,
    required this.child,
  });
  @override
  State<LiquidSurface> createState() => _LiquidSurfaceState();
}

class _LiquidSurfaceState extends State<LiquidSurface> {
  final light = ValueNotifier<Offset?>(null);
  @override
  void dispose() {
    light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return MouseRegion(
      onHover: (e) => light.value = e.localPosition,
      onExit: (_) => light.value = null,
      child: CustomPaint(
        foregroundPainter: _Lens(light, widget.dark, widget.radius),
        child: widget.child,
      ),
    );
  }
}

class _Lens extends CustomPainter {
  final ValueNotifier<Offset?> light;
  final bool dark;
  final double radius;
  _Lens(this.light, this.dark, this.radius) : super(repaint: light);
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final area = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      area,
      Radius.circular(radius),
    ).scaleRadii();
    final p = Paint();
    final pos = light.value ?? Offset(size.width * .21, 0);
    final x = pos.dx.clamp(0.0, size.width);
    final shine = Colors.white.withValues(alpha: dark ? .29 : .88);
    final edge = Colors.white.withValues(alpha: dark ? .045 : .22);
    final shade = Colors.black.withValues(alpha: dark ? .2 : .07);
    canvas.save();
    canvas.clipRRect(shape);
    // The bevel changes polarity on opposite sides of the lens.
    p.shader = ui.Gradient.linear(
      Offset(0, 0),
      Offset(0, size.height),
      [edge, Colors.transparent, Colors.transparent, shade, edge],
      const [0, .13, .83, .98, 1],
    );
    canvas.drawRRect(shape, p);
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..shader = ui.Gradient.linear(
        Offset(x - size.width * .35, 0),
        Offset(x + size.width * .67, size.height),
        [edge, shine, edge, Colors.transparent, shine, edge],
        const [0, .25, .45, .58, .86, 1],
      );
    canvas.drawRRect(shape.deflate(.65), p);
    p
      ..strokeWidth = 3.5
      ..shader = ui.Gradient.radial(
        Offset(x, pos.dy < size.height / 2 ? 0 : size.height),
        size.height * 1.3,
        [Colors.white.withValues(alpha: dark ? .085 : .34), Colors.transparent],
      );
    canvas.drawRRect(shape.deflate(2.2), p);
    if (light.value != null) {
      p
        ..style = PaintingStyle.fill
        ..shader = ui.Gradient.radial(pos, size.height * 1.4, [
          const Color(0x216f9fff),
          Colors.transparent,
        ]);
      canvas.drawRRect(shape, p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Lens old) =>
      dark != old.dark || radius != old.radius || light != old.light;
}
