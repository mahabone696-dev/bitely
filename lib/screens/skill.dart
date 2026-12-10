import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../services/companion.dart';
import '../services/skills.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/pro.dart';
import '../widgets/skills.dart';

/// Companion Skill hub: the active skill in full, plus all 13 skills (switching companion switches the skill).
class SkillScreen extends ConsumerWidget {
  const SkillScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPro = ref.watch(isProProvider);
    final c = ref.watch(companionProvider);
    final skill = ref.watch(activeSkillProvider);
    void back() => context.canPop() ? context.pop() : context.go('/more');
    final today = todayEpochDay();
    return Scaffold(
      body: PageList(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
        ScreenHeader(eyebrow: 'One skill active at a time', title: 'Companion Skill', onBack: back),
        if (!isPro) ...[
          BitelyCard(
            gradient: Brushes.hero,
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('13 skills, one per companion', style: context.tt.titleLarge),
                const SizedBox(width: 8),
                const ProBadge(),
              ]),
              const SizedBox(height: 6),
              Text('Choose a companion and its special skill unlocks an extra feature: shield your streak, forecast your goal date, go Hard Mode and more.',
                  style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
            ]),
          ),
          ProUpsellCard(
              title: 'Unlock Companion Skills',
              text: 'Included with KCALORA Pro, with your Companion, unlimited recipes and full-week plans.',
              onTap: () => openPaywall(context, 'skills')),
        ] else if (c == null || skill == null)
          BitelyCard(
            onTap: () => context.push('/more/companion'),
            child: Row(children: [
              const SkillMedallion(CompanionSkill.streakShield, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Pick a companion to activate its skill.', style: context.tt.titleMedium),
              ),
              Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
            ]),
          )
        else ...[
          SkillHero(companion: c, skill: skill),
          BitelyCard(
            borderColor: skillColor(skill).withValues(alpha: 0.35),
            child: SkillBody(skill: skill, day: today, full: true),
          ),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 2),
          child: Text('All skills', style: context.tt.titleLarge),
        ),
        for (final sp in CompanionSpecies.pickerOrder)
          SkillListRow(
            skill: sp.skill,
            active: skill == sp.skill,
            locked: !isPro,
            onTap: !isPro ? () => openPaywall(context, 'skills') : () => switchToCompanion(context, ref, sp),
          ),
      ]),
    );
  }
}
