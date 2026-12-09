import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// Whole-app backdrop: Eve's hand-painted scene (dawn meadow by day, starlit night in dark mode), drawn once
/// behind every route (see BitelyApp.builder), with a soft scrim so text and parchment cards stay readable.
class StorybookBackdrop extends StatelessWidget {
  const StorybookBackdrop({super.key, required this.child});
  final Widget child;

  static const dayAsset = 'assets/art/bg_day.jpg';
  static const nightAsset = 'assets/art/bg_night.jpg';

  @override
  Widget build(BuildContext context) {
    final night = context.bx.isDark;
    return Stack(fit: StackFit.expand, children: [
      RepaintBoundary(
        child: Stack(fit: StackFit.expand, children: [
          ColoredBox(color: night ? C.night950 : C.mist100),
          Image.asset(
            night ? nightAsset : dayAsset,
            fit: BoxFit.cover,
            alignment: Alignment.bottomCenter,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
          ),
          // Readability scrim: heavier at the top where headers sit, lighter over the painted middle.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: night
                    ? const [Color(0x99101436), Color(0x660E1230), Color(0x4D0E1230), Color(0x800B0E26)]
                    : const [Color(0xB3FFF8E8), Color(0x80FFF8E8), Color(0x4DFFF8E8), Color(0x73FFF8E8)],
                stops: const [0, 0.3, 0.65, 1],
              ),
            ),
          ),
        ]),
      ),
      child,
    ]);
  }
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
