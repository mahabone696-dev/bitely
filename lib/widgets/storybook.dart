import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// Painted, whole-app backdrop: a soft sky, a sun (or moon and stars at night), distant rolling hills,
/// a faint paper grain and a gentle vignette. It's drawn once behind every screen (see BitelyApp.builder).
class StorybookBackdrop extends StatelessWidget {
  const StorybookBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final bx = context.bx;
    return Stack(fit: StackFit.expand, children: [
      RepaintBoundary(child: CustomPaint(painter: _BackdropPainter(bx.sky, bx.hills, bx.glow, bx.isDark))),
      child,
    ]);
  }
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.sky, this.hills, this.glow, this.night);
  final List<Color> sky, hills;
  final Color glow;
  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..shader = LinearGradient(colors: sky, begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(r));

    // Sun / moon glow, top right.
    final c = Offset(size.width * 0.9, size.height * 0.022);
    canvas.drawCircle(
        c,
        size.width * 0.55,
        Paint()
          ..shader = RadialGradient(colors: [glow.withValues(alpha: night ? 0.16 : 0.55), glow.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: c, radius: size.width * 0.55)));
    if (night) {
      canvas.drawCircle(c, 15, Paint()..color = const Color(0xFFFFF1C9).withValues(alpha: 0.85));
      canvas.drawCircle(c + const Offset(6, -4), 13, Paint()..color = sky.first); // crescent
      final rnd = math.Random(7);
      for (var i = 0; i < 70; i++) {
        final p = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height * 0.55);
        final s = rnd.nextDouble();
        canvas.drawCircle(p, 0.6 + s * 1.3, Paint()..color = Colors.white.withValues(alpha: 0.25 + s * 0.5));
      }
    } else {
      // Two soft painted clouds.
      _cloud(canvas, Offset(size.width * 0.18, size.height * 0.11), 1.0);
      _cloud(canvas, Offset(size.width * 0.62, size.height * 0.2), 0.7);
    }

    // Rolling hills, far to near.
    for (var i = 0; i < hills.length; i++) {
      final base = size.height * (0.78 + i * 0.07);
      final amp = 26.0 - i * 5;
      final path = Path()..moveTo(0, base);
      for (double x = 0; x <= size.width; x += 8) {
        path.lineTo(x, base - amp * math.sin((x / size.width) * math.pi * (1.4 + i * 0.5) + i * 1.7) - amp * .4);
      }
      path
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = hills[i].withValues(alpha: night ? 0.9 : 0.75));
    }

    // Paper grain: sparse deterministic specks.
    final rnd = math.Random(42);
    final speck = Paint()..color = (night ? Colors.white : const Color(0xFF8A6A43)).withValues(alpha: night ? 0.025 : 0.045);
    for (var i = 0; i < 900; i++) {
      canvas.drawCircle(Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height), 0.6 + rnd.nextDouble() * 0.8, speck);
    }

    // Vignette.
    canvas.drawRect(
        r,
        Paint()
          ..shader = RadialGradient(
            radius: 1.05,
            colors: [Colors.transparent, (night ? Colors.black : const Color(0xFF6E4E25)).withValues(alpha: night ? 0.35 : 0.10)],
            stops: const [0.62, 1],
          ).createShader(r));
  }

  void _cloud(Canvas canvas, Offset o, double s) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    for (final (dx, dy, rr) in [(0.0, 0.0, 26.0), (30.0, -10.0, 30.0), (62.0, 0.0, 24.0), (30.0, 10.0, 26.0)]) {
      canvas.drawCircle(o + Offset(dx * s, dy * s), rr * s, p);
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter o) => o.night != night || o.sky != sky;
}

/// Decorative scenery for painted hero panels: glow, layered hills and a few sparkles.
class HeroScenery extends CustomPainter {
  const HeroScenery({this.seed = 3, this.hills = true});
  final int seed;
  final bool hills;
  @override
  void paint(Canvas canvas, Size size) {
    final glowC = Offset(size.width * 0.85, size.height * 0.12);
    final gr = size.width * 0.5;
    canvas.drawCircle(
        glowC,
        gr,
        Paint()
          ..shader = RadialGradient(colors: [const Color(0xFFFFE3A0).withValues(alpha: 0.38), const Color(0x00FFE3A0)])
              .createShader(Rect.fromCircle(center: glowC, radius: gr)));
    if (hills) {
      const layers = [Color(0x1FFFFFFF), Color(0x24203A2A), Color(0x2E10241A)];
      for (var i = 0; i < layers.length; i++) {
        final base = size.height * (0.80 + i * 0.07);
        final amp = 16.0 - i * 3;
        final path = Path()..moveTo(0, base);
        for (double x = 0; x <= size.width; x += 6) {
          path.lineTo(x, base - amp * math.sin((x / size.width) * math.pi * (1.2 + i * 0.6) + seed + i));
        }
        path
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(path, Paint()..color = layers[i]);
      }
    }
    final rnd = math.Random(seed);
    for (var i = 0; i < 9; i++) {
      final p = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height * 0.6);
      paintSparkle(canvas, p, 2.5 + rnd.nextDouble() * 4, Colors.white.withValues(alpha: 0.35 + rnd.nextDouble() * 0.35));
    }
  }

  @override
  bool shouldRepaint(HeroScenery o) => o.seed != seed || o.hills != hills;
}

/// Four-point twinkle.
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

/// Small sparkle widget for accents next to titles.
class Sparkle extends StatelessWidget {
  const Sparkle({super.key, this.size = 12, this.color});
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: _SparklePainter(color ?? (context.bx.isDark ? C.lamp : C.proGoldDeep)));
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
