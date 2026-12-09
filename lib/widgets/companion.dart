import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../services/companion.dart';
import '../state/providers.dart';
import 'common.dart';
import 'pro.dart';
import 'storybook.dart';

/// Animated companion: one of the original painted sprites, or (AI path) the generated portrait in a storybook frame.
/// Mood changes pose, face and the little effects around it.
class CompanionAvatar extends StatefulWidget {
  const CompanionAvatar({super.key, required this.companion, this.mood = CompanionMood.idle, this.size = 96, this.animate = true});
  final Companion companion;
  final CompanionMood mood;
  final double size;
  final bool animate;
  @override
  State<CompanionAvatar> createState() => _CompanionAvatarState();
}

class _CompanionAvatarState extends State<CompanionAvatar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.companion;
    final portrait = c.imagePath != null && File(c.imagePath!).existsSync() ? c.imagePath : null;
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final bounce = switch (widget.mood) {
              CompanionMood.celebrate => -(math.sin(t * math.pi * 4).abs()) * 0.08,
              CompanionMood.goalHit || CompanionMood.cheer => -(math.sin(t * math.pi * 2).abs()) * 0.04,
              CompanionMood.sleepy => math.sin(t * math.pi * 2) * 0.01,
              _ => math.sin(t * math.pi * 2) * 0.02,
            };
            return Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(
                child: portrait == null
                    ? CustomPaint(painter: CompanionPainter(c.species, Color(c.bodyColor), widget.mood, bounce, t))
                    : _Portrait(path: portrait, bounce: bounce),
              ),
              Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _MoodFx(widget.mood, t)))),
            ]);
          },
        ),
      ),
    );
  }
}

class _Portrait extends StatelessWidget {
  const _Portrait({required this.path, required this.bounce});
  final String path;
  final double bounce;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Transform.translate(
          offset: Offset(0, bounce * box.maxHeight),
          child: Container(
            margin: EdgeInsets.all(box.maxWidth * 0.08),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: C.proGold, width: 3),
              boxShadow: [BoxShadow(color: context.bx.glow.withValues(alpha: 0.5), blurRadius: 16)],
              image: DecorationImage(image: FileImage(File(path)), fit: BoxFit.cover),
            ),
          ),
        ),
      );
}

/// Draws the four ORIGINAL Bitely spirits in a 100×100 space. Pure vector code, no external artwork.
class CompanionPainter extends CustomPainter {
  CompanionPainter(this.species, this.body, this.mood, [this.bounce = 0, this.t = 0]);
  final CompanionSpecies species;
  final Color body;
  final CompanionMood mood;
  final double bounce, t;

  static const _ink = Color(0xFF3B2F24);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    // Ground shadow.
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 93), width: 54 - bounce * 120, height: 8),
        Paint()..color = Colors.black.withValues(alpha: 0.12));
    canvas.translate(0, bounce * 100);
    final up = mood == CompanionMood.cheer || mood == CompanionMood.celebrate || mood == CompanionMood.goalHit;
    final shade = Color.lerp(body, _ink, 0.22)!;
    final light = Color.lerp(body, Colors.white, 0.45)!;
    Paint fill(Rect r) => Paint()
      ..shader = RadialGradient(center: const Alignment(-0.35, -0.45), colors: [light, body, shade], stops: const [0, 0.55, 1])
          .createShader(r);

    var faceY = 62.0;
    switch (species) {
      case CompanionSpecies.sprig:
        _arms(canvas, shade, up, 64);
        final r = Rect.fromCenter(center: const Offset(50, 62), width: 64, height: 56);
        canvas.drawOval(r, fill(r));
        // stem + two leaves
        canvas.drawLine(const Offset(50, 35), const Offset(50, 26), Paint()
          ..color = const Color(0xFF4A8A4F)
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round);
        canvas.drawPath(_leaf(const Offset(50, 27), 14, -0.6), Paint()..color = const Color(0xFF7DBB6A));
        canvas.drawPath(_leaf(const Offset(50, 27), 11, math.pi + 0.5), Paint()..color = const Color(0xFFA9D98C));
      case CompanionSpecies.puff:
        final cloud = Color.lerp(body, Colors.white, 0.55)!;
        _arms(canvas, Color.lerp(cloud, _ink, 0.12)!, up, 66);
        final r = Rect.fromCenter(center: const Offset(50, 62), width: 74, height: 50);
        final p = Paint()
          ..shader = RadialGradient(center: const Alignment(-0.3, -0.5), colors: [Colors.white, cloud, Color.lerp(cloud, body, 0.6)!])
              .createShader(r);
        final path = Path()
          ..addOval(Rect.fromCircle(center: const Offset(34, 66), radius: 16))
          ..addOval(Rect.fromCircle(center: const Offset(50, 54), radius: 21))
          ..addOval(Rect.fromCircle(center: const Offset(66, 64), radius: 17))
          ..addOval(Rect.fromCircle(center: const Offset(50, 70), radius: 17));
        canvas.drawPath(path, p);
        faceY = 60;
      case CompanionSpecies.nib:
        _arms(canvas, shade, up, 68);
        final r = Rect.fromCenter(center: const Offset(50, 64), width: 54, height: 54);
        canvas.drawOval(r, fill(r));
        final cap = Path()
          ..moveTo(22, 52)
          ..cubicTo(22, 30, 78, 30, 78, 52)
          ..quadraticBezierTo(50, 58, 22, 52)
          ..close();
        canvas.drawPath(cap, Paint()..color = const Color(0xFF9A6B3F));
        final dot = Paint()..color = const Color(0xFF7A5230);
        for (final o in const [Offset(36, 44), Offset(46, 40), Offset(56, 40), Offset(65, 45), Offset(42, 48), Offset(58, 48)]) {
          canvas.drawCircle(o, 1.4, dot);
        }
        canvas.drawLine(const Offset(50, 35), const Offset(53, 27), Paint()
          ..color = const Color(0xFF7A5230)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
        faceY = 67;
      case CompanionSpecies.glim:
        final glowR = Rect.fromCircle(center: const Offset(50, 62), radius: 44);
        canvas.drawCircle(const Offset(50, 62), 44, Paint()
          ..shader = RadialGradient(colors: [C.lamp.withValues(alpha: 0.45 + 0.1 * math.sin(t * math.pi * 2)), C.lamp.withValues(alpha: 0)])
              .createShader(glowR));
        _arms(canvas, shade, up, 68);
        final flame = Path()
          ..moveTo(50, 18)
          ..cubicTo(60, 34, 78, 46, 76, 64)
          ..cubicTo(74, 82, 26, 82, 24, 64)
          ..cubicTo(22, 46, 40, 34, 50, 18)
          ..close();
        final r = Rect.fromLTWH(24, 18, 52, 64);
        canvas.drawPath(
            flame,
            Paint()
              ..shader = RadialGradient(center: const Alignment(0, 0.3), colors: [const Color(0xFFFFF4CF), C.lamp, body], stops: const [0, 0.45, 1])
                  .createShader(r));
        faceY = 62;
    }
    _face(canvas, faceY);
    canvas.restore();
  }

  void _arms(Canvas canvas, Color c, bool up, double y) {
    final p = Paint()..color = c;
    final dy = up ? -16.0 : 0.0;
    canvas.drawOval(Rect.fromCenter(center: Offset(17, y + dy), width: 12, height: 16), p);
    canvas.drawOval(Rect.fromCenter(center: Offset(83, y + (mood == CompanionMood.nudge ? -10 : dy)), width: 12, height: 16), p);
  }

  Path _leaf(Offset base, double len, double angle) {
    final tip = base + Offset(math.cos(angle), math.sin(angle)) * len;
    final n = Offset(-math.sin(angle), math.cos(angle)) * len * 0.35;
    final mid = Offset.lerp(base, tip, 0.5)!;
    return Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo((mid + n).dx, (mid + n).dy, tip.dx, tip.dy)
      ..quadraticBezierTo((mid - n).dx, (mid - n).dy, base.dx, base.dy)
      ..close();
  }

  void _face(Canvas canvas, double y) {
    final ink = Paint()..color = _ink;
    final stroke = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    // Blush.
    final blush = Paint()..color = const Color(0xFFF29AA6).withValues(alpha: 0.55);
    canvas.drawOval(Rect.fromCenter(center: Offset(34, y + 7), width: 9, height: 5), blush);
    canvas.drawOval(Rect.fromCenter(center: Offset(66, y + 7), width: 9, height: 5), blush);
    const lx = 41.0, rx = 59.0;
    switch (mood) {
      case CompanionMood.cheer || CompanionMood.celebrate:
        for (final x in [lx, rx]) {
          canvas.drawArc(Rect.fromCenter(center: Offset(x, y + 1), width: 9, height: 8), math.pi, math.pi, false, stroke);
        }
        canvas.drawPath(
            Path()
              ..moveTo(44, y + 8)
              ..quadraticBezierTo(50, y + 17, 56, y + 8)
              ..close(),
            Paint()..color = const Color(0xFF8A3B32));
      case CompanionMood.goalHit:
        for (final x in [lx, rx]) {
          canvas.drawCircle(Offset(x, y), 3.8, ink);
          canvas.drawCircle(Offset(x - 1.2, y - 1.4), 1.6, Paint()..color = Colors.white);
          canvas.drawCircle(Offset(x + 1.4, y + 1.2), 0.8, Paint()..color = Colors.white);
        }
        canvas.drawArc(Rect.fromCenter(center: Offset(50, y + 7), width: 12, height: 9), 0.15, math.pi - 0.3, false, stroke);
      case CompanionMood.sleepy:
        for (final x in [lx, rx]) {
          canvas.drawArc(Rect.fromCenter(center: Offset(x, y - 1), width: 9, height: 6), 0.2, math.pi - 0.4, false, stroke);
        }
        canvas.drawOval(Rect.fromCenter(center: Offset(50, y + 9), width: 4, height: 3), ink);
      case CompanionMood.nudge:
        for (final x in [lx, rx]) {
          canvas.drawCircle(Offset(x + 1.2, y), 3.2, ink);
          canvas.drawCircle(Offset(x + 0.2, y - 1.2), 1.2, Paint()..color = Colors.white);
        }
        canvas.drawLine(Offset(46, y + 9), Offset(54, y + 8), stroke);
      case CompanionMood.idle:
        for (final x in [lx, rx]) {
          canvas.drawCircle(Offset(x, y), 3.3, ink);
          canvas.drawCircle(Offset(x - 1, y - 1.2), 1.3, Paint()..color = Colors.white);
        }
        canvas.drawArc(Rect.fromCenter(center: Offset(50, y + 6), width: 9, height: 7), 0.2, math.pi - 0.4, false, stroke);
    }
  }

  @override
  bool shouldRepaint(CompanionPainter o) => o.species != species || o.body != body || o.mood != mood || o.bounce != bounce || o.t != t;
}

/// Sparkles, confetti, "zz" or a thought bubble around the companion.
class _MoodFx extends CustomPainter {
  _MoodFx(this.mood, this.t);
  final CompanionMood mood;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);
    switch (mood) {
      case CompanionMood.celebrate:
        const colors = [C.proGold, C.protein, C.water, C.emerald500, C.snack];
        final rnd = math.Random(5);
        for (var i = 0; i < 14; i++) {
          final x = rnd.nextDouble() * 100;
          final y = ((rnd.nextDouble() * 70) + t * 40) % 70 - 4;
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate(rnd.nextDouble() * math.pi + t * 6);
          canvas.drawRect(const Rect.fromLTWH(-2, -1, 4, 2.4), Paint()..color = colors[i % colors.length]);
          canvas.restore();
        }
        paintSparkle(canvas, const Offset(12, 20), 5 + 2 * math.sin(t * math.pi * 2), C.proGold);
        paintSparkle(canvas, const Offset(88, 14), 4 + 2 * math.cos(t * math.pi * 2), C.proGold);
      case CompanionMood.goalHit || CompanionMood.cheer:
        final a = 0.6 + 0.4 * math.sin(t * math.pi * 2);
        paintSparkle(canvas, const Offset(14, 26), 5 * a + 1, C.proGold);
        paintSparkle(canvas, const Offset(86, 20), 4 * (1.4 - a) + 1, C.proGold);
        if (mood == CompanionMood.goalHit) paintSparkle(canvas, const Offset(80, 44), 3, Colors.white);
      case CompanionMood.sleepy:
        final tp = TextPainter(textDirection: TextDirection.ltr);
        for (final (i, (dx, fs)) in [(0, 9.0), (8, 12.0)].indexed) {
          tp.text = TextSpan(
              text: 'z',
              style: TextStyle(
                  fontFamily: 'Fredoka', fontSize: fs, fontWeight: FontWeight.w700, color: C.weight.withValues(alpha: 0.5 + 0.4 * ((t + i * .5) % 1))));
          tp.layout();
          tp.paint(canvas, Offset(74 + dx.toDouble(), 18 - i * 10 - t * 4));
        }
      case CompanionMood.nudge:
        final p = Paint()..color = C.ink400.withValues(alpha: 0.55);
        canvas.drawCircle(const Offset(84, 26), 2.2, p);
        canvas.drawCircle(const Offset(90, 18), 3.0, p);
      case CompanionMood.idle:
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MoodFx o) => o.mood != mood || o.t != t;
}

/// Parchment speech panel with the companion and its line.
class CompanionCard extends StatelessWidget {
  const CompanionCard({super.key, required this.companion, required this.reaction, this.onTap, this.animate = true});
  final Companion companion;
  final CompanionReaction reaction;
  final VoidCallback? onTap;
  final bool animate;
  @override
  Widget build(BuildContext context) {
    final party = reaction.mood == CompanionMood.celebrate || reaction.mood == CompanionMood.goalHit;
    return BitelyCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
      gradient: party ? (context.bx.isDark ? Brushes.proHero : Brushes.hero) : null,
      child: Row(children: [
        CompanionAvatar(companion: companion, mood: reaction.mood, size: 92, animate: animate),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                  child: Text(companion.name,
                      style: context.tt.titleLarge?.copyWith(color: party ? Colors.white : null), overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 6),
              if (party) const Sparkle(size: 14, color: C.proGold),
              const Spacer(),
              if (companion.isDemo) const DemoBadge(),
            ]),
            const SizedBox(height: 4),
            Text(reaction.line,
                style: context.tt.bodyMedium?.copyWith(color: party ? Colors.white.withValues(alpha: 0.9) : context.cs.onSurfaceVariant)),
          ]),
        ),
      ]),
    );
  }
}

class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key, this.label = 'Demo'});
  final String label;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
            color: context.cs.tertiaryContainer,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: context.cs.tertiary.withValues(alpha: 0.35))),
        child: Text(label.toUpperCase(), style: context.tt.labelSmall?.copyWith(color: context.cs.onTertiaryContainer, letterSpacing: 0.6)),
      );
}

/// Today slot: companion (Pro + created), a "create yours" prompt (Pro), or a teaser (free).
class CompanionSlot extends ConsumerWidget {
  const CompanionSlot({super.key, required this.reaction});
  final CompanionReaction reaction;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPro = ref.watch(isProProvider);
    final c = ref.watch(companionProvider);
    if (isPro && c != null) {
      return CompanionCard(companion: c, reaction: reaction, onTap: () => context.push('/more/companion'));
    }
    final preview = Companion(
        name: 'Sprig', species: CompanionSpecies.sprig, bodyColor: 0xFFB9DFA0, source: CompanionSource.demo, createdAtMillis: 0);
    return BitelyCard(
      onTap: () => isPro ? context.push('/more/companion') : openPaywall(context, 'companion'),
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
      child: Row(children: [
        Opacity(opacity: isPro ? 1 : 0.85, child: CompanionAvatar(companion: preview, mood: CompanionMood.cheer, size: 80, animate: false)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(isPro ? 'Create your companion' : 'Meet your Companion', style: context.tt.titleMedium)),
              const SizedBox(width: 6),
              if (!isPro) const ProBadge(),
            ]),
            const SizedBox(height: 2),
            Text(
                isPro
                    ? 'Snap a selfie and get a little storybook buddy who cheers on your goals.'
                    : 'A storybook buddy made from your selfie that cheers your streaks and goals.',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ]),
        ),
        Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
      ]),
    );
  }
}

/// Floating "logged!" toast with the companion (Pro); plain text otherwise.
void showCompanionSnack(BuildContext context, WidgetRef ref, String fallback, String line) {
  final c = ref.read(companionProvider);
  if (!ref.read(isProProvider) || c == null) return showSnack(context, fallback);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
      content: Row(children: [
        CompanionAvatar(companion: c, mood: CompanionMood.cheer, size: 48),
        const SizedBox(width: 8),
        Expanded(child: Text('${c.name}: $line')),
      ]),
    ));
}
