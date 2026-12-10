import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../state/providers.dart';
import 'glass.dart';

void openPaywall(BuildContext context, String feature) => context.push('/paywall?from=$feature');

/// Small neon "PRO" pill used next to locked features.
class ProBadge extends StatelessWidget {
  const ProBadge({super.key, this.locked = true});
  final bool locked;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: C.lime.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: C.lime.withValues(alpha: 0.55)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('Pro', style: context.tt.labelSmall?.copyWith(fontWeight: FontWeight.w700, color: C.lime)),
          const SizedBox(width: 3),
          Icon(locked ? Icons.lock_rounded : Icons.workspace_premium_rounded, size: 11, color: locked ? C.lime : C.crown),
        ]),
      );
}

/// Glass premium banner with a neon bloom that opens the paywall.
class ProUpsellCard extends StatelessWidget {
  const ProUpsellCard({super.key, required this.title, required this.text, this.cta = 'Try Pro free', required this.onTap});
  final String title, text, cta;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          gradient: Brushes.proHero,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: C.lime.withValues(alpha: 0.28)),
          boxShadow: [BoxShadow(color: C.lime.withValues(alpha: 0.10), blurRadius: 26, spreadRadius: -4)],
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Stack(children: [
              const Positioned.fill(child: CustomPaint(painter: GlowScenery(seed: 5, secondary: C.purple, intensity: 1.4))),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Row(children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(gradient: Brushes.accent, borderRadius: BorderRadius.circular(16), boxShadow: neonGlow(C.lime, blur: 14)),
                    child: const Icon(Icons.workspace_premium_rounded, color: C.bg, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: context.tt.titleMedium),
                      const SizedBox(height: 2),
                      Text(text, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                      const SizedBox(height: 8),
                      Row(children: [
                        Text(cta, style: context.tt.labelLarge?.copyWith(color: C.lime)),
                        const Icon(Icons.chevron_right_rounded, size: 18, color: C.lime),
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

/// Compact inline lock row, e.g. "3 of 3 free recipes used".
class ProLockRow extends StatelessWidget {
  const ProLockRow({super.key, required this.title, required this.text, required this.onTap});
  final String title, text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: C.lime.withValues(alpha: 0.07),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: C.lime.withValues(alpha: 0.3))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(gradient: Brushes.accent, shape: BoxShape.circle, boxShadow: neonGlow(C.lime, blur: 10)),
                child: const Icon(Icons.lock_rounded, size: 16, color: C.bg),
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

/// Shows [child] blurred behind a frosted lock + CTA when the user isn't Pro.
class ProLocked extends ConsumerWidget {
  const ProLocked({super.key, required this.feature, required this.title, required this.child});
  final String feature, title;
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(isProProvider)) return child;
    return Stack(children: [
      IgnorePointer(
        child: Opacity(opacity: 0.5, child: ImageFiltered(imageFilter: glassBlur(5), child: child)),
      ),
      Positioned.fill(
        child: Material(
          color: const Color(0x8C0B0D10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: C.glassBorder)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => openPaywall(context, feature),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(gradient: Brushes.accent, shape: BoxShape.circle, boxShadow: neonGlow(C.lime, blur: 16)),
                  child: const Icon(Icons.lock_rounded, size: 20, color: C.bg),
                ),
                const SizedBox(height: 10),
                Text(title, style: context.tt.titleMedium, textAlign: TextAlign.center),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                      color: C.lime.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20), border: Border.all(color: C.lime.withValues(alpha: 0.6))),
                  child: Text('Unlock with Pro', style: context.tt.labelLarge?.copyWith(color: C.lime)),
                ),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}
