import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../state/providers.dart';
import 'storybook.dart';

void openPaywall(BuildContext context, String feature) => context.push('/paywall?from=$feature');

/// Small gold "PRO" pill used next to locked features.
class ProBadge extends StatelessWidget {
  const ProBadge({super.key, this.locked = true});
  final bool locked;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(gradient: Brushes.gold, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (locked) ...[const Icon(Icons.lock_rounded, size: 11, color: C.forest900), const SizedBox(width: 3)],
          Text('PRO', style: context.tt.labelSmall?.copyWith(fontWeight: FontWeight.w800, color: C.forest900)),
        ]),
      );
}

/// Dark premium banner that opens the paywall.
class ProUpsellCard extends StatelessWidget {
  const ProUpsellCard({super.key, required this.title, required this.text, this.cta = 'Try Pro free', required this.onTap});
  final String title, text, cta;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          gradient: Brushes.proHero,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [BoxShadow(color: Color(0x553B2F5A), blurRadius: 24, offset: Offset(0, 8), spreadRadius: -6)],
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Stack(children: [
              const Positioned.fill(child: CustomPaint(painter: HeroScenery(seed: 5))),
              Positioned(right: -50, top: -70, child: _blob(150, C.proGold.withValues(alpha: 0.10))),
              Positioned(left: -40, bottom: -50, child: _blob(110, C.lime400.withValues(alpha: 0.06))),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Row(children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(gradient: Brushes.gold, borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.workspace_premium_rounded, color: C.forest900, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: context.tt.titleMedium?.copyWith(color: Colors.white)),
                      const SizedBox(height: 2),
                      Text(text, style: context.tt.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.72))),
                      const SizedBox(height: 6),
                      Row(children: [
                        Text(cta, style: context.tt.labelLarge?.copyWith(color: C.proGold)),
                        const Icon(Icons.chevron_right_rounded, size: 18, color: C.proGold),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      );
}

Widget _blob(double s, Color c) => Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: c));

/// Compact inline lock row, e.g. "3 of 3 free recipes used".
class ProLockRow extends StatelessWidget {
  const ProLockRow({super.key, required this.title, required this.text, required this.onTap});
  final String title, text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: C.proGold.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(gradient: Brushes.gold, shape: BoxShape.circle),
                child: const Icon(Icons.lock_rounded, size: 16, color: C.forest900),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: context.tt.titleSmall),
                  Text(text, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                ]),
              ),
              const ProBadge(locked: false),
            ]),
          ),
        ),
      );
}

/// Shows [child] faded behind a lock + CTA when the user isn't Pro.
class ProLocked extends ConsumerWidget {
  const ProLocked({super.key, required this.feature, required this.title, required this.child});
  final String feature, title;
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(isProProvider)) return child;
    return Stack(children: [
      Opacity(opacity: 0.12, child: IgnorePointer(child: child)),
      Positioned.fill(
        child: Material(
          color: context.cs.surface.withValues(alpha: 0.93),
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => openPaywall(context, feature),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(gradient: Brushes.gold, shape: BoxShape.circle),
                child: const Icon(Icons.lock_rounded, size: 20, color: C.forest900),
              ),
              const SizedBox(height: 10),
              Text(title, style: context.tt.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(color: C.forest900, borderRadius: BorderRadius.circular(20)),
                child: Text('Unlock with Pro', style: context.tt.labelLarge?.copyWith(color: C.proGold)),
              ),
            ]),
          ),
        ),
      ),
    ]);
  }
}
