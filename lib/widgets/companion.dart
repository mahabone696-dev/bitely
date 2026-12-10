import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../services/companion.dart';
import '../state/providers.dart';
import 'common.dart';
import 'glass.dart';
import 'pro.dart';

extension CompanionLook on Companion {
  /// The neon edge colour for this companion's frame.
  Color get neon => Color(species.neon);
}

/// Mood → accent used for the frame glow and the little mood badge.
Color moodColor(CompanionMood m, Color neon) => switch (m) {
      CompanionMood.celebrate || CompanionMood.goalHit => C.lime,
      CompanionMood.sleepy => C.purple,
      CompanionMood.nudge => const Color(0xFFFFB547),
      _ => neon,
    };

IconData? moodIcon(CompanionMood m) => switch (m) {
      CompanionMood.celebrate => Icons.emoji_events_rounded,
      CompanionMood.goalHit => Icons.check_rounded,
      CompanionMood.cheer => Icons.bolt_rounded,
      CompanionMood.nudge => Icons.notifications_active_rounded,
      CompanionMood.sleepy => Icons.nightlight_round,
      CompanionMood.idle => null,
    };

/// The companion portrait in a rounded glass frame with a neon edge that breathes with its mood.
/// Presets use the bundled neon portraits; the AI path shows the generated portrait in the same frame.
class CompanionAvatar extends StatefulWidget {
  const CompanionAvatar({super.key, required this.companion, this.mood = CompanionMood.idle, this.size = 96, this.animate = true, this.badge = true});
  final Companion companion;
  final CompanionMood mood;
  final double size;
  final bool animate;
  /// Show the small mood badge in the corner.
  final bool badge;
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
    final d = widget.size;
    final portrait = c.imagePath != null && File(c.imagePath!).existsSync() ? c.imagePath : null;
    final accent = moodColor(widget.mood, c.neon);
    final radius = d * 0.28;
    final image = portrait == null
        ? Image.asset(c.species.asset,
            fit: BoxFit.cover,
            alignment: const Alignment(0, -0.45),
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            semanticLabel: c.species.label)
        : Image.file(File(portrait), fit: BoxFit.cover, gaplessPlayback: true, semanticLabel: c.name);
    final icon = widget.badge && d >= 44 ? moodIcon(widget.mood) : null;
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: d,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, child) {
            final t = _c.value;
            final pulse = 0.75 + 0.25 * math.sin(t * math.pi * 2);
            final strength = switch (widget.mood) {
              CompanionMood.celebrate || CompanionMood.goalHit => 1.0,
              CompanionMood.sleepy || CompanionMood.idle => 0.45,
              _ => 0.7,
            };
            return Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    boxShadow: [
                      BoxShadow(color: accent.withValues(alpha: 0.38 * strength * pulse), blurRadius: d * 0.22, spreadRadius: -d * 0.02),
                    ],
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    border: Border.all(color: accent.withValues(alpha: 0.55 + 0.35 * strength * pulse), width: d >= 120 ? 2 : 1.4),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius),
                    child: Stack(fit: StackFit.expand, children: [
                      const ColoredBox(color: Color(0xFF07080A)),
                      Opacity(opacity: widget.mood == CompanionMood.sleepy ? 0.8 : 1, child: child),
                      // Glass sheen across the top of the frame.
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment(0.2, 0.1),
                            colors: [Color(0x26FFFFFF), Color(0x00FFFFFF)],
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
              if (widget.mood == CompanionMood.celebrate || widget.mood == CompanionMood.goalHit)
                Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Glints(t, accent)))),
              if (icon != null)
                Positioned(
                  right: -d * 0.04,
                  bottom: -d * 0.04,
                  child: Container(
                    width: math.max(18, d * 0.26),
                    height: math.max(18, d * 0.26),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF0B0D10),
                      border: Border.all(color: accent.withValues(alpha: 0.9), width: 1.4),
                      boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 8)],
                    ),
                    child: Icon(icon, size: math.max(11, d * 0.15), color: accent),
                  ),
                ),
            ]);
          },
          child: image,
        ),
      ),
    );
  }
}

/// A few twinkling neon glints around the frame for celebrations.
class _Glints extends CustomPainter {
  _Glints(this.t, this.color);
  final double t;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    final a = 0.5 + 0.5 * math.sin(t * math.pi * 2);
    paintSparkle(canvas, Offset(-4 * s, 18 * s), (4 + 3 * a) * s, color);
    paintSparkle(canvas, Offset(104 * s, 8 * s), (3 + 3 * (1 - a)) * s, Colors.white.withValues(alpha: 0.9));
    paintSparkle(canvas, Offset(96 * s, 70 * s), 2.5 * s, color.withValues(alpha: 0.8));
  }

  @override
  bool shouldRepaint(_Glints o) => o.t != t || o.color != color;
}

/// Glass speech panel with the framed companion and its line.
class CompanionCard extends StatelessWidget {
  const CompanionCard({super.key, required this.companion, required this.reaction, this.onTap, this.animate = true});
  final Companion companion;
  final CompanionReaction reaction;
  final VoidCallback? onTap;
  final bool animate;
  @override
  Widget build(BuildContext context) {
    final party = reaction.mood == CompanionMood.celebrate || reaction.mood == CompanionMood.goalHit;
    final accent = moodColor(reaction.mood, companion.neon);
    return BitelyCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      gradient: party ? Brushes.hero : null,
      glow: party ? C.lime : null,
      child: Row(children: [
        CompanionAvatar(companion: companion, mood: reaction.mood, size: 78, animate: animate),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(companion.name, style: context.tt.titleLarge, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 6),
              if (party) const Sparkle(size: 13),
              const Spacer(),
              if (companion.isDemo) const DemoBadge(),
            ]),
            const SizedBox(height: 2),
            Row(children: [
              Dot(accent, 6),
              const SizedBox(width: 6),
              Flexible(
                child: Text(companion.source == CompanionSource.ai ? 'Your companion' : companion.species.role,
                    style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ]),
            const SizedBox(height: 8),
            Text(reaction.line, style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurface.withValues(alpha: 0.9))),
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
            color: C.purple.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10), border: Border.all(color: C.purple.withValues(alpha: 0.45))),
        child: Text(label.toUpperCase(), style: context.tt.labelSmall?.copyWith(color: const Color(0xFFCDB8FF), letterSpacing: 0.8, fontWeight: FontWeight.w600)),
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
    final preview = [CompanionSpecies.knight, CompanionSpecies.mage, CompanionSpecies.goddess];
    return BitelyCard(
      onTap: () => isPro ? context.push('/more/companion') : openPaywall(context, 'companion'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Row(children: [
        SizedBox(
          width: 104,
          height: 64,
          child: Stack(children: [
            for (var i = preview.length - 1; i >= 0; i--)
              Positioned(
                left: i * 20.0,
                top: 0,
                child: Opacity(
                  opacity: i == 0 ? 1 : 0.75,
                  child: CompanionAvatar(companion: Companion.preset(preview[i]), size: 64, animate: false, badge: false),
                ),
              ),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(isPro ? 'Choose your companion' : 'Meet your Companion', style: context.tt.titleMedium)),
              const SizedBox(width: 6),
              if (!isPro) const ProBadge(),
            ]),
            const SizedBox(height: 2),
            Text(
                isPro
                    ? 'Pick a hero or spirit, or make one from a selfie. They cheer your goals.'
                    : 'A fantasy companion that cheers your streaks and goals. Train together.',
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
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 104),
      padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
      content: Row(children: [
        CompanionAvatar(companion: c, mood: CompanionMood.cheer, size: 44, badge: false),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '${c.name}  ', style: const TextStyle(fontWeight: FontWeight.w700, color: C.lime)),
            TextSpan(text: line),
          ])),
        ),
      ]),
    ));
}
