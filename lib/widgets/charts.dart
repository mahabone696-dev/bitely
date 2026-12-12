import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'common.dart';

/// Animated neon progress ring: a faint glass track, a soft bloom under the arc, the crisp gradient arc
/// (spread along the filled part, lime → teal by default) and a bright glowing tip.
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
  /// Adds a faint inner glass disc behind the content.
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
            painter: _RingPainter(f, stroke, colors, track ?? Colors.white.withValues(alpha: 0.07), glow, fill),
            child: Center(child: c),
          ),
          child: child,
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.f, this.stroke, this.colors, this.track, this.glow, this.fill);
  final double f, stroke, glow;
  final List<Color> colors;
  final Color track;
  final bool fill;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final c = size.center(Offset.zero);
    final inner = size.width / 2 - stroke * 1.2;
    if (fill) {
      canvas.drawCircle(
          c,
          inner,
          Paint()
            ..shader = RadialGradient(colors: [colors.first.withValues(alpha: 0.07), Colors.white.withValues(alpha: 0.015)])
                .createShader(Rect.fromCircle(center: c, radius: inner)));
    }
    canvas.drawArc(rect, 0, math.pi * 2, false, Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke);
    if (f <= 0) return;
    final sweep = math.pi * 2 * f;
    // Spread the colours along the filled arc so the gradient always reads start → tip.
    final stops = [for (var i = 0; i < colors.length; i++) f * i / (colors.length - 1)];
    final shader = SweepGradient(colors: colors, stops: stops, transform: const GradientRotation(-math.pi / 2)).createShader(rect);
    // Bloom.
    canvas.drawArc(rect, -math.pi / 2, sweep, false, Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke * glow
      ..color = Colors.white.withValues(alpha: 0.5)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.9));
    canvas.drawArc(rect, -math.pi / 2, sweep, false, Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke);
    // Glowing tip.
    final a = -math.pi / 2 + sweep;
    final tip = c + Offset(math.cos(a), math.sin(a)) * (rect.width / 2);
    canvas.drawCircle(tip, stroke * 0.75, Paint()
      ..color = colors.last.withValues(alpha: 0.7)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.5));
    canvas.drawCircle(tip, stroke * 0.26, Paint()..color = Colors.white.withValues(alpha: 0.9));
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.f != f || o.track != track || o.colors != colors || o.fill != fill || o.stroke != stroke;
}

/// Calorie ring: percentage of the daily goal in the middle. Turns coral when over goal.
class CalorieRing extends StatelessWidget {
  const CalorieRing({super.key, required this.consumed, required this.goal, this.diameter = 200, this.stroke = 20});
  final int consumed, goal;
  final double diameter, stroke;
  @override
  Widget build(BuildContext context) {
    final over = consumed > goal;
    final pct = goal <= 0 ? 0 : (consumed * 100 / goal).round();
    return GradientRing(
      fraction: goal <= 0 ? 0 : consumed / goal,
      diameter: diameter,
      stroke: stroke,
      glow: 1.6,
      fill: true,
      colors: over ? const [Color(0xFFFFB86B), C.danger] : Brushes.ring,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text.rich(
          TextSpan(children: [
            TextSpan(text: '$pct', style: context.tt.displaySmall?.copyWith(fontSize: diameter * 0.22, height: 1)),
            TextSpan(text: '%', style: context.tt.headlineSmall?.copyWith(fontSize: diameter * 0.12, color: context.cs.onSurface)),
          ]),
        ),
        const SizedBox(height: 4),
        Text(over ? 'over goal' : 'of daily goal', style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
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
    final muted = context.cs.onSurfaceVariant;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Dot(color, 7), const SizedBox(width: 6), Text(label, style: context.tt.labelMedium?.copyWith(color: muted))]),
      const SizedBox(height: 4),
      FittedBox(
          fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: ValueUnit('${grams.round()}', '/ ${goal}g', mutedColor: muted)),
      const SizedBox(height: 8),
      ProgressBar(goal <= 0 ? 0 : grams / goal, color: color),
    ]);
  }
}

/// Rounded progress bar with a neon glow on the filled part.
class ProgressBar extends StatelessWidget {
  const ProgressBar(this.value, {super.key, required this.color, this.track, this.height = 6, this.gradient});
  final double value, height;
  final Color color;
  final Color? track;
  final Gradient? gradient;
  @override
  Widget build(BuildContext context) => Container(
        height: height,
        decoration: BoxDecoration(color: track ?? Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(height)),
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => FractionallySizedBox(
            widthFactor: v,
            child: Container(
              decoration: BoxDecoration(
                color: gradient == null ? color : null,
                gradient: gradient,
                borderRadius: BorderRadius.circular(height),
                boxShadow: v > 0 ? [BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: height * 1.6, spreadRadius: -1)] : null,
              ),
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

/// Three glass macro chips (icon medallion, label, value / goal, glowing bar), as on the home screen.
class MacroChips extends StatelessWidget {
  const MacroChips({super.key, required this.p, required this.c, required this.f, required this.pGoal, required this.cGoal, required this.fGoal});
  final double p, c, f;
  final int pGoal, cGoal, fGoal;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: _MacroChip('Protein', Icons.egg_alt_rounded, C.protein, p, pGoal)),
        const SizedBox(width: 10),
        Expanded(child: _MacroChip('Carbs', Icons.grain_rounded, C.carbs, c, cGoal)),
        const SizedBox(width: 10),
        Expanded(child: _MacroChip('Fat', Icons.water_drop_rounded, C.fat, f, fGoal)),
      ]);
}

class _MacroChip extends StatelessWidget {
  const _MacroChip(this.label, this.icon, this.color, this.grams, this.goal);
  final String label;
  final IconData icon;
  final Color color;
  final double grams;
  final int goal;
  @override
  Widget build(BuildContext context) => BitelyCard(
        radius: 22,
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            TintedIcon(icon, color, size: 34, circle: true),
            const Spacer(),
            Text(goal <= 0 ? '' : '${(grams / goal * 100).round()}%', style: context.tt.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 12),
          Text(label.toUpperCase(), style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant, letterSpacing: 0.8)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: ValueUnit('${grams.round()}', '/ ${goal}g', style: context.tt.titleLarge?.copyWith(fontSize: 20)),
          ),
          const SizedBox(height: 10),
          ProgressBar(goal <= 0 ? 0 : grams / goal, color: color),
        ]),
      );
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

/// Macro donut (calorie share of protein / carbs / fat) with a value in the middle.
class MacroDonut extends StatelessWidget {
  const MacroDonut({super.key, required this.p, required this.c, required this.f, this.diameter = 120, this.stroke = 14, this.center});
  final double p, c, f, diameter, stroke;
  final Widget? center;
  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: diameter,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, t, child) => CustomPaint(painter: _DonutPainter([p * 4, c * 4, f * 9], const [C.protein, C.carbs, C.fat], stroke, t), child: Center(child: child)),
          child: center,
        ),
      );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.values, this.colors, this.stroke, this.t);
  final List<double> values;
  final List<Color> colors;
  final double stroke, t;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    canvas.drawArc(rect, 0, math.pi * 2, false, Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke);
    final total = values.fold<double>(0, (a, v) => a + v);
    if (total <= 0) return;
    const gap = 0.07;
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = (values[i] / total) * math.pi * 2 * t;
      if (sweep <= gap) {
        start += sweep;
        continue;
      }
      final p = Paint()
        ..color = colors[i]
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, start + gap / 2, sweep - gap, false, Paint()
        ..color = colors[i].withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.5));
      canvas.drawArc(rect, start + gap / 2, sweep - gap, false, p);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter o) => o.t != t || o.values != values;
}

/// Rounded neon bar chart with an optional dashed goal line and value labels. Values <= 0 render as small stubs.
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
    this.showValues = false,
    this.gradient = const LinearGradient(colors: [C.lime, Color(0xFF5CF08A), C.teal], begin: Alignment.topCenter, end: Alignment.bottomCenter),
  });
  final List<double> values;
  final List<String> labels;
  final double? goal;
  final String? goalLabel;
  final int? highlightIndex;
  final double height;
  final bool overIsBad, showValues;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    final maxV = [(goal ?? 0) * 1.25, ...values, 1.0].reduce(math.max);
    final hi = highlightIndex ?? values.length - 1;
    final gap = values.length > 10 ? 4.0 : 10.0;
    final labelPad = goalLabel != null ? 64.0 : 0.0;
    final valuesOn = showValues && values.length <= 10;
    final glowC = gradient is LinearGradient ? (gradient as LinearGradient).colors.first : C.lime;
    return Column(children: [
      SizedBox(
        height: height,
        child: Stack(children: [
          // Faint horizontal grid.
          for (final g in const [0.25, 0.5, 0.75, 1.0])
            Positioned(
                left: 0, right: labelPad, bottom: height * g * (valuesOn ? 0.86 : 1) - 0.5, child: Container(height: 1, color: Colors.white.withValues(alpha: 0.04))),
          if (goal != null && goal! > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: height * (valuesOn ? 0.86 : 1) * (goal! / maxV).clamp(0.01, 0.99) - 7,
              child: Row(children: [
                Expanded(child: CustomPaint(size: const Size(double.infinity, 14), painter: _DashLine(Colors.white.withValues(alpha: 0.28)))),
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
                    builder: (_, fr, _) {
                      final over = overIsBad && goal != null && values[i] > goal!;
                      final bar = Container(
                        height: height * (valuesOn ? 0.86 : 1) * fr,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(values.length > 10 ? 4 : 8),
                          color: values[i] <= 0 ? Colors.white.withValues(alpha: 0.06) : null,
                          gradient: values[i] <= 0
                              ? null
                              : over
                                  ? const LinearGradient(colors: [Color(0xFFFFC46B), Color(0xFFFF8A3D)], begin: Alignment.topCenter, end: Alignment.bottomCenter)
                                  : gradient,
                          boxShadow: values[i] <= 0
                              ? null
                              : [BoxShadow(color: (over ? const Color(0xFFFF9F43) : glowC).withValues(alpha: i == hi ? 0.45 : 0.22), blurRadius: 14, spreadRadius: -3)],
                        ),
                      );
                      if (!valuesOn) return bar;
                      return Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        if (values[i] > 0)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(_short(values[i]),
                                style: context.tt.labelSmall?.copyWith(color: i == hi ? context.cs.onSurface : context.cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
                          ),
                        const SizedBox(height: 4),
                        bar,
                      ]);
                    },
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
                      color: i == hi ? C.lime : context.cs.onSurfaceVariant, fontWeight: i == hi ? FontWeight.w700 : FontWeight.w500)),
            ),
          ],
        ]),
      ),
    ]);
  }

  static String _short(double v) => v >= 10000 ? '${(v / 1000).toStringAsFixed(0)}k' : v.round().toString();
}

class _DashLine extends CustomPainter {
  _DashLine(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + 5, size.width), y), p);
    }
  }

  @override
  bool shouldRepaint(_DashLine o) => o.color != color;
}

/// Smooth glowing line chart with a gradient fill and an optional dashed goal line.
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
        painter: _LinePainter(points, goal, color ?? C.teal, context.cs.onSurfaceVariant, C.bg, prog),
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
    if (points.isEmpty) return; // nothing to draw (and reduce() on an empty list would throw)
    final all = [...points, ?goal];
    var lo = all.reduce(math.min), hi = all.reduce(math.max);
    if (hi - lo < 1) {
      hi += 0.5;
      lo -= 0.5;
    }
    final pad = (hi - lo) * 0.15;
    lo -= pad;
    hi += pad;
    const padY = 10.0, padX = 10.0;
    double x(int i) => points.length == 1 ? size.width / 2 : padX + i * (size.width - 2 * padX) / (points.length - 1);
    double y(double v) => padY + (1 - (v - lo) / (hi - lo)) * (size.height - 2 * padY);
    final grid = Paint()..color = Colors.white.withValues(alpha: 0.05);
    for (var g = 0; g < 4; g++) {
      final gy = padY + g * (size.height - 2 * padY) / 3;
      canvas.drawLine(Offset(0, gy), Offset(size.width, gy), grid);
    }
    if (goal != null) {
      final p = Paint()
        ..color = goalColor.withValues(alpha: 0.5)
        ..strokeWidth = 1.2;
      for (var gx = 0.0; gx < size.width; gx += 10) {
        canvas.drawLine(Offset(gx, y(goal!)), Offset(math.min(gx + 5, size.width), y(goal!)), p);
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
          ..shader = LinearGradient(colors: [line.withValues(alpha: 0.26), line.withValues(alpha: 0)], begin: Alignment.topCenter, end: Alignment.bottomCenter)
              .createShader(Offset.zero & size));
    canvas.drawPath(
        path,
        Paint()
          ..color = line.withValues(alpha: 0.6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawPath(
        path,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
    if (points.length <= 16) {
      for (var i = 0; i < points.length - 1; i++) {
        canvas.drawCircle(Offset(x(i), y(points[i])), 3, Paint()..color = line);
      }
    }
    canvas.restore();
    final last = Offset(x(points.length - 1), y(points.last));
    canvas.drawCircle(last, 10, Paint()
      ..color = line.withValues(alpha: 0.5)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawCircle(last, 6.5, Paint()..color = line);
    canvas.drawCircle(last, 3.5, Paint()..color = dotFill);
  }

  @override
  bool shouldRepaint(_LinePainter o) => true;
}
