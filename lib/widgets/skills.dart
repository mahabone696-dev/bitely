import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/companion.dart';
import '../services/skills.dart';
import '../state/providers.dart';
import 'charts.dart';
import 'common.dart';
import 'companion.dart';
import 'pro.dart';

IconData skillIcon(CompanionSkill k) => switch (k) {
      CompanionSkill.streakShield => Icons.shield_rounded,
      CompanionSkill.insightForecast => Icons.auto_graph_rounded,
      CompanionSkill.quickLogDeck => Icons.style_rounded,
      CompanionSkill.recoveryMode => Icons.healing_rounded,
      CompanionSkill.goalProfiles => Icons.tune_rounded,
      CompanionSkill.harmonyBalance => Icons.balance_rounded,
      CompanionSkill.hardMode => Icons.local_fire_department_rounded,
      CompanionSkill.trailblazer => Icons.directions_walk_rounded,
      CompanionSkill.moonlightFasting => Icons.nightlight_round,
      CompanionSkill.greenStreak => Icons.eco_rounded,
      CompanionSkill.lightDay => Icons.cloud_rounded,
      CompanionSkill.mealStash => Icons.inventory_2_rounded,
      CompanionSkill.nightGuide => Icons.bedtime_rounded,
    };

Color skillColor(CompanionSkill k) => Color(k.species.neon);

/// Neon medallion with the skill's icon.
class SkillMedallion extends StatelessWidget {
  const SkillMedallion(this.skill, {super.key, this.size = 40, this.locked = false});
  final CompanionSkill skill;
  final double size;
  final bool locked;
  @override
  Widget build(BuildContext context) {
    final c = locked ? C.ink400 : skillColor(skill);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.32),
        gradient: LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c.withValues(alpha: 0.30), c.withValues(alpha: 0.10)]),
        border: Border.all(color: c.withValues(alpha: 0.55)),
        boxShadow: locked ? null : [BoxShadow(color: c.withValues(alpha: 0.30), blurRadius: 14, spreadRadius: -2)],
      ),
      child: Icon(locked ? Icons.lock_rounded : skillIcon(skill), size: size * 0.5, color: c),
    );
  }
}

/// Small pill: skill icon + name (used on picker cards).
class SkillTag extends StatelessWidget {
  const SkillTag(this.skill, {super.key, this.locked = false});
  final CompanionSkill skill;
  final bool locked;
  @override
  Widget build(BuildContext context) {
    final c = skillColor(skill);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: c.withValues(alpha: 0.45), width: 0.8),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(locked ? Icons.lock_rounded : skillIcon(skill), size: 10, color: c),
          const SizedBox(width: 3),
          Text(skill.title, maxLines: 1, style: context.tt.labelSmall?.copyWith(color: c, fontSize: 9.5, fontWeight: FontWeight.w700, height: 1.2)),
        ]),
      ),
    );
  }
}

/// "Switch to X?" — switching companion switches the active skill.
Future<bool> confirmCompanionSwitch(BuildContext context, Companion? from, CompanionSpecies to) async {
  if (from == null || from.species == to) return true;
  final a = from.species.skill, b = to.skill;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Switch to ${to.label}?'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Only one Companion Skill is active at a time.', style: ctx.tt.bodyMedium?.copyWith(color: ctx.cs.onSurfaceVariant)),
        const SizedBox(height: 14),
        Row(children: [
          SkillMedallion(a, size: 34),
          const SizedBox(width: 10),
          Expanded(child: Text(a.title, style: ctx.tt.titleSmall?.copyWith(decoration: TextDecoration.lineThrough, color: ctx.cs.onSurfaceVariant))),
        ]),
        const Padding(padding: EdgeInsets.only(left: 8, top: 4, bottom: 4), child: Icon(Icons.arrow_downward_rounded, size: 18, color: C.ink400)),
        Row(children: [
          SkillMedallion(b, size: 34),
          const SizedBox(width: 10),
          Expanded(child: Text(b.title, style: ctx.tt.titleSmall?.copyWith(color: skillColor(b)))),
        ]),
        const SizedBox(height: 10),
        Text(b.perk, style: ctx.tt.bodySmall?.copyWith(color: ctx.cs.onSurfaceVariant)),
        const SizedBox(height: 8),
        Text('Your saved skill data is kept, so you can switch back any time.', style: ctx.tt.labelSmall?.copyWith(color: ctx.cs.onSurfaceVariant)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Switch to ${b.title}')),
      ],
    ),
  );
  return ok ?? false;
}

/// One row per skill (13), used on the hub, the free teaser and the companion screen.
class SkillListRow extends StatelessWidget {
  const SkillListRow({super.key, required this.skill, this.active = false, this.locked = false, this.onTap});
  final CompanionSkill skill;
  final bool active, locked;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: active ? skillColor(skill).withValues(alpha: 0.10) : const Color(0x08FFFFFF),
              border: Border.all(color: active ? skillColor(skill).withValues(alpha: 0.6) : context.bx.cardBorder),
            ),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset(skill.species.asset, width: 38, height: 46, fit: BoxFit.cover, alignment: const Alignment(0, -0.4)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(skillIcon(skill), size: 14, color: skillColor(skill)),
                    const SizedBox(width: 5),
                    Flexible(child: Text(skill.title, style: context.tt.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 6),
                    Text('· ${skill.species.label}', style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
                  ]),
                  const SizedBox(height: 2),
                  Text(skill.perk, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant, fontSize: 11.5), maxLines: 2, overflow: TextOverflow.ellipsis),
                ]),
              ),
              const SizedBox(width: 8),
              if (locked)
                const Icon(Icons.lock_rounded, size: 16, color: C.ink400)
              else if (active)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(gradient: Brushes.accent, borderRadius: BorderRadius.circular(10)),
                  child: Text('Active', style: context.tt.labelSmall?.copyWith(color: C.bg, fontWeight: FontWeight.w800)),
                )
              else
                Icon(Icons.swap_horiz_rounded, size: 18, color: context.cs.onSurfaceVariant),
            ]),
          ),
        ),
      );
}

/// Choose a companion (and its skill) from anywhere, with the switch confirm.
Future<void> switchToCompanion(BuildContext context, WidgetRef ref, CompanionSpecies sp) async {
  final old = ref.read(companionProvider);
  if (old?.species == sp && old?.source != CompanionSource.ai) return;
  if (!await confirmCompanionSwitch(context, old, sp)) return;
  final keepName = old != null && old.name.trim().isNotEmpty && old.name != old.species.label;
  await ref.read(companionProvider.notifier).set(Companion.preset(sp, name: keepName ? old.name : null));
  if (context.mounted) showSnack(context, '${sp.skill.title} is now your active skill');
}

// =================================================================================================================
// Today: "Companion Skill" card

class CompanionSkillCard extends ConsumerWidget {
  const CompanionSkillCard({super.key, required this.day});
  final int day;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPro = ref.watch(isProProvider);
    final c = ref.watch(companionProvider);
    final skill = ref.watch(activeSkillProvider);
    if (!isPro) return const SizedBox.shrink(); // free users get the locked teaser in the picker, hub and More
    if (c == null || skill == null) {
      return BitelyCard(
        onTap: () => context.push('/more/companion'),
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const SkillMedallion(CompanionSkill.streakShield, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Activate a Companion Skill', style: context.tt.titleMedium),
              Text('Each companion unlocks one special skill. Pick yours.', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
        ]),
      );
    }
    final col = skillColor(skill);
    return BitelyCard(
      borderColor: col.withValues(alpha: 0.38),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: () => context.push('/more/skill'),
          borderRadius: BorderRadius.circular(14),
          child: Row(children: [
            SkillMedallion(skill, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('COMPANION SKILL · ${c.name.toUpperCase()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.tt.labelSmall?.copyWith(color: col, letterSpacing: 1.1, fontWeight: FontWeight.w700)),
                Text(skill.title, style: context.tt.titleLarge),
              ]),
            ),
            Text('Open', style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
            Icon(Icons.chevron_right_rounded, size: 18, color: context.cs.onSurfaceVariant),
          ]),
        ),
        const SizedBox(height: 12),
        SkillBody(skill: skill, day: day, full: false),
      ]),
    );
  }
}

class LockedSkillsTeaser extends StatelessWidget {
  const LockedSkillsTeaser({super.key});
  @override
  Widget build(BuildContext context) => BitelyCard(
        onTap: () => openPaywall(context, 'skills'),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Companion Skills', style: context.tt.titleMedium),
            const SizedBox(width: 8),
            const ProBadge(),
            const Spacer(),
            Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
          ]),
          const SizedBox(height: 4),
          Text('Every companion unlocks a special skill: a streak shield, a goal-date forecast, Hard Mode and 10 more.',
              style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in const [CompanionSkill.streakShield, CompanionSkill.insightForecast, CompanionSkill.hardMode, CompanionSkill.goalProfiles])
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                    color: const Color(0x0AFFFFFF), borderRadius: BorderRadius.circular(12), border: Border.all(color: context.bx.cardBorder)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.lock_rounded, size: 12, color: C.ink400),
                  const SizedBox(width: 5),
                  Icon(skillIcon(k), size: 14, color: skillColor(k)),
                  const SizedBox(width: 5),
                  Text(k.title, style: context.tt.labelMedium),
                ]),
              ),
          ]),
        ]),
      );
}

bool hardModeOver(WidgetRef ref, int day, int kcal) =>
    ref.watch(activeSkillProvider) == CompanionSkill.hardMode && kcal > ref.watch(targetsProvider(day)).kcal;

bool nightCutoffPassed(WidgetRef ref, int day) {
  if (ref.watch(activeSkillProvider) != CompanionSkill.nightGuide || day != todayEpochDay()) return false;
  final st = ref.watch(skillStateProvider);
  final now = ref.watch(clockProvider)();
  final phase = nightPhase(now.hour * 60 + now.minute, st.cutoffMin, st.windDownMin);
  return phase == NightPhase.kitchenClosed || phase == NightPhase.windDown;
}

/// Over-budget banner for Hard Mode (shown above the Today hero).
class HardModeBanner extends ConsumerWidget {
  const HardModeBanner({super.key, required this.day, required this.kcal});
  final int day, kcal;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(activeSkillProvider) != CompanionSkill.hardMode) return const SizedBox.shrink();
    final cap = ref.watch(targetsProvider(day)).kcal;
    if (kcal <= cap) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(colors: [Color(0x40FF3B5C), Color(0x1AFF3B5C)]),
        border: Border.all(color: C.danger.withValues(alpha: 0.7)),
        boxShadow: [BoxShadow(color: C.danger.withValues(alpha: 0.25), blurRadius: 18, spreadRadius: -4)],
      ),
      child: Row(children: [
        const Icon(Icons.local_fire_department_rounded, color: C.danger),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('OVER THE CAP BY ${thousands(kcal - cap)} KCAL',
                style: context.tt.labelLarge?.copyWith(color: C.danger, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
            Text('Hard Mode doesn\'t do "close enough". Kitchen\'s closed. Earn it back tomorrow.',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurface)),
          ]),
        ),
      ]),
    );
  }
}

/// Late-night cutoff notice for the Add food screen (Night Guide).
class NightCutoffNotice extends ConsumerWidget {
  const NightCutoffNotice({super.key, required this.day});
  final int day;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(activeSkillProvider) != CompanionSkill.nightGuide || day != todayEpochDay()) return const SizedBox.shrink();
    final st = ref.watch(skillStateProvider);
    final now = ref.watch(clockProvider)();
    final phase = nightPhase(now.hour * 60 + now.minute, st.cutoffMin, st.windDownMin);
    if (phase == NightPhase.day || phase == NightPhase.closingSoon) return const SizedBox.shrink();
    return InfoBanner(
      icon: Icons.bedtime_rounded,
      accent: skillColor(CompanionSkill.nightGuide),
      title: 'Past your ${clockLabel(st.cutoffMin)} cutoff',
      text: "Glim: still hungry? Something light like tea, yoghurt or fruit keeps tonight's sleep easy.",
    );
  }
}

// =================================================================================================================
// Skill bodies (compact on Today, full on the skill hub)

class SkillBody extends StatelessWidget {
  const SkillBody({super.key, required this.skill, required this.day, required this.full});
  final CompanionSkill skill;
  final int day;
  final bool full;
  @override
  Widget build(BuildContext context) => switch (skill) {
        CompanionSkill.streakShield => _ShieldBody(full: full),
        CompanionSkill.insightForecast => InsightForecastPanel(compact: !full),
        CompanionSkill.quickLogDeck => QuickLogDeck(day: day, full: full),
        CompanionSkill.recoveryMode => _RecoveryBody(day: day, full: full),
        CompanionSkill.goalProfiles => _ProfilesBody(day: day, full: full),
        CompanionSkill.harmonyBalance => _HarmonyBody(day: day, full: full),
        CompanionSkill.hardMode => _HardModeBody(day: day, full: full),
        CompanionSkill.trailblazer => _TrailBody(day: day, full: full),
        CompanionSkill.moonlightFasting => MoonlightFastingPanel(full: full),
        CompanionSkill.greenStreak => _GreenBody(day: day, full: full),
        CompanionSkill.lightDay => _LightBody(day: day, full: full),
        CompanionSkill.mealStash => _StashBody(day: day, full: full),
        CompanionSkill.nightGuide => _NightBody(day: day, full: full),
      };
}

TextStyle? _muted(BuildContext c) => c.tt.bodySmall?.copyWith(color: c.cs.onSurfaceVariant);

Widget _stat(BuildContext context, String label, String value, {String unit = '', Color? accent}) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
            color: const Color(0x0AFFFFFF), borderRadius: BorderRadius.circular(14), border: Border.all(color: context.bx.cardBorder)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant, letterSpacing: 0.7, fontSize: 10)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: ValueUnit(value, unit, style: context.tt.titleLarge?.copyWith(color: accent)),
          ),
        ]),
      ),
    );

Widget _gap([double h = 10]) => SizedBox(height: h);

class _Stepper extends StatelessWidget {
  const _Stepper({required this.label, required this.onMinus, required this.onPlus, this.accent});
  final String label;
  final VoidCallback? onMinus, onPlus;
  final Color? accent;
  @override
  Widget build(BuildContext context) {
    Widget b(IconData i, VoidCallback? on, String tip) => InkResponse(
          onTap: on,
          radius: 18,
          child: Tooltip(
            message: tip,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0x14FFFFFF), border: Border.all(color: context.bx.cardBorder)),
              child: Icon(i, size: 16, color: on == null ? C.ink400 : (accent ?? context.cs.onSurface)),
            ),
          ),
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      b(Icons.remove_rounded, onMinus, 'Less'),
      Container(
        constraints: const BoxConstraints(minWidth: 44),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text(label, style: context.tt.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
      ),
      b(Icons.add_rounded, onPlus, 'More'),
    ]);
  }
}

Future<void> _log(BuildContext context, WidgetRef ref, List<FoodEntry> entries, String what) async {
  for (final e in entries) {
    await ref.read(foodRepoProvider).add(e);
  }
  if (context.mounted) showSnack(context, 'Logged $what');
}

MealType _mealNow() => MealType.forHour(DateTime.now().hour);

FoodEntry _ideaEntry(MealIdea m, int day) => FoodEntry(
    name: m.name,
    servingDescription: m.serving,
    calories: m.kcal,
    proteinG: round1(m.p),
    carbsG: round1(m.c),
    fatG: round1(m.f),
    mealType: _mealNow(),
    epochDay: day,
    createdAtMillis: DateTime.now().millisecondsSinceEpoch,
    source: m.recipeId != null ? EntrySource.recipe : EntrySource.manual);

class _IdeaRow extends ConsumerWidget {
  const _IdeaRow(this.m, this.day, {this.tint});
  final MealIdea m;
  final int day;
  final Color? tint;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
          decoration: BoxDecoration(
              color: const Color(0x08FFFFFF), borderRadius: BorderRadius.circular(14), border: Border.all(color: context.bx.cardBorder)),
          child: Row(children: [
            FoodAvatar(_ideaEntry(m, day), size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(m.name, style: context.tt.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  if (m.recipeId != null) ...[const SizedBox(width: 6), const Tag('Recipe', color: C.recipe)],
                ]),
                Text('${m.kcal} kcal · ${fmtNum(round1(m.p))}P ${fmtNum(round1(m.c))}C ${fmtNum(round1(m.f))}F', style: _muted(context)),
              ]),
            ),
            IconButton(
              tooltip: 'Log ${m.name}',
              onPressed: () => _log(context, ref, [_ideaEntry(m, day)], m.name),
              icon: Icon(Icons.add_circle_rounded, color: tint ?? C.lime),
            ),
          ]),
        ),
      );
}

// ---- Knight: Streak Shield
class _ShieldBody extends ConsumerWidget {
  const _ShieldBody({required this.full});
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(streakInfoProvider);
    final col = skillColor(CompanionSkill.streakShield);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Stack(alignment: Alignment.center, children: [
          Icon(Icons.shield_rounded, size: 56, color: r.shieldReady ? col : C.ink400,
              shadows: r.shieldReady ? [Shadow(color: col.withValues(alpha: 0.7), blurRadius: 18)] : null),
          Text('${r.streak}', style: context.tt.titleLarge?.copyWith(color: C.bg, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r.streak}-day streak', style: context.tt.titleMedium),
            const SizedBox(height: 2),
            Text(
                r.shieldReady
                    ? 'Shield ready. Miss a day and I hold the line.'
                    : 'Shield recharging until ${formatEpochDay(r.shieldReadyDay ?? todayEpochDay(), 'EEE d MMM')}.',
                style: _muted(context)),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: (r.shieldReady ? col : C.ink400).withValues(alpha: 0.14),
            border: Border.all(color: (r.shieldReady ? col : C.ink400).withValues(alpha: 0.5)),
          ),
          child: Text(r.shieldReady ? '1 shield' : '0 shields',
              style: context.tt.labelSmall?.copyWith(color: r.shieldReady ? col : C.ink600, fontWeight: FontWeight.w700)),
        ),
      ]),
      if (full) ...[
        _gap(14),
        Text('Saved days', style: context.tt.titleSmall),
        _gap(6),
        if (r.shieldedDays.isEmpty)
          Text('No saves yet. The shield auto-triggers on a missed day, once every 7 days.', style: _muted(context))
        else
          for (final d in r.shieldedDays.reversed.take(6))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(children: [
                Icon(Icons.shield_rounded, size: 14, color: col),
                const SizedBox(width: 8),
                Text('${formatEpochDay(d)}: streak saved', style: context.tt.bodyMedium),
              ]),
            ),
      ],
    ]);
  }
}

// ---- Mage: Insight Forecast (also shown on Insights)
class InsightForecastPanel extends ConsumerWidget {
  const InsightForecastPanel({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final st = ref.watch(skillStateProvider);
    final weights = ref.watch(weightsProvider).value ?? const <WeightEntry>[];
    final today = todayEpochDay();
    final col = skillColor(CompanionSkill.insightForecast);
    final base = forecastWeight(weights, s.weightGoalKg, today);
    final what = forecastWeight(weights, s.weightGoalKg, today, kcalDelta: st.whatIfKcal);
    if (s.weightGoalKg <= 0) return Text('Set a goal weight on the Weight screen and I will read the stars.', style: _muted(context));
    if (base == null || what == null) {
      return Row(children: [
        Expanded(child: Text('Log at least two weigh-ins on different days to unlock your forecast.', style: _muted(context))),
        TextButton(onPressed: () => context.push('/more/weight'), child: const Text('Weigh in')),
      ]);
    }
    String when(WeightForecast f) => f.goalDay == null ? 'Not on this trend' : formatEpochDay(f.goalDay!, 'd MMM yyyy');
    final shift = (base.goalDay != null && what.goalDay != null) ? what.goalDay! - base.goalDay! : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('GOAL ${formatKg(s.weightGoalKg)} KG · PROJECTED', style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant, letterSpacing: 1)),
      _gap(2),
      Text(when(what), style: context.tt.headlineSmall?.copyWith(color: what.goalDay == null ? C.ink600 : col)),
      Text(
          '${what.kgPerWeek >= 0 ? '+' : ''}${what.kgPerWeek.toStringAsFixed(2)} kg/week trend · ${base.points} weigh-ins'
          '${what.goalDay != null ? ' · ${what.goalDay! - today} days' : ''}',
          style: _muted(context)),
      if (!compact) ...[
        _gap(14),
        Row(children: [
          Text('What if I ate', style: context.tt.titleSmall),
          const Spacer(),
          Text('${st.whatIfKcal > 0 ? '+' : ''}${st.whatIfKcal} kcal/day',
              style: context.tt.labelLarge?.copyWith(color: st.whatIfKcal == 0 ? context.cs.onSurface : col)),
        ]),
        Slider(
          value: st.whatIfKcal.toDouble(),
          min: -500,
          max: 500,
          divisions: 20,
          activeColor: col,
          label: '${st.whatIfKcal} kcal',
          onChanged: (v) => ref.read(skillStateProvider.notifier).update((x) => x.copyWith(whatIfKcal: v.round())),
        ),
        Text(
            st.whatIfKcal == 0
                ? 'Drag to see how eating more or less each day moves the date.'
                : shift == null
                    ? 'At this intake the trend no longer reaches your goal.'
                    : shift == 0
                        ? 'Barely moves the date.'
                        : '${shift.abs()} days ${shift > 0 ? 'later' : 'sooner'} than your current pace (${when(base)}).',
            style: _muted(context)),
        _gap(6),
        Text('Linear trend of your last 90 days of weigh-ins; ~7,700 kcal ≈ 1 kg. An estimate, not a promise.',
            style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
      ],
    ]);
  }
}

// ---- Ranger: Quick-Log Deck
class QuickLogDeck extends ConsumerWidget {
  const QuickLogDeck({super.key, required this.day, this.full = false});
  final int day;
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(recentEntriesProvider).value ?? const <FoodEntry>[];
    final favs = topFoods(recent, limit: full ? 10 : 6);
    if (favs.isEmpty) return Text('Log a few meals and your favourites will land here as one-tap cards.', style: _muted(context));
    return SizedBox(
      height: 196,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: favs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, i) => _DeckCard(favs[i], day),
      ),
    );
  }
}

class _DeckCard extends ConsumerStatefulWidget {
  const _DeckCard(this.fav, this.day);
  final FavoriteFood fav;
  final int day;
  @override
  ConsumerState<_DeckCard> createState() => _DeckCardState();
}

class _DeckCardState extends ConsumerState<_DeckCard> {
  double portion = 1;
  @override
  Widget build(BuildContext context) {
    final e = widget.fav.entry;
    final col = skillColor(CompanionSkill.quickLogDeck);
    return Container(
      width: 150,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x14FFFFFF), Color(0x08FFFFFF)]),
        border: Border.all(color: col.withValues(alpha: 0.28)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          FoodAvatar(e, size: 30),
          const Spacer(),
          Text('${widget.fav.count}×', style: context.tt.labelSmall?.copyWith(color: col, fontWeight: FontWeight.w700)),
        ]),
        _gap(8),
        Text(e.name, style: context.tt.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
        Text('${(e.calories * portion).round()} kcal', style: _muted(context)),
        const Spacer(),
        Row(children: [
          _Stepper(
            label: '${fmtNum(portion)}×',
            onMinus: portion > 0.5 ? () => setState(() => portion -= 0.5) : null,
            onPlus: portion < 4 ? () => setState(() => portion += 0.5) : null,
            accent: col,
          ),
        ]),
        _gap(6),
        SizedBox(
          width: double.infinity,
          height: 30,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: col, foregroundColor: C.bg, padding: EdgeInsets.zero),
            onPressed: () => _log(context, ref, [scaledEntry(e, portion, widget.day, _mealNow(), DateTime.now().millisecondsSinceEpoch)], e.name),
            child: const Text('Log', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ]),
    );
  }
}

// ---- Healer: Recovery Mode
class _RecoveryBody extends ConsumerWidget {
  const _RecoveryBody({required this.day, required this.full});
  final int day;
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(skillStateProvider);
    final ctl = ref.read(skillStateProvider.notifier);
    final s = ref.watch(settingsProvider);
    final on = st.recoveryDays.contains(day);
    final col = skillColor(CompanionSkill.recoveryMode);
    final water = (ref.watch(waterForDayProvider(day)).value ?? const <WaterLog>[]).fold<int>(0, (a, w) => a + w.amountMl);
    final extra = (s.calorieGoal * st.recoveryBoostPct / 100).round();
    final sleep = st.sleepHours[day];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(on ? 'Recovery day is on' : 'Rest or sick day?', style: context.tt.titleMedium),
            Text(on ? '+$extra kcal today and your streak is safe. Be gentle with yourself.' : 'Raise today\'s target by ${st.recoveryBoostPct}% and pause the streak pressure.',
                style: _muted(context)),
          ]),
        ),
        Switch(
          value: on,
          activeThumbColor: col,
          onChanged: (v) => ctl.update((x) => x.copyWith(recoveryDays: v ? {...x.recoveryDays, day} : ({...x.recoveryDays}..remove(day)))),
        ),
      ]),
      if (full || on) ...[
        _gap(8),
        Wrap(spacing: 8, children: [
          for (final p in const [5, 10, 15, 20])
            PillChip('+$p%', selected: st.recoveryBoostPct == p, accent: col, onTap: () => ctl.update((x) => x.copyWith(recoveryBoostPct: p))),
        ]),
      ],
      if (on) ...[
        _gap(12),
        _PromptRow(
          icon: Icons.water_drop_rounded,
          tint: C.water,
          title: 'Hydrate: ${formatMl(water)} / ${formatMl(s.waterGoalMl)} ml',
          text: water >= s.waterGoalMl ? 'Lovely. Keep sipping slowly.' : 'A glass now helps your body recover.',
          action: _MiniAction('+250', C.water, () => ref.read(waterRepoProvider).insert(
              WaterLog(epochDay: day, amountMl: 250, createdAtMillis: DateTime.now().millisecondsSinceEpoch))),
        ),
        _gap(8),
        _PromptRow(
          icon: Icons.bedtime_rounded,
          tint: C.purple,
          title: sleep == null ? 'How did you sleep?' : 'Slept ${fmtNum(sleep)} h',
          text: 'Aim for 8 h tonight. Lights out by 22:30 and leave the phone outside the bed.',
          action: _Stepper(
            label: sleep == null ? '–' : '${fmtNum(sleep)}h',
            onMinus: (sleep ?? 0) > 0 ? () => ctl.update((x) => x.copyWith(sleepHours: {...x.sleepHours, day: (sleep ?? 7.5) - 0.5})) : null,
            onPlus: (sleep ?? 0) < 14 ? () => ctl.update((x) => x.copyWith(sleepHours: {...x.sleepHours, day: (sleep ?? 7) + 0.5})) : null,
            accent: C.purple,
          ),
        ),
      ],
      if (full) ...[
        _gap(10),
        Text('Sleep is entered by hand; KCALORA doesn\'t read a sleep tracker.', style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
      ],
    ]);
  }
}

class _PromptRow extends StatelessWidget {
  const _PromptRow({required this.icon, required this.tint, required this.title, required this.text, this.action});
  final IconData icon;
  final Color tint;
  final String title, text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: tint.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(14), border: Border.all(color: tint.withValues(alpha: 0.25))),
        child: Row(children: [
          TintedIcon(icon, tint, size: 32, circle: true),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.tt.titleSmall),
              Text(text, style: _muted(context)?.copyWith(fontSize: 11.5)),
            ]),
          ),
          if (action != null) ...[const SizedBox(width: 6), action!],
        ]),
      );
}

class _MiniAction extends StatelessWidget {
  const _MiniAction(this.text, this.color, this.onTap);
  final String text;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: color.withValues(alpha: 0.14),
        shape: StadiumBorder(side: BorderSide(color: color.withValues(alpha: 0.45))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(text, style: context.tt.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w700)),
          ),
        ),
      );
}

// ---- God: Goal Profiles
class _ProfilesBody extends ConsumerWidget {
  const _ProfilesBody({required this.day, required this.full});
  final int day;
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final st = ref.watch(skillStateProvider);
    final ctl = ref.read(skillStateProvider.notifier);
    final t = ref.watch(targetsProvider(day));
    final col = skillColor(CompanionSkill.goalProfiles);
    final profiles = st.profiles.isEmpty ? GoalProfile.seeded(s) : st.profiles;
    Future<void> activate(String? id) => ctl.update((x) => x.copyWith(profiles: x.profiles.isEmpty ? profiles : null, activeProfileId: () => id));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(children: [
          PillChip('Base', selected: st.activeProfile == null, accent: col, onTap: () => activate(null)),
          for (final p in profiles)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: PillChip(p.name, selected: st.activeProfileId == p.id, accent: col, onTap: () => activate(p.id)),
            ),
        ]),
      ),
      _gap(12),
      Row(children: [
        _stat(context, 'Kcal', thousands(t.kcal), accent: col),
        const SizedBox(width: 8),
        _stat(context, 'Protein', '${t.proteinG}', unit: 'g', accent: C.protein),
        const SizedBox(width: 8),
        _stat(context, 'Carbs', '${t.carbsG}', unit: 'g', accent: C.carbs),
        const SizedBox(width: 8),
        _stat(context, 'Fat', '${t.fatG}', unit: 'g', accent: C.fat),
      ]),
      _gap(8),
      Text(st.activeProfile == null ? 'Base targets from your body goal.' : 'The ${st.activeProfile!.name} profile now drives Today.',
          style: _muted(context)),
      if (full) ...[
        _gap(14),
        for (final p in profiles)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              decoration: BoxDecoration(
                  color: const Color(0x08FFFFFF), borderRadius: BorderRadius.circular(14), border: Border.all(color: context.bx.cardBorder)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.name, style: context.tt.titleSmall),
                    Text('${thousands(p.kcal)} kcal · ${p.proteinG}P ${p.carbsG}C ${p.fatG}F', style: _muted(context)),
                  ]),
                ),
                IconButton(
                    tooltip: 'Edit ${p.name}',
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    onPressed: () => _editProfile(context, ref, profiles, p)),
                IconButton(
                    tooltip: 'Delete ${p.name}',
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    onPressed: () => ctl.update((x) => x.copyWith(
                        profiles: [for (final q in profiles) if (q.id != p.id) q],
                        activeProfileId: () => x.activeProfileId == p.id ? null : x.activeProfileId))),
              ]),
            ),
          ),
        SecondaryButton('New profile', icon: Icons.add_rounded, onPressed: () => _editProfile(context, ref, profiles, null)),
      ],
    ]);
  }

  Future<void> _editProfile(BuildContext context, WidgetRef ref, List<GoalProfile> all, GoalProfile? p) async {
    final s = ref.read(settingsProvider);
    final name = TextEditingController(text: p?.name ?? 'Custom');
    final k = TextEditingController(text: '${p?.kcal ?? s.calorieGoal}');
    final pr = TextEditingController(text: '${p?.proteinG ?? s.proteinGoalG}');
    final c = TextEditingController(text: '${p?.carbsG ?? s.carbsGoalG}');
    final f = TextEditingController(text: '${p?.fatG ?? s.fatGoalG}');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(p == null ? 'New goal profile' : 'Edit ${p.name}', style: ctx.tt.titleLarge),
          _gap(14),
          BitelyTextField(controller: name, label: 'Name'),
          _gap(10),
          BitelyTextField(controller: k, label: 'Calories', suffix: 'kcal', digitsOnly: true),
          _gap(10),
          Row(children: [
            Expanded(child: BitelyTextField(controller: pr, label: 'Protein', suffix: 'g', digitsOnly: true)),
            const SizedBox(width: 8),
            Expanded(child: BitelyTextField(controller: c, label: 'Carbs', suffix: 'g', digitsOnly: true)),
            const SizedBox(width: 8),
            Expanded(child: BitelyTextField(controller: f, label: 'Fat', suffix: 'g', digitsOnly: true)),
          ]),
          _gap(16),
          GradientButton('Save profile', onPressed: () => Navigator.pop(ctx, true)),
        ]),
      ),
    );
    if (ok != true) return;
    int n(TextEditingController t, int d) => (int.tryParse(t.text.trim()) ?? d).clamp(0, 9999);
    final next = GoalProfile(
      id: p?.id ?? 'p${DateTime.now().millisecondsSinceEpoch}',
      name: name.text.trim().isEmpty ? 'Custom' : name.text.trim(),
      kcal: n(k, s.calorieGoal).clamp(800, 9999),
      proteinG: n(pr, s.proteinGoalG),
      carbsG: n(c, s.carbsGoalG),
      fatG: n(f, s.fatGoalG),
    );
    await ref.read(skillStateProvider.notifier).update((x) => x.copyWith(
        profiles: p == null ? [...all, next] : [for (final q in all) q.id == p.id ? next : q]));
  }
}

// ---- Goddess: Harmony Balance
List<MealIdea> _candidates(WidgetRef ref) => [
      for (final r in ref.watch(recipesProvider).value ?? const <RecipeWithIngredients>[]) MealIdea.recipe(r),
      for (final f in topFoods(ref.watch(recentEntriesProvider).value ?? const <FoodEntry>[], limit: 30)) MealIdea.food(f.entry),
    ];

class _HarmonyBody extends ConsumerWidget {
  const _HarmonyBody({required this.day, required this.full});
  final int day;
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(entriesForDayProvider(day)).value ?? const <FoodEntry>[];
    final t = ref.watch(targetsProvider(day));
    final h = harmonize(
      t: t,
      kcal: entries.fold(0, (a, e) => a + e.calories),
      p: entries.fold(0.0, (a, e) => a + e.proteinG),
      c: entries.fold(0.0, (a, e) => a + e.carbsG),
      f: entries.fold(0.0, (a, e) => a + e.fatG),
      candidates: _candidates(ref),
      maxIdeas: full ? 5 : 2,
    );
    final col = skillColor(CompanionSkill.harmonyBalance);
    final (focusName, focusColor) = switch (h.focus) {
      Macro.protein => ('protein', C.protein),
      Macro.carbs => ('carbs', C.carbs),
      Macro.fat => ('healthy fats', C.fat),
      null => ('', col),
    };
    Widget rem(String l, double r, int g, Color c) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${fmtNum(r.roundToDouble())} g', style: context.tt.titleMedium?.copyWith(color: c)),
            Text('$l left', style: _muted(context)?.copyWith(fontSize: 11)),
            const SizedBox(height: 4),
            ProgressBar(g <= 0 ? 0 : 1 - r / g, color: c),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
          h.remKcal <= 0
              ? 'Your budget is spent for today. Rest in balance.'
              : h.focus == null
                  ? 'Beautifully balanced. Anything light keeps you in harmony.'
                  : 'Prioritise $focusName for the rest of today.',
          style: context.tt.titleMedium?.copyWith(color: h.focus == null ? null : focusColor)),
      Text('${thousands(h.remKcal.clamp(0, 99999))} kcal left to share between your macros.', style: _muted(context)),
      _gap(12),
      Row(children: [
        rem('Protein', h.remP, t.proteinG, C.protein),
        const SizedBox(width: 12),
        rem('Carbs', h.remC, t.carbsG, C.carbs),
        const SizedBox(width: 12),
        rem('Fat', h.remF, t.fatG, C.fat),
      ]),
      if (h.ideas.isNotEmpty) ...[
        _gap(12),
        Text('Fits what is left', style: context.tt.titleSmall),
        for (final m in h.ideas) _IdeaRow(m, day, tint: col),
      ],
    ]);
  }
}

// ---- Demon: Hard Mode
class _HardModeBody extends ConsumerWidget {
  const _HardModeBody({required this.day, required this.full});
  final int day;
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(skillStateProvider);
    final ctl = ref.read(skillStateProvider.notifier);
    final s = ref.watch(settingsProvider);
    final entries = ref.watch(entriesForDayProvider(day)).value ?? const <FoodEntry>[];
    final totals = ref.watch(dailyTotalsProvider).value ?? const <DayTotals>[];
    final kcal = entries.fold<int>(0, (a, e) => a + e.calories);
    final cap = ref.watch(targetsProvider(day)).kcal;
    final today = todayEpochDay();
    final col = skillColor(CompanionSkill.hardMode);
    final noCheat = skillStreak(
      byDay: {for (final t in totals) t.epochDay: t.calories},
      goalFor: (_) => s.calorieGoal,
      today: today,
      strict: true,
      failDays: {for (final e in st.cheats.entries) if (e.value > 0) e.key},
    ).streak;
    final week = [for (var d = today - 6; d <= today; d++) st.cheats[d] ?? 0].fold(0, (a, b) => a + b);
    final total = st.cheats.values.fold(0, (a, b) => a + b);
    final todayCheats = st.cheats[day] ?? 0;
    final left = cap - kcal;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(left >= 0 ? '${thousands(left)} kcal under the cap. Stay sharp.' : 'Over by ${thousands(-left)}. No excuses.',
          style: context.tt.titleMedium?.copyWith(color: left >= 0 ? null : C.danger)),
      Text('Hard cap ${thousands(cap)} kcal, zero tolerance.', style: _muted(context)),
      _gap(12),
      Row(children: [
        _stat(context, 'No-cheat', '$noCheat', unit: noCheat == 1 ? 'day' : 'days', accent: col),
        const SizedBox(width: 8),
        _stat(context, 'Cheats 7d', '$week'),
        const SizedBox(width: 8),
        _stat(context, 'All time', '$total'),
      ]),
      _gap(10),
      Row(children: [
        Expanded(
          child: SecondaryButton('Log a cheat', icon: Icons.add_rounded, onPressed: () {
            ctl.update((x) => x.copyWith(cheats: {...x.cheats, day: (x.cheats[day] ?? 0) + 1}));
            showSnack(context, 'Logged. Owning it is step one. Now reset.');
          }),
        ),
        if (todayCheats > 0) ...[
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => ctl.update((x) => x.copyWith(cheats: {...x.cheats, day: todayCheats - 1})),
            child: Text('Undo ($todayCheats)'),
          ),
        ],
      ]),
    ]);
  }
}

// ---- Elf Ranger: Trailblazer
class _TrailBody extends ConsumerWidget {
  const _TrailBody({required this.day, required this.full});
  final int day;
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(skillStateProvider);
    final ctl = ref.read(skillStateProvider.notifier);
    final steps = st.steps[day] ?? 0;
    final col = skillColor(CompanionSkill.trailblazer);
    final demo = st.demoStepDays.contains(day);
    void set(int v, {bool isDemo = false}) => ctl.update((x) => x.copyWith(
        steps: {...x.steps, day: v.clamp(0, 99999)},
        demoStepDays: isDemo ? {...x.demoStepDays, day} : ({...x.demoStepDays}..remove(day))));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(thousands(steps), style: context.tt.headlineMedium?.copyWith(color: col)),
        const SizedBox(width: 6),
        Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('steps', style: _muted(context))),
        if (demo) ...[const SizedBox(width: 8), const Padding(padding: EdgeInsets.only(bottom: 5), child: DemoBadge(label: 'Demo steps'))],
        const Spacer(),
        _Stepper(
          label: '1k',
          onMinus: steps > 0 ? () => set(steps - 1000) : null,
          onPlus: () => set(steps + 1000),
          accent: col,
        ),
      ]),
      _gap(8),
      ProgressBar(steps / kActiveDaySteps, color: col),
      _gap(8),
      Row(children: [
        Icon(Icons.local_fire_department_rounded, size: 16, color: col),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
              steps == 0
                  ? 'Log your steps to earn calories back into today.'
                  : '+${stepKcal(steps)} kcal earned back${steps >= kActiveDaySteps ? ' · +$kActiveDayBonus active-day bonus' : ' · ${thousands(kActiveDaySteps - steps)} to the active-day bonus'}',
              style: context.tt.labelLarge),
        ),
      ]),
      _gap(10),
      Row(children: [
        Expanded(child: SecondaryButton('Enter steps', icon: Icons.edit_rounded, onPressed: () => _enter(context, steps, set))),
        const SizedBox(width: 8),
        Expanded(child: SecondaryButton('Demo sync', icon: Icons.sync_rounded, onPressed: () => set(demoStepsFor(day), isDemo: true))),
      ]),
      if (full) ...[
        _gap(10),
        Text('No step sensor or health app is connected: enter steps by hand, or use Demo sync for an on-device sample count. '
            '~0.04 kcal per step is added to your budget, plus $kActiveDayBonus kcal at ${thousands(kActiveDaySteps)} steps.',
            style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
      ],
    ]);
  }

  Future<void> _enter(BuildContext context, int current, void Function(int, {bool isDemo}) set) async {
    final t = TextEditingController(text: current == 0 ? '' : '$current');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Steps today'),
        content: BitelyTextField(controller: t, label: 'Steps', digitsOnly: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(t.text.trim())), child: const Text('Save')),
        ],
      ),
    );
    if (v != null) set(v);
  }
}

// ---- Elf Mystic: Moonlight Fasting (also on the Fasting screen)
class MoonlightFastingPanel extends ConsumerWidget {
  const MoonlightFastingPanel({super.key, this.full = false});
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(skillStateProvider);
    final ctl = ref.read(skillStateProvider.notifier);
    final fasts = ref.watch(completedFastsProvider).value ?? const <FastSession>[];
    final active = ref.watch(activeFastProvider).value;
    final stats = fastStats(fasts);
    final month = fastStats(fasts, sinceMillis: DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch);
    final col = skillColor(CompanionSkill.moonlightFasting);
    Future<void> start(int h) async {
      if (active != null) {
        showSnack(context, 'End the current fast first.');
        return;
      }
      final id = await ref.read(fastRepoProvider).startIfIdle(
          FastSession(startMillis: DateTime.now().millisecondsSinceEpoch, targetHours: h, presetLabel: windowLabel(h)));
      if (context.mounted) showSnack(context, id == null ? 'End the current fast first.' : 'Moonlight fast ${windowLabel(h)} started');
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        _stat(context, 'Avg fast', stats.avgHours.toStringAsFixed(1), unit: 'h', accent: col),
        const SizedBox(width: 8),
        _stat(context, 'Longest', stats.longestHours.toStringAsFixed(1), unit: 'h'),
        const SizedBox(width: 8),
        _stat(context, 'Adherence', '${stats.adherencePct}', unit: '%'),
      ]),
      _gap(6),
      Text(stats.count == 0 ? 'Complete a fast to see your rhythm.' : '${stats.count} fasts logged · ${month.count} in the last 30 days (${month.adherencePct}% hit target)',
          style: _muted(context)),
      _gap(12),
      Text('Your windows', style: context.tt.titleSmall),
      _gap(8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final h in st.fastWindows)
          InputChip(
            avatar: Icon(Icons.nightlight_round, size: 16, color: col),
            label: Text(windowLabel(h)),
            onPressed: () => start(h),
            onDeleted: full ? () => ctl.update((x) => x.copyWith(fastWindows: [...x.fastWindows]..remove(h))) : null,
            tooltip: 'Start a ${windowLabel(h)} fast',
          ),
        ActionChip(
          avatar: const Icon(Icons.add_rounded, size: 16),
          label: const Text('Custom window'),
          onPressed: () async {
            final h = await _pickHours(context);
            if (h != null && !st.fastWindows.contains(h)) {
              await ctl.update((x) => x.copyWith(fastWindows: [...x.fastWindows, h]..sort()));
            }
          },
        ),
      ]),
      if (st.fastWindows.isEmpty) ...[_gap(6), Text('Save windows like 14:10 or 22:2, then tap to start.', style: _muted(context))],
    ]);
  }

  Future<int?> _pickHours(BuildContext context) => showModalBottomSheet<int>(
        context: context,
        builder: (ctx) {
          var h = 15;
          return StatefulBuilder(
            builder: (ctx, set) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Custom fasting window', style: ctx.tt.titleLarge),
                _gap(4),
                Text('${windowLabel(h)}  ·  fast $h h, eat ${24 - h} h', style: ctx.tt.headlineSmall?.copyWith(color: skillColor(CompanionSkill.moonlightFasting))),
                Slider(value: h.toDouble(), min: 12, max: 23, divisions: 11, onChanged: (v) => set(() => h = v.round())),
                GradientButton('Save window', onPressed: () => Navigator.pop(ctx, h)),
              ]),
            ),
          );
        },
      );
}

// ---- Sprig: Green Streak
class _GreenBody extends ConsumerWidget {
  const _GreenBody({required this.day, required this.full});
  final int day;
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(skillStateProvider);
    final ctl = ref.read(skillStateProvider.notifier);
    final col = skillColor(CompanionSkill.greenStreak);
    final fiber = st.fiberG[day] ?? 0;
    final veg = st.veggies[day] ?? 0;
    final plant = st.plantDays.contains(day);
    final streak = consecutiveDays(st.plantDays, todayEpochDay());
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.eco_rounded, color: col, size: 26, shadows: [Shadow(color: col.withValues(alpha: 0.6), blurRadius: 12)]),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(plant ? 'Plant-based day: growing!' : 'Make today plant-based?', style: context.tt.titleMedium),
            Text('Green streak: $streak ${streak == 1 ? 'day' : 'days'}', style: _muted(context)),
          ]),
        ),
        Switch(
          value: plant,
          activeThumbColor: col,
          onChanged: (v) => ctl.update((x) => x.copyWith(plantDays: v ? {...x.plantDays, day} : ({...x.plantDays}..remove(day)))),
        ),
      ]),
      _gap(10),
      Row(children: [
        Expanded(
          child: _CounterTile(
            label: 'Fibre',
            value: '${fmtNum(fiber)} / ${st.fiberGoalG} g',
            progress: fiber / st.fiberGoalG,
            color: col,
            onMinus: fiber > 0 ? () => ctl.update((x) => x.copyWith(fiberG: {...x.fiberG, day: (fiber - 5).clamp(0, 200).toDouble()})) : null,
            onPlus: () => ctl.update((x) => x.copyWith(fiberG: {...x.fiberG, day: fiber + 5})),
            step: '5 g',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _CounterTile(
            label: 'Veggies',
            value: '$veg / ${st.veggieGoal}',
            progress: veg / st.veggieGoal,
            color: C.teal,
            onMinus: veg > 0 ? () => ctl.update((x) => x.copyWith(veggies: {...x.veggies, day: veg - 1})) : null,
            onPlus: () => ctl.update((x) => x.copyWith(veggies: {...x.veggies, day: veg + 1})),
            step: '1',
          ),
        ),
      ]),
      if (full) ...[
        _gap(10),
        Text('Fibre and veggie servings are entered by hand (food entries don\'t carry fibre data).',
            style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
      ],
    ]);
  }
}

class _CounterTile extends StatelessWidget {
  const _CounterTile({required this.label, required this.value, required this.progress, required this.color, this.onMinus, this.onPlus, required this.step});
  final String label, value, step;
  final double progress;
  final Color color;
  final VoidCallback? onMinus, onPlus;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: const Color(0x0AFFFFFF), borderRadius: BorderRadius.circular(14), border: Border.all(color: context.bx.cardBorder)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(), style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant, letterSpacing: 0.7, fontSize: 10)),
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: context.tt.titleMedium?.copyWith(color: color))),
          const SizedBox(height: 6),
          ProgressBar(progress, color: color),
          const SizedBox(height: 8),
          _Stepper(label: step, onMinus: onMinus, onPlus: onPlus, accent: color),
        ]),
      );
}

// ---- Puff: Light Day
class _LightBody extends ConsumerWidget {
  const _LightBody({required this.day, required this.full});
  final int day;
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final st = ref.watch(skillStateProvider);
    final logs = ref.watch(waterForDayProvider(day)).value ?? const <WaterLog>[];
    final now = ref.watch(clockProvider)();
    final ml = logs.fold<int>(0, (a, w) => a + w.amountMl);
    final last = logs.isEmpty ? null : logs.map((w) => w.createdAtMillis).reduce((a, b) => a > b ? a : b);
    final due = minutesToNextSip(last, now.millisecondsSinceEpoch, st.sipIntervalMin);
    final pace = waterPaceMl(s.waterGoalMl, now.hour, now.minute);
    final col = skillColor(CompanionSkill.lightDay);
    final ideas = [
      for (final r in ref.watch(recipesProvider).value ?? const <RecipeWithIngredients>[])
        if (isLowCal(r.caloriesPerServing)) MealIdea.recipe(r),
      for (final f in topFoods(ref.watch(recentEntriesProvider).value ?? const <FoodEntry>[], limit: 30))
        if (isLowCal(f.entry.calories, meal: false)) MealIdea.food(f.entry),
    ]..sort((a, b) => a.kcal.compareTo(b.kcal));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _PromptRow(
        icon: Icons.water_drop_rounded,
        tint: col,
        title: due == 0 ? 'Sip time! A glass of water now.' : 'Next sip in $due min',
        text: '${formatMl(ml)} ml so far · pace ${formatMl(pace)} ml by now${ml >= pace ? ' (ahead!)' : ''}',
        action: _MiniAction('+250', col, () => ref.read(waterRepoProvider).insert(
            WaterLog(epochDay: day, amountMl: 250, createdAtMillis: DateTime.now().millisecondsSinceEpoch))),
      ),
      if (full) ...[
        _gap(10),
        Row(children: [
          Text('Check-in every', style: context.tt.titleSmall),
          const Spacer(),
          for (final m in const [45, 60, 90])
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: PillChip('${m}m',
                  selected: st.sipIntervalMin == m,
                  accent: col,
                  onTap: () => ref.read(skillStateProvider.notifier).update((x) => x.copyWith(sipIntervalMin: m))),
            ),
        ]),
        _gap(4),
        Text('Check-ins show here while KCALORA is open. The app doesn\'t send background notifications.',
            style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
      ],
      _gap(12),
      Text('Light picks', style: context.tt.titleSmall),
      if (ideas.isEmpty)
        Padding(padding: const EdgeInsets.only(top: 4), child: Text('Recipes under 400 kcal a serving and snacks under 200 kcal show up here.', style: _muted(context)))
      else
        for (final m in ideas.take(full ? 6 : 2)) _IdeaRow(m, day, tint: col),
    ]);
  }
}

// ---- Nib: Meal Stash
class _StashBody extends ConsumerWidget {
  const _StashBody({required this.day, required this.full});
  final int day;
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(skillStateProvider);
    final ctl = ref.read(skillStateProvider.notifier);
    final col = skillColor(CompanionSkill.mealStash);
    final weekday = DateTime.now().weekday;
    final todayPrep = st.prep.where((p) => p.weekday == weekday).toList();
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('Combos', style: context.tt.titleSmall),
        const Spacer(),
        TextButton.icon(onPressed: () => _stash(context, ref), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Stash a meal')),
      ]),
      if (st.combos.isEmpty)
        Text('Save a logged meal as a combo, then log it again in one tap.', style: _muted(context))
      else
        for (final (i, c) in st.combos.indexed.take(full ? 20 : 3))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              decoration: BoxDecoration(
                  color: col.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(14), border: Border.all(color: col.withValues(alpha: 0.25))),
              child: Row(children: [
                Icon(Icons.inventory_2_rounded, size: 18, color: col),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name, style: context.tt.titleSmall),
                    Text('${c.items.length} items · ${thousands(c.kcal)} kcal', style: _muted(context)),
                  ]),
                ),
                if (full)
                  IconButton(
                      tooltip: 'Delete combo',
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      onPressed: () => ctl.update((x) => x.copyWith(combos: [...x.combos]..removeAt(i)))),
                _MiniAction('Log', col, () {
                  final now = DateTime.now().millisecondsSinceEpoch;
                  _log(context, ref, [
                    for (final it in c.items)
                      FoodEntry(
                          name: it.name,
                          servingDescription: it.serving,
                          calories: it.kcal,
                          proteinG: it.p,
                          carbsG: it.c,
                          fatG: it.f,
                          mealType: _mealNow(),
                          epochDay: day,
                          createdAtMillis: now,
                          source: EntrySource.manual)
                  ], c.name);
                }),
                const SizedBox(width: 6),
              ]),
            ),
          ),
      _gap(6),
      Row(children: [
        Text(full ? 'Weekly meal prep' : 'Prep today (${days[weekday - 1]})', style: context.tt.titleSmall),
        const Spacer(),
        TextButton.icon(onPressed: () => _addPrep(context, ref), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Add')),
      ]),
      if ((full ? st.prep : todayPrep).isEmpty)
        Text(full ? 'Plan your prep: "Cook rice (Sun)", "Chop veg (Wed)".' : 'Nothing to prep today.', style: _muted(context))
      else
        for (var w = 1; w <= 7; w++)
          for (final (i, p) in st.prep.indexed)
            if (p.weekday == w && (full || w == weekday))
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: p.done,
                activeColor: col,
                title: Text(p.text, style: context.tt.bodyMedium?.copyWith(decoration: p.done ? TextDecoration.lineThrough : null)),
                secondary: Text(days[w - 1], style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
                onChanged: (_) => ctl.update((x) => x.copyWith(prep: [for (final (j, q) in x.prep.indexed) j == i ? q.toggled() : q])),
              ),
      if (full && st.prep.any((p) => p.done))
        TextButton(onPressed: () => ctl.update((x) => x.copyWith(prep: [for (final q in x.prep) if (!q.done) q])), child: const Text('Clear done')),
    ]);
  }

  Future<void> _stash(BuildContext context, WidgetRef ref) async {
    final entries = ref.read(entriesForDayProvider(day)).value ?? const <FoodEntry>[];
    final meals = [for (final m in MealType.values) if (entries.any((e) => e.mealType == m)) m];
    if (meals.isEmpty) {
      showSnack(context, 'Log a meal first, then stash it.');
      return;
    }
    final m = await showModalBottomSheet<MealType>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.all(16), child: Text('Stash which meal?', style: ctx.tt.titleLarge)),
          for (final m in meals)
            ListTile(
              title: Text(m.label),
              subtitle: Text(entries.where((e) => e.mealType == m).map((e) => e.name).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () => Navigator.pop(ctx, m),
            ),
        ]),
      ),
    );
    if (m == null || !context.mounted) return;
    final name = TextEditingController(text: 'My ${m.label.toLowerCase()}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Name this combo'),
        content: BitelyTextField(controller: name, label: 'Combo name'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Stash it')),
        ],
      ),
    );
    if (ok != true) return;
    final combo = MealCombo(name.text.trim().isEmpty ? m.label : name.text.trim(),
        [for (final e in entries.where((e) => e.mealType == m)) ComboItem.of(e)]);
    await ref.read(skillStateProvider.notifier).update((x) => x.copyWith(combos: [...x.combos, combo]));
    if (context.mounted) showSnack(context, 'Stashed "${combo.name}". Nib approves!');
  }

  Future<void> _addPrep(BuildContext context, WidgetRef ref) async {
    final text = TextEditingController();
    var w = DateTime.now().weekday;
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Add a prep task'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            BitelyTextField(controller: text, label: 'e.g. Cook a batch of rice'),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (var i = 1; i <= 7; i++) ChoiceChip(label: Text(days[i - 1]), selected: w == i, onSelected: (_) => set(() => w = i)),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
          ],
        ),
      ),
    );
    if (ok != true || text.text.trim().isEmpty) return;
    await ref.read(skillStateProvider.notifier).update((x) => x.copyWith(prep: [...x.prep, PrepItem(text.text.trim(), w)]));
  }
}

// ---- Glim: Night Guide
class _NightBody extends ConsumerWidget {
  const _NightBody({required this.day, required this.full});
  final int day;
  final bool full;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(skillStateProvider);
    final ctl = ref.read(skillStateProvider.notifier);
    final col = skillColor(CompanionSkill.nightGuide);
    final now = ref.watch(clockProvider)();
    final mins = now.hour * 60 + now.minute;
    final phase = nightPhase(mins, st.cutoffMin, st.windDownMin);
    final left = st.cutoffMin - mins;
    final tomorrow = day + 1;
    final plan = ref.watch(planRangeProvider((tomorrow, tomorrow))).value ?? const <MealPlanItem>[];
    final t = ref.watch(targetsProvider(tomorrow));
    final mask = st.windDownDone[day] ?? 0;
    final (title, text) = switch (phase) {
      NightPhase.day => ('Kitchen closes at ${clockLabel(st.cutoffMin)}', '${left ~/ 60}h ${(left % 60).toString().padLeft(2, '0')}m of eating time left today.'),
      NightPhase.closingSoon => ('Last call at ${clockLabel(st.cutoffMin)}', 'About ${left ~/ 60 > 0 ? '${left ~/ 60}h ' : ''}${left % 60}m left. A light, early dinner sleeps best.'),
      NightPhase.kitchenClosed => ("Kitchen's closed for tonight", 'Herbal tea or water if you\'re peckish. Wind-down at ${clockLabel(st.windDownMin)}.'),
      NightPhase.windDown => ('Time to wind down', 'Let the day go. Tick these off and drift away.'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _PromptRow(icon: phase == NightPhase.day ? Icons.restaurant_rounded : Icons.bedtime_rounded, tint: col, title: title, text: text),
      if (full || phase == NightPhase.windDown || phase == NightPhase.kitchenClosed) ...[
        _gap(10),
        Text('Wind-down', style: context.tt.titleSmall),
        for (final (i, label) in kWindDownSteps.indexed)
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: col,
            value: mask & (1 << i) != 0,
            title: Text(label, style: context.tt.bodyMedium),
            onChanged: (_) => ctl.update((x) => x.copyWith(windDownDone: {...x.windDownDone, day: mask ^ (1 << i)})),
          ),
      ],
      _gap(10),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: const Color(0x0AFFFFFF), borderRadius: BorderRadius.circular(14), border: Border.all(color: context.bx.cardBorder)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.wb_twilight_rounded, size: 16, color: col),
            const SizedBox(width: 6),
            Text('Tomorrow · ${formatEpochDay(tomorrow, 'EEE d MMM')}', style: context.tt.titleSmall),
            const Spacer(),
            Text('${thousands(t.kcal)} kcal goal', style: _muted(context)),
          ]),
          const SizedBox(height: 6),
          if (plan.isEmpty)
            Row(children: [
              Expanded(child: Text('Nothing planned yet.', style: _muted(context))),
              TextButton(onPressed: () => context.push('/more/plan'), child: const Text('Plan it')),
            ])
          else ...[
            for (final p in plan.take(4))
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(children: [
                  SizedBox(width: 72, child: Text(p.mealType.label, style: _muted(context))),
                  Expanded(child: Text(p.name, style: context.tt.bodyMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Text('${p.calories}', style: context.tt.labelMedium),
                ]),
              ),
            const SizedBox(height: 4),
            Text('${thousands(plan.fold<int>(0, (a, p) => a + p.calories))} kcal planned', style: context.tt.labelMedium?.copyWith(color: col)),
          ],
        ]),
      ),
      if (full) ...[
        _gap(12),
        Row(children: [
          Expanded(
            child: SecondaryButton('Cutoff ${clockLabel(st.cutoffMin)}', icon: Icons.no_food_rounded, onPressed: () async {
              final v = await showTimePicker(context: context, initialTime: TimeOfDay(hour: st.cutoffMin ~/ 60, minute: st.cutoffMin % 60));
              if (v != null) await ctl.update((x) => x.copyWith(cutoffMin: v.hour * 60 + v.minute));
            }),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SecondaryButton('Wind-down ${clockLabel(st.windDownMin)}', icon: Icons.bedtime_rounded, onPressed: () async {
              final v = await showTimePicker(context: context, initialTime: TimeOfDay(hour: st.windDownMin ~/ 60, minute: st.windDownMin % 60));
              if (v != null) await ctl.update((x) => x.copyWith(windDownMin: v.hour * 60 + v.minute));
            }),
          ),
        ]),
        _gap(6),
        Text('Reminders appear in the app (Today and Add food). KCALORA doesn\'t send background notifications.',
            style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
      ],
    ]);
  }
}

/// Small helper used by the Insights streak card.
class ShieldPip extends ConsumerWidget {
  const ShieldPip({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(activeSkillProvider) != CompanionSkill.streakShield) return const SizedBox.shrink();
    final r = ref.watch(streakInfoProvider);
    final col = skillColor(CompanionSkill.streakShield);
    return Tooltip(
      message: r.shieldReady ? 'Streak Shield ready' : 'Shield recharging',
      child: Icon(Icons.shield_rounded, size: 18, color: r.shieldReady ? col : C.ink400,
          shadows: r.shieldReady ? [Shadow(color: col.withValues(alpha: 0.7), blurRadius: 10)] : null),
    );
  }
}

/// Avatar + skill header for the hub.
class SkillHero extends StatelessWidget {
  const SkillHero({super.key, required this.companion, required this.skill});
  final Companion companion;
  final CompanionSkill skill;
  @override
  Widget build(BuildContext context) => BitelyCard(
        gradient: Brushes.hero,
        glow: skillColor(skill),
        padding: const EdgeInsets.all(18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CompanionAvatar(companion: companion, mood: CompanionMood.cheer, size: 92),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ACTIVE SKILL', style: context.tt.labelSmall?.copyWith(color: skillColor(skill), letterSpacing: 1.2, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Row(children: [
                Icon(skillIcon(skill), size: 20, color: skillColor(skill)),
                const SizedBox(width: 6),
                Flexible(child: Text(skill.title, style: context.tt.headlineSmall)),
              ]),
              const SizedBox(height: 4),
              Text('"${skill.motto}" ${companion.name}', style: context.tt.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
              const SizedBox(height: 6),
              Text(skill.perk, style: _muted(context)),
            ]),
          ),
        ]),
      );
}
