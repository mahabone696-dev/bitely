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
import '../widgets/storybook.dart';
import '../services/companion.dart';
import '../widgets/companion.dart';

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
    // If Pro lapses while on 30 days, fall back to the free range.
    final r = s.isPro ? range : 7;
    final today = todayEpochDay();
    final d = InsightsData.build(
      range: r,
      today: today,
      totals: ref.watch(dailyTotalsProvider).value ?? const [],
      settings: s,
      weights: ref.watch(weightsProvider).value ?? const [],
      fasts: ref.watch(completedFastsProvider).value ?? const [],
      water: ref.watch(waterTotalsProvider(today - 89)).value ?? const [],
    );
    final companion = ref.watch(companionProvider);
    return PageList(
      gap: 16,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      children: [
        const ScreenHeader(eyebrow: 'Your progress', title: 'Insights'),
        if (s.isPro && companion != null)
          CompanionCard(
            companion: companion,
            reaction: reactToStreak(streak: d.streak, onTargetDays: d.daysOnTarget, days: d.loggedDays, name: companion.name, species: companion.species),
            onTap: () => context.push('/more/companion'),
          ),
        PillSegmented(
          options: ['7 days', s.isPro ? '30 days' : '30 days · PRO'],
          selected: r == 7 ? 0 : 1,
          onSelect: (i) {
            if (i == 1 && !s.isPro) {
              openPaywall(context, 'insights');
            } else {
              setState(() => range = i == 0 ? 7 : 30);
            }
          },
        ),
        _SummaryHero(d),
        BitelyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Daily calories', style: context.tt.titleMedium),
              Text(
                'Bars above the dashed line went over your ${s.calorieGoal} kcal goal',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              BarChart(
                values: d.calories.map((c) => c.toDouble()).toList(),
                labels: d.rangeDays <= 7
                    ? [for (final x in d.days) DateFormat('EEEEE').format(dateOfEpochDay(x))]
                    : [
                        for (var i = 0; i < d.days.length; i++)
                          (i % 5 == 0 || i == d.days.length - 1) ? '${dateOfEpochDay(d.days[i]).day}' : '',
                      ],
                goal: s.calorieGoal.toDouble(),
                goalLabel: 'Goal',
                height: 130,
              ),
            ],
          ),
        ),
        ProLocked(
          feature: 'insights',
          title: 'Macro adherence is a Pro insight',
          child: BitelyCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Macro adherence', style: context.tt.titleMedium),
                Text('Average per logged day vs your goals', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                const SizedBox(height: 16),
                MacroRow(p: d.avgProtein, c: d.avgCarbs, f: d.avgFat, pGoal: s.proteinGoalG, cGoal: s.carbsGoalG, fGoal: s.fatGoalG),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final (a, g) in [(d.avgProtein, s.proteinGoalG), (d.avgCarbs, s.carbsGoalG), (d.avgFat, s.fatGoalG)]) ...[
                      Expanded(
                        child: Text(
                          '${g > 0 ? (a / g * 100).round() : 0}% of goal',
                          style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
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
        WeightTrendCard(weights: d.weights, goalKg: s.weightGoalKg),
      ],
    );
  }
}

class _SummaryHero extends StatelessWidget {
  const _SummaryHero(this.d);
  final InsightsData d;
  @override
  Widget build(BuildContext context) {
    Widget num(String label, String v) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            v,
            style: context.tt.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
          ),
          Text(label, style: context.tt.labelMedium?.copyWith(color: Colors.white60)),
        ],
      ),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: Brushes.insightHero,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [BoxShadow(color: Color(0x554C3F7A), blurRadius: 28, offset: Offset(0, 10), spreadRadius: -8)],
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: HeroScenery())),
          Positioned(
            right: -70,
            top: -70,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.05)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Current streak', style: context.tt.labelLarge?.copyWith(color: Colors.white70)),
                          ValueUnit(
                            '${d.streak}',
                            d.streak == 1 ? 'day' : 'days',
                            style: context.tt.displayMedium,
                            color: Colors.white,
                            mutedColor: Colors.white70,
                          ),
                          Text('on target in a row', style: context.tt.bodySmall?.copyWith(color: Colors.white60)),
                        ],
                      ),
                    ),
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.1)),
                      child: const Icon(Icons.local_fire_department_rounded, size: 32, color: C.lime400),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(height: 1, color: Colors.white.withValues(alpha: 0.12)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    num('Avg kcal', d.loggedDays == 0 ? '–' : '${d.avgCalories}'),
                    num('On target', '${d.daysOnTarget}/${d.loggedDays}'),
                    num('Days logged', '${d.loggedDays}/${d.rangeDays}'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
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
          Row(
            children: [
              const TintedIcon(Icons.monitor_weight_rounded, C.weight, size: 32),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: context.tt.titleMedium)),
              if (has)
                Text(
                  '${change <= 0 ? '▼' : '▲'} ${formatKg(change.abs())} kg',
                  style: context.tt.labelLarge?.copyWith(color: change <= 0 ? context.cs.primary : C.weight),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (has) ...[
            LineChart(points: weights.map((w) => w.weightKg).toList(), goal: goalKg > 0 ? goalKg : null, color: C.weight, height: 120),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: StatTile(label: 'Latest', value: formatKg(weights.last.weightKg), unit: 'kg', accent: C.weight),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: StatTile(label: 'Goal', value: goalKg > 0 ? formatKg(goalKg) : '–', unit: goalKg > 0 ? 'kg' : ''),
                ),
              ],
            ),
          ] else
            Text(
              'Log two or more weigh-ins to see your trend.',
              style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}
