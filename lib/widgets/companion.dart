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
                    ? _PresetArt(species: c.species, glow: Color(c.bodyColor), mood: widget.mood, bounce: bounce)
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

/// A preset companion's hand-painted cut-out, with a soft aura, ground shadow and a mood pose
/// (bounce for cheers, a little tilt for nudges, a sleepy lean).
class _PresetArt extends StatelessWidget {
  const _PresetArt({required this.species, required this.glow, required this.mood, required this.bounce});
  final CompanionSpecies species;
  final Color glow;
  final CompanionMood mood;
  final double bounce;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final d = box.maxWidth;
        final tilt = switch (mood) {
          CompanionMood.nudge => 0.06,
          CompanionMood.sleepy => -0.08,
          _ => 0.0,
        };
        return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          // Aura.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  Color.lerp(glow, context.bx.glow, 0.5)!.withValues(alpha: mood == CompanionMood.sleepy ? 0.25 : 0.55),
                  glow.withValues(alpha: 0),
                ], stops: const [0.2, 1]),
              ),
            ),
          ),
          // Ground shadow.
          Positioned(
            bottom: d * 0.02,
            child: Container(
              width: d * (0.5 + bounce * 1.5),
              height: d * 0.07,
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(d), color: Colors.black.withValues(alpha: 0.13)),
            ),
          ),
          Positioned.fill(
            child: Transform.translate(
              offset: Offset(0, bounce * d),
              child: Transform.rotate(
                angle: tilt,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(d * 0.06, d * 0.02, d * 0.06, d * 0.06),
                  child: Opacity(
                    opacity: mood == CompanionMood.sleepy ? 0.85 : 1,
                    // Heroes are tall full-body paintings: small avatars show them from the waist up, the big stage shows all.
                    child: species.isHuman && d < 140
                        ? ClipRRect(
                            borderRadius: BorderRadius.vertical(bottom: Radius.circular(d * 0.3)),
                            child: Image.asset(species.asset,
                                fit: BoxFit.fitWidth,
                                alignment: Alignment.topCenter,
                                filterQuality: FilterQuality.medium,
                                gaplessPlayback: true,
                                semanticLabel: species.label),
                          )
                        : Image.asset(species.asset,
                            fit: BoxFit.contain, filterQuality: FilterQuality.medium, gaplessPlayback: true, semanticLabel: species.label),
                  ),
                ),
              ),
            ),
          ),
        ]);
      });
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
    final preview = Companion.preset(CompanionSpecies.knight);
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
