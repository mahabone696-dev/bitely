import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/insights.dart';
import '../state/providers.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/pro.dart';
import '../services/companion.dart';
import '../widgets/companion.dart';
import '../widgets/skills.dart';
import '../services/skills.dart';

class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});
  @override
  ConsumerState<InsightsScreen> createState() => _InsightsState();
}

class _InsightsState extends ConsumerState<InsightsScreen> {
  int range = 7;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final isPro = ref.watch(isProProvider);
    // If Pro lapses while on 30 days, fall back to the free range.
    final r = isPro ? range : 7;
    final today = todayEpochDay();
    final d = InsightsData.build(
      range: r,
      today: today,
      totals: ref.watch(dailyTotalsProvider).value ?? const [],
      settings: s,
      weights: ref.watch(weightsProvider).value ?? const [],
      fasts: ref.watch(completedFastsProvider).value ?? const [],
      water: ref.watch(waterTotalsProvider(today - 89)).value ?? const [],
      goalFor: (day) => ref.read(targetsProvider(day)).kcal,
    );
    final companion = ref.watch(companionProvider);
    final skill = ref.watch(activeSkillProvider);
    final streak = ref.watch(streakInfoProvider).streak;
    return PageList(
      gap: 16,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      children: [
        ScreenHeader(
          eyebrow: 'Insights & performance',
          title: 'Insights',
          trailing: CircleIconButton(icon: Icons.calendar_month_rounded, tooltip: 'History', onTap: () => context.go('/more/history')),
        ),
        PillSegmented(
          options: ['7 days', isPro ? '30 days' : '30 days · PRO'],
          selected: r == 7 ? 0 : 1,
          onSelect: (i) {
            if (i == 1 && !isPro) {
              openPaywall(context, 'insights');
            } else {
              setState(() => range = i == 0 ? 7 : 30);
            }
          },
        ),
        if (isPro && companion != null)
          CompanionCard(
            companion: companion,
            reaction: reactToStreak(streak: streak, onTargetDays: d.daysOnTarget, days: d.loggedDays, name: companion.name, species: companion.species),
            onTap: () => context.push('/more/companion'),
          ),
        BitelyCard(
          gradient: Brushes.hero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Text('Calories', style: context.tt.titleLarge)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: const Color(0x0DFFFFFF), borderRadius: BorderRadius.circular(14), border: Border.all(color: C.glassBorder)),
                  child: Text(r == 7 ? 'This week' : 'Last 30 days', style: context.tt.labelMedium),
                ),
              ]),
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text(d.loggedDays == 0 ? '–' : thousands(d.avgCalories), style: context.tt.displaySmall),
                const SizedBox(width: 6),
                Text('kcal / day', style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
              ]),
              const SizedBox(height: 2),
              Row(children: [
                const Icon(Icons.track_changes_rounded, size: 14, color: C.lime),
                const SizedBox(width: 4),
                Text('${d.daysOnTarget} of ${d.loggedDays} logged days on target',
                    style: context.tt.labelMedium?.copyWith(color: C.lime)),
              ]),
              const SizedBox(height: 18),
              BarChart(
                values: d.calories.map((c) => c.toDouble()).toList(),
                labels: d.rangeDays <= 7
                    ? [for (final x in d.days) DateFormat('EEE').format(dateOfEpochDay(x))]
                    : [
                        for (var i = 0; i < d.days.length; i++)
                          (i % 5 == 0 || i == d.days.length - 1) ? '${dateOfEpochDay(d.days[i]).day}' : '',
                      ],
                goal: s.calorieGoal.toDouble(),
                goalLabel: 'Goal',
                showValues: true,
                height: 150,
              ),
              const SizedBox(height: 10),
              Text('Amber bars went over your ${thousands(s.calorieGoal)} kcal goal',
                  style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            ],
          ),
        ),
        if (skill == CompanionSkill.insightForecast)
          BitelyCard(
            borderColor: skillColor(skill!).withValues(alpha: 0.4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                SkillMedallion(skill, size: 34),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('INSIGHT FORECAST · ${companion!.name.toUpperCase()}',
                        style: context.tt.labelSmall?.copyWith(color: skillColor(skill), letterSpacing: 1.1, fontWeight: FontWeight.w700)),
                    Text('When you reach your goal', style: context.tt.titleMedium),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              const InsightForecastPanel(),
            ]),
          ),
        WeightTrendCard(weights: d.weights, goalKg: s.weightGoalKg),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: _StreakCard(d, streak)),
            const SizedBox(width: 12),
            Expanded(
              child: ProLocked(
                feature: 'insights',
                title: 'Macro average is Pro',
                child: _MacroCard(d: d, pGoal: s.proteinGoalG, cGoal: s.carbsGoalG, fGoal: s.fatGoalG),
              ),
            ),
          ]),
        ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _RingCard(
                  icon: Icons.timer_rounded,
                  tint: C.fast,
                  title: 'Fasting',
                  fraction: d.fastsInRange == 0 ? 0 : d.fastsHitTarget / d.fastsInRange,
                  center: d.fastsInRange == 0 ? '–' : '${(d.fastsHitTarget * 100 / d.fastsInRange).round()}%',
                  colors: Brushes.fastRing,
                  line1: '${d.fastsHitTarget} of ${d.fastsInRange} hit goal',
                  line2: d.fastsInRange == 0 ? 'No fasts in range' : 'avg ${d.avgFastHours.toStringAsFixed(1)} h',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _RingCard(
                  icon: Icons.water_drop_rounded,
                  tint: C.water,
                  title: 'Water',
                  fraction: d.avgWaterMl / (s.waterGoalMl < 1 ? 1 : s.waterGoalMl),
                  center: '${(d.avgWaterMl * 100 / (s.waterGoalMl < 1 ? 1 : s.waterGoalMl)).round()}%',
                  colors: Brushes.waterRing,
                  line1: 'avg ${formatMl(d.avgWaterMl)} ml/day',
                  line2: 'goal ${formatMl(s.waterGoalMl)} ml',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Streak ring: on-target days in a row against the selected range, with a glowing flame.
class _StreakCard extends StatelessWidget {
  const _StreakCard(this.d, this.streak);
  final InsightsData d;
  /// Streak with the active skill's rules (shield, recovery, hard mode).
  final int streak;
  @override
  Widget build(BuildContext context) => BitelyCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Streak', style: context.tt.titleMedium)),
            const ShieldPip(),
            const SizedBox(width: 4),
            const Icon(Icons.local_fire_department_rounded, size: 18, color: C.fast),
          ]),
          const SizedBox(height: 12),
          Center(
            child: GradientRing(
              fraction: streak == 0 ? 0 : (streak / 7).clamp(0.08, 1.0),
              diameter: 112,
              stroke: 10,
              fill: true,
              child: Icon(Icons.local_fire_department_rounded,
                  size: 40, color: C.fast, shadows: [Shadow(color: C.fast.withValues(alpha: 0.8), blurRadius: 18)]),
            ),
          ),
          const SizedBox(height: 12),
          Center(child: Text('$streak ${streak == 1 ? 'Day' : 'Days'}', style: context.tt.headlineSmall)),
          Center(
            child: Text(streak == 0 ? 'Start one today' : 'Keep it going!',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ),
          const Spacer(),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _mini(context, 'Logged', '${d.loggedDays}/${d.rangeDays}')),
            Expanded(child: _mini(context, 'On target', '${d.daysOnTarget}')),
          ]),
        ]),
      );

  Widget _mini(BuildContext context, String l, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v, style: context.tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        Text(l, style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
      ]);
}

/// Macro average donut (calorie share) with grams and % of goal per macro.
class _MacroCard extends StatelessWidget {
  const _MacroCard({required this.d, required this.pGoal, required this.cGoal, required this.fGoal});
  final InsightsData d;
  final int pGoal, cGoal, fGoal;
  @override
  Widget build(BuildContext context) {
    final pk = d.avgProtein * 4, ck = d.avgCarbs * 4, fk = d.avgFat * 9, total = pk + ck + fk;
    int pct(double v) => total <= 0 ? 0 : (v / total * 100).round();
    Widget row(Color c, String l, double kc, double g, int goal) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(children: [
            Dot(c, 7),
            const SizedBox(width: 6),
            Expanded(child: Text(l, style: context.tt.labelMedium)),
            Text('${pct(kc)}% · ${g.round()}g', style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
          ]),
        );
    return BitelyCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Macro average', style: context.tt.titleMedium),
        const SizedBox(height: 12),
        Center(
          child: MacroDonut(
            p: d.avgProtein,
            c: d.avgCarbs,
            f: d.avgFat,
            diameter: 112,
            stroke: 12,
            center: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(d.loggedDays == 0 ? '–' : thousands(d.avgCalories), style: context.tt.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              Text('kcal', style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        row(C.protein, 'Protein', pk, d.avgProtein, pGoal),
        row(C.carbs, 'Carbs', ck, d.avgCarbs, cGoal),
        row(C.fat, 'Fat', fk, d.avgFat, fGoal),
        const SizedBox(height: 8),
        Text(
          'Protein ${pGoal > 0 ? (d.avgProtein / pGoal * 100).round() : 0}% of goal',
          style: context.tt.labelSmall?.copyWith(color: C.lime),
        ),
      ]),
    );
  }
}

class _RingCard extends StatelessWidget {
  const _RingCard({
    required this.icon,
    required this.tint,
    required this.title,
    required this.fraction,
    required this.center,
    required this.colors,
    required this.line1,
    required this.line2,
  });
  final IconData icon;
  final Color tint;
  final String title, center, line1, line2;
  final double fraction;
  final List<Color> colors;
  @override
  Widget build(BuildContext context) => BitelyCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            TintedIcon(icon, tint, size: 32),
            const SizedBox(width: 8),
            Text(title, style: context.tt.titleSmall),
          ],
        ),
        const SizedBox(height: 12),
        Center(
          child: GradientRing(
            fraction: fraction,
            diameter: 96,
            stroke: 10,
            colors: colors,
            track: tint.withValues(alpha: 0.12),
            child: Text(center, style: context.tt.titleLarge),
          ),
        ),
        const SizedBox(height: 10),
        Text(line1, style: context.tt.labelMedium),
        Text(line2, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
      ],
    ),
  );
}

class WeightTrendCard extends StatelessWidget {
  const WeightTrendCard({super.key, required this.weights, required this.goalKg, this.title = 'Weight trend'});
  final List<WeightEntry> weights;
  final double goalKg;
  final String title;
  @override
  Widget build(BuildContext context) {
    final has = weights.length >= 2;
    final change = has ? weights.last.weightKg - weights.first.weightKg : 0.0;
    return BitelyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(title, style: context.tt.titleLarge)),
            if (goalKg > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: const Color(0x0DFFFFFF), borderRadius: BorderRadius.circular(14), border: Border.all(color: C.glassBorder)),
                child: Text('Goal ${formatKg(goalKg)} kg', style: context.tt.labelMedium),
              ),
          ]),
          if (has) ...[
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(formatKg(weights.last.weightKg), style: context.tt.displaySmall),
              const SizedBox(width: 6),
              Text('kg', style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
            ]),
            Row(children: [
              Icon(change <= 0 ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded, size: 14, color: change <= 0 ? C.teal : C.fast),
              const SizedBox(width: 4),
              Text('${formatKg(change.abs())} kg over ${weights.length} weigh-ins',
                  style: context.tt.labelMedium?.copyWith(color: change <= 0 ? C.teal : C.fast)),
            ]),
            const SizedBox(height: 14),
            LineChart(points: weights.map((w) => w.weightKg).toList(), goal: goalKg > 0 ? goalKg : null, color: C.teal, height: 120),
          ] else ...[
            const SizedBox(height: 8),
            Text('Log two or more weigh-ins to see your trend.', style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
          ],
        ],
      ),
    );
  }
}
