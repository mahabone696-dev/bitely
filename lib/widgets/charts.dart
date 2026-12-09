import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'common.dart';
import 'storybook.dart';

/// Animated progress "orb": a glowing aura arc around a softly lit sphere, with a twinkle at the tip.
/// With [fill] the orb also fills like a potion to the same level, so progress reads twice.
class GradientRing extends StatelessWidget {
  const GradientRing({
    super.key,
    required this.fraction,
    this.diameter = 200,
    this.stroke = 18,
    this.colors = Brushes.ring,
    this.track,
    this.child,
    this.glow = 1.5,
    this.fill = false,
  });
  final double fraction, diameter, stroke, glow;
  final List<Color> colors;
  final Color? track;
  final Widget? child;
  final bool fill;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: diameter,
        height: diameter,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: fraction.clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 1000),
          curve: Curves.easeOutCubic,
          builder: (_, f, c) => CustomPaint(
            painter: _OrbPainter(f, stroke, colors, track ?? context.cs.surfaceContainerHighest, glow, context.bx.glow, fill),
            child: Center(child: c),
          ),
          child: child,
        ),
      );
}

class _OrbPainter extends CustomPainter {
  _OrbPainter(this.f, this.stroke, this.colors, this.track, this.glow, this.light, this.fill);
  final double f, stroke, glow;
  final List<Color> colors;
  final Color track, light;
  final bool fill;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final c = size.center(Offset.zero);
    final inner = size.width / 2 - stroke * 1.15;

    // Soft lit sphere.
    canvas.drawCircle(
        c,
        inner,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.25, -0.35),
            colors: [light.withValues(alpha: 0.30), colors[colors.length > 2 ? 2 : 0].withValues(alpha: 0.10), Colors.transparent],
            stops: const [0, 0.65, 1],
          ).createShader(Rect.fromCircle(center: c, radius: inner)));
    if (fill && f > 0) {
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: inner)));
      final top = c.dy + inner - inner * 2 * f;
      final wave = Path()..moveTo(c.dx - inner, top);
      for (double x = -inner; x <= inner; x += 4) {
        wave.lineTo(c.dx + x, top + math.sin(x / inner * math.pi * 2) * 3.5);
      }
      wave
        ..lineTo(c.dx + inner, c.dy + inner)
        ..lineTo(c.dx - inner, c.dy + inner)
        ..close();
      canvas.drawPath(
          wave,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [colors[0].withValues(alpha: 0.34), colors[colors.length > 2 ? 2 : 1].withValues(alpha: 0.26)],
            ).createShader(Rect.fromCircle(center: c, radius: inner)));
      canvas.restore();
    }
    // Glass sheen.
    canvas.drawArc(Rect.fromCircle(center: c, radius: inner * 0.82), math.pi * 1.08, math.pi * 0.42, false, Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = inner * 0.07);

    canvas.drawArc(rect, 0, math.pi * 2, false, Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke);
    if (f <= 0) return;
    final sweep = SweepGradient(colors: colors, transform: const GradientRotation(-math.pi / 2));
    // Aura.
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * f, false, Paint()
      ..shader = SweepGradient(colors: colors.map((c) => c.withValues(alpha: 0.6)).toList(), transform: const GradientRotation(-math.pi / 2))
          .createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke * glow
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.55));
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * f, false, Paint()
      ..shader = sweep.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke);
    // Twinkle at the tip.
    final a = -math.pi / 2 + math.pi * 2 * f;
    final tip = c + Offset(math.cos(a), math.sin(a)) * (rect.width / 2);
    canvas.drawCircle(tip, stroke * 0.7, Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.4));
    paintSparkle(canvas, tip, stroke * 0.55, Colors.white);
  }

  @override
  bool shouldRepaint(_OrbPainter o) => o.f != f || o.track != track || o.colors != colors || o.fill != fill || o.light != light;
}

class CalorieRing extends StatelessWidget {
  const CalorieRing({super.key, required this.consumed, required this.goal, this.diameter = 200, this.stroke = 20});
  final int consumed, goal;
  final double diameter, stroke;
  @override
  Widget build(BuildContext context) {
    final over = consumed > goal;
    return GradientRing(
      fraction: goal <= 0 ? 0 : consumed / goal,
      diameter: diameter,
      stroke: stroke,
      glow: 1.6,
      fill: true,
      track: Colors.white.withValues(alpha: 0.14),
      colors: over ? const [Color(0xFFFFC49A), Color(0xFFE5674F), Color(0xFFFFC49A)] : Brushes.ring,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.local_fire_department_rounded, size: 20, color: over ? const Color(0xFFFFB4A0) : C.lime400),
        Text('${(goal - consumed).abs()}', style: context.tt.displayMedium?.copyWith(color: Colors.white)),
        Text(over ? 'kcal over goal' : 'kcal remaining',
            style: context.tt.labelLarge?.copyWith(color: Colors.white.withValues(alpha: 0.7))),
      ]),
    );
  }
}

class MacroProgress extends StatelessWidget {
  const MacroProgress({super.key, required this.label, required this.grams, required this.goal, required this.color, this.onDark = false});
  final String label;
  final double grams;
  final int goal;
  final Color color;
  final bool onDark;
  @override
  Widget build(BuildContext context) {
    final fg = onDark ? Colors.white : context.cs.onSurface;
    final muted = onDark ? Colors.white.withValues(alpha: 0.6) : context.cs.onSurfaceVariant;
    final track = onDark ? Colors.white.withValues(alpha: 0.12) : color.withValues(alpha: 0.15);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Dot(color, 8), const SizedBox(width: 6), Text(label, style: context.tt.labelMedium?.copyWith(color: muted))]),
      const SizedBox(height: 4),
      FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: ValueUnit('${grams.round()}', '/ ${goal}g', color: fg, mutedColor: muted)),
      const SizedBox(height: 8),
      ProgressBar(goal <= 0 ? 0 : grams / goal, color: color, track: track),
    ]);
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar(this.value, {super.key, required this.color, this.track, this.height = 6});
  final double value, height;
  final Color color;
  final Color? track;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: Container(
          height: height,
          color: track ?? color.withValues(alpha: 0.15),
          alignment: Alignment.centerLeft,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => FractionallySizedBox(
              widthFactor: v,
              child: Container(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height))),
            ),
          ),
        ),
      );
}

class MacroRow extends StatelessWidget {
  const MacroRow({super.key, required this.p, required this.c, required this.f, required this.pGoal, required this.cGoal, required this.fGoal, this.onDark = false});
  final double p, c, f;
  final int pGoal, cGoal, fGoal;
  final bool onDark;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: MacroProgress(label: 'Protein', grams: p, goal: pGoal, color: C.protein, onDark: onDark)),
        const SizedBox(width: 16),
        Expanded(child: MacroProgress(label: 'Carbs', grams: c, goal: cGoal, color: C.carbs, onDark: onDark)),
        const SizedBox(width: 16),
        Expanded(child: MacroProgress(label: 'Fat', grams: f, goal: fGoal, color: C.fat, onDark: onDark)),
      ]);
}

/// Stacked bar showing the calorie split between macros.
class MacroSplitBar extends StatelessWidget {
  const MacroSplitBar({super.key, required this.p, required this.c, required this.f});
  final double p, c, f;
  @override
  Widget build(BuildContext context) {
    final pk = p * 4, ck = c * 4, fk = f * 9, total = pk + ck + fk;
    if (total <= 0) return const SizedBox.shrink();
    int w(double x) => math.max(1, (x / total * 1000).round());
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 6,
        child: Row(children: [
          if (pk > 0) Expanded(flex: w(pk), child: Container(color: C.protein)),
          if (pk > 0 && ck + fk > 0) const SizedBox(width: 2),
          if (ck > 0) Expanded(flex: w(ck), child: Container(color: C.carbs)),
          if (ck > 0 && fk > 0) const SizedBox(width: 2),
          if (fk > 0) Expanded(flex: w(fk), child: Container(color: C.fat)),
        ]),
      ),
    );
  }
}

/// Rounded bar chart with an optional dashed goal line. Values <= 0 render as small stubs.
class BarChart extends StatelessWidget {
  const BarChart({
    super.key,
    required this.values,
    required this.labels,
    this.goal,
    this.goalLabel,
    this.highlightIndex,
    this.height = 140,
    this.overIsBad = true,
    this.gradient = const LinearGradient(colors: [C.lime400, C.emerald500], begin: Alignment.topCenter, end: Alignment.bottomCenter),
  });
  final List<double> values;
  final List<String> labels;
  final double? goal;
  final String? goalLabel;
  final int? highlightIndex;
  final double height;
  final bool overIsBad;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    final maxV = [(goal ?? 0) * 1.25, ...values, 1.0].reduce(math.max);
    final hi = highlightIndex ?? values.length - 1;
    final gap = values.length > 10 ? 4.0 : 10.0;
    final labelPad = goalLabel != null ? 64.0 : 0.0;
    return Column(children: [
      SizedBox(
        height: height,
        child: Stack(children: [
          if (goal != null && goal! > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: height * (goal! / maxV).clamp(0.01, 0.99) - 7,
              child: Row(children: [
                Expanded(child: CustomPaint(size: const Size(double.infinity, 14), painter: _DashLine(Colors.grey.withValues(alpha: 0.5)))),
                if (goalLabel != null)
                  SizedBox(
                      width: labelPad,
                      child: Text('  $goalLabel',
                          style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.fade)),
              ]),
            ),
          Padding(
            padding: EdgeInsets.only(right: labelPad),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < values.length; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.03, end: (values[i] / maxV).clamp(0.03, 1.0)),
                    duration: Duration(milliseconds: 700 + math.min(i * 40, 600)),
                    curve: Curves.easeOutCubic,
                    builder: (_, fr, _) => Container(
                      height: height * fr,
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(8), bottom: Radius.circular(3)),
                        color: values[i] <= 0 ? context.cs.surfaceContainerHighest : null,
                        gradient: values[i] <= 0
                            ? null
                            : (overIsBad && goal != null && values[i] > goal!)
                                ? LinearGradient(colors: [C.protein, C.protein.withValues(alpha: 0.6)], begin: Alignment.topCenter, end: Alignment.bottomCenter)
                                : gradient,
                      ),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      Padding(
        padding: EdgeInsets.only(right: labelPad),
        child: Row(children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(
              child: Text(labels[i],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: context.tt.labelSmall?.copyWith(
                      color: i == hi ? context.cs.primary : context.cs.onSurfaceVariant,
                      fontWeight: i == hi ? FontWeight.w800 : FontWeight.w600)),
            ),
          ],
        ]),
      ),
    ]);
  }
}

class _DashLine extends CustomPainter {
  _DashLine(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width; x += 14) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + 8, size.width), y), p);
    }
  }

  @override
  bool shouldRepaint(_DashLine o) => o.color != color;
}

/// Smooth line chart with gradient fill and an optional dashed goal line.
class LineChart extends StatelessWidget {
  const LineChart({super.key, required this.points, this.goal, this.height = 160, this.color});
  final List<double> points;
  final double? goal;
  final double height;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, prog, _) => CustomPaint(
        size: Size(double.infinity, height),
        painter: _LinePainter(points, goal, color ?? context.cs.primary, context.cs.onSurfaceVariant, context.cs.surface, prog),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.points, this.goal, this.line, this.goalColor, this.dotFill, this.progress);
  final List<double> points;
  final double? goal;
  final Color line, goalColor, dotFill;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final all = [...points, ?goal];
    var lo = all.reduce(math.min), hi = all.reduce(math.max);
    if (hi - lo < 1) {
      hi += 0.5;
      lo -= 0.5;
    }
    final pad = (hi - lo) * 0.15;
    lo -= pad;
    hi += pad;
    const padY = 8.0, padX = 8.0;
    double x(int i) => points.length == 1 ? size.width / 2 : padX + i * (size.width - 2 * padX) / (points.length - 1);
    double y(double v) => padY + (1 - (v - lo) / (hi - lo)) * (size.height - 2 * padY);
    if (goal != null) {
      final p = Paint()
        ..color = goalColor.withValues(alpha: 0.5)
        ..strokeWidth = 1.5;
      for (var gx = 0.0; gx < size.width; gx += 14) {
        canvas.drawLine(Offset(gx, y(goal!)), Offset(math.min(gx + 8, size.width), y(goal!)), p);
      }
    }
    final path = Path(), fill = Path();
    for (var i = 0; i < points.length; i++) {
      final px = x(i), py = y(points[i]);
      if (i == 0) {
        path.moveTo(px, py);
        fill
          ..moveTo(px, size.height)
          ..lineTo(px, py);
      } else {
        final cx = (x(i - 1) + px) / 2;
        path.cubicTo(cx, y(points[i - 1]), cx, py, px, py);
        fill.cubicTo(cx, y(points[i - 1]), cx, py, px, py);
      }
    }
    fill
      ..lineTo(x(points.length - 1), size.height)
      ..close();
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progress, size.height));
    canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(colors: [line.withValues(alpha: 0.28), line.withValues(alpha: 0)], begin: Alignment.topCenter, end: Alignment.bottomCenter)
              .createShader(Offset.zero & size));
    canvas.drawPath(
        path,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
    canvas.restore();
    final last = Offset(x(points.length - 1), y(points.last));
    canvas.drawCircle(last, 7, Paint()..color = line);
    canvas.drawCircle(last, 4, Paint()..color = dotFill);
  }

  @override
  bool shouldRepaint(_LinePainter o) => true;
}
