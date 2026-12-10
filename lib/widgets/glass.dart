import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// Whole-app backdrop: deep charcoal with a very subtle vertical gradient and two faint accent glows,
/// drawn once behind every route (screens are transparent).
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        const RepaintBoundary(child: CustomPaint(painter: _BackdropPainter())),
        child,
      ]);
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [C.bgTop, C.bg, C.bgBottom],
            stops: [0, 0.45, 1],
          ).createShader(r));
    void glow(Offset c, double radius, Color color) => canvas.drawCircle(
        c,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: radius)));
    glow(Offset(size.width * 0.92, size.height * 0.10), size.width * 0.75, C.teal.withValues(alpha: 0.045));
    glow(Offset(size.width * 0.05, size.height * 0.42), size.width * 0.8, C.lime.withValues(alpha: 0.03));
    glow(Offset(size.width * 0.8, size.height * 0.95), size.width * 0.7, C.purple.withValues(alpha: 0.035));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Soft neon glows inside hero glass panels (accent bloom in a corner, a cooler one opposite).
class GlowScenery extends CustomPainter {
  const GlowScenery({this.seed = 3, this.accent = C.lime, this.secondary = C.teal, this.intensity = 1});
  final int seed;
  final Color accent, secondary;
  final double intensity;
  @override
  void paint(Canvas canvas, Size size) {
    final flip = seed.isOdd;
    void glow(Offset c, double radius, Color color) => canvas.drawCircle(
        c,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: radius)));
    final m = math.max(size.width, size.height);
    glow(Offset(flip ? size.width * 0.1 : size.width * 0.95, -size.height * 0.1), m * 0.7, accent.withValues(alpha: 0.10 * intensity));
    glow(Offset(flip ? size.width * 0.95 : size.width * 0.05, size.height * 1.05), m * 0.6, secondary.withValues(alpha: 0.07 * intensity));
    // Hairline top highlight: the "lit edge" of glass.
    canvas.drawLine(Offset(size.width * 0.12, 0.5), Offset(size.width * 0.88, 0.5), Paint()
      ..shader = LinearGradient(colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.18), Colors.white.withValues(alpha: 0)])
          .createShader(Rect.fromLTWH(0, 0, size.width, 1))
      ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(GlowScenery o) => o.seed != seed || o.accent != accent || o.intensity != intensity;
}

/// Four-point glint.
void paintSparkle(Canvas canvas, Offset c, double r, Color color) {
  final p = Path()
    ..moveTo(c.dx, c.dy - r)
    ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
    ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
    ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
    ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
    ..close();
  canvas.drawPath(p, Paint()..color = color);
}

/// Small neon glint for accents next to titles.
class Sparkle extends StatelessWidget {
  const Sparkle({super.key, this.size = 12, this.color});
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _SparklePainter(color ?? C.lime));
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    paintSparkle(canvas, size.center(Offset.zero), size.width / 2, color);
    paintSparkle(canvas, Offset(size.width * 0.95, size.height * 0.1), size.width / 6, color.withValues(alpha: 0.7));
  }

  @override
  bool shouldRepaint(_SparklePainter o) => o.color != color;
}

/// Frosted panel with real backdrop blur – for floating chrome only (nav bar, sheets, overlays).
class FrostedGlass extends StatelessWidget {
  const FrostedGlass({super.key, required this.child, this.radius = 28, this.fill = const Color(0xB3121519), this.sigma = 22, this.border = C.glassBorder});
  final Widget child;
  final double radius, sigma;
  final Color fill, border;
  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: br,
      child: BackdropFilter(
        filter: glassBlur(sigma),
        child: DecoratedBox(
          decoration: BoxDecoration(color: fill, borderRadius: br, border: Border.all(color: border)),
          child: child,
        ),
      ),
    );
  }
}

/// Neon glow shadow list for an accent colour.
List<BoxShadow> neonGlow(Color c, {double strength = 1, double blur = 18}) => [
      BoxShadow(color: c.withValues(alpha: 0.35 * strength), blurRadius: blur, spreadRadius: -2),
      BoxShadow(color: c.withValues(alpha: 0.18 * strength), blurRadius: blur * 2.2, spreadRadius: -4),
    ];
