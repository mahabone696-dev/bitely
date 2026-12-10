import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/pro.dart';
import '../widgets/skills.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPro = ref.watch(isProProvider);
    void open(String r) => context.push('/more/$r');
    Widget row(Widget a, Widget b) => IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]),
        );
    return PageList(gap: 16, padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
      const ScreenHeader(eyebrow: 'Tools & tracking', title: 'Explore'),
      _InsightsBanner(onTap: () => context.go('/insights')),
      if (!isPro)
        ProUpsellCard(
          title: 'KCALORA Pro',
          text: 'Unlimited recipes, the full 7-day plan, 30-day trends and CSV export.',
          cta: 'Start free trial',
          onTap: () => openPaywall(context, 'more'),
        ),
      Padding(padding: const EdgeInsets.only(top: 4), child: Text('Track', style: context.tt.titleLarge)),
      row(_Tile(Icons.timer_rounded, C.fast, 'Fasting', 'Timer & history', () => open('fasting')),
          _Tile(Icons.water_drop_rounded, C.water, 'Water', 'Daily hydration', () => open('water'))),
      row(_Tile(Icons.monitor_weight_rounded, C.weight, 'Weight', 'Trend & goal', () => open('weight')),
          _Tile(Icons.bar_chart_rounded, context.cs.primary, 'History', 'Past days', () => open('history'))),
      Padding(padding: const EdgeInsets.only(top: 4), child: Text('Plan & cook', style: context.tt.titleLarge)),
      row(_Tile(Icons.menu_book_rounded, C.recipe, 'Recipes', 'Create or import', () => open('recipes')),
          _Tile(Icons.calendar_month_rounded, C.plan, 'Meal plan', 'Your week ahead', () => open('plan'))),
      BitelyCard(
        onTap: () => open('companion'),
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const TintedIcon(Icons.pets_rounded, C.snack),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Companion', style: context.tt.titleMedium),
              Text('13 heroes & spirits, or one from your selfie', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            ]),
          ),
          if (!isPro) const ProBadge() else Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
        ]),
      ),
      if (isPro)
        BitelyCard(
          onTap: () => open('skill'),
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            const TintedIcon(Icons.auto_awesome_rounded, C.lime),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Companion Skill', style: context.tt.titleMedium),
                Text(ref.watch(activeSkillProvider)?.title ?? 'Pick a companion to activate one',
                    style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
          ]),
        )
      else
        const LockedSkillsTeaser(),
      BitelyCard(
        onTap: () => open('settings'),
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const TintedIcon(Icons.settings_rounded, C.ink600),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Settings', style: context.tt.titleMedium),
              Text('Account, body goal, Pro and AI', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
        ]),
      ),
    ]);
  }
}

class _InsightsBanner extends StatelessWidget {
  const _InsightsBanner({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => BitelyCard(
        gradient: Brushes.insightHero,
        radius: 28,
        onTap: onTap,
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
            child: const Icon(Icons.insights_rounded, size: 26, color: C.lime400),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Insights', style: context.tt.titleLarge?.copyWith(color: Colors.white)),
              Text('Trends, streaks and goal adherence', style: context.tt.bodyMedium?.copyWith(color: Colors.white70)),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, color: Colors.white),
        ]),
      );
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.tint, this.title, this.subtitle, this.onTap);
  final IconData icon;
  final Color tint;
  final String title, subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => BitelyCard(
        onTap: onTap,
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TintedIcon(icon, tint, size: 44),
          const SizedBox(height: 16),
          Text(title, style: context.tt.titleMedium),
          Text(subtitle, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
        ]),
      );
}
