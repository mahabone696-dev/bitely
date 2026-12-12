import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/insights.dart';
import '../state/providers.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});
  @override
  ConsumerState<HistoryScreen> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<HistoryScreen> {
  int? expanded;

  @override
  Widget build(BuildContext context) {
    final goal = ref.watch(settingsProvider.select((s) => s.calorieGoal));
    final days = ref.watch(dailyTotalsProvider).value ?? const <DayTotals>[];
    final entries = ref.watch(recentEntriesProvider).value ?? const <FoodEntry>[];
    final byDay = <int, List<FoodEntry>>{};
    for (final e in entries) {
      (byDay[e.epochDay] ??= []).add(e);
    }
    return Scaffold(
      body: PageList(gap: 12, padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        ScreenHeader(eyebrow: 'Day by day', title: 'History', onBack: () => context.pop()),
        if (days.isEmpty)
          const InfoBanner(
              title: 'Nothing here yet',
              text: 'Log your first meal and your daily totals will appear here.',
              icon: Icons.auto_awesome_rounded)
        else ...[
          _WeekCard(days: days, goal: goal),
          const SectionHeader('Daily log'),
          for (final d in days) _dayCard(d, goal, byDay[d.epochDay] ?? const []),
        ],
      ]),
    );
  }

  Widget _dayCard(DayTotals d, int goal, List<FoodEntry> items) {
    final open = expanded == d.epochDay;
    final date = dateOfEpochDay(d.epochDay);
    final f = friendlyDay(d.epochDay);
    return BitelyCard(
      onTap: () => setState(() => expanded = open ? null : d.epochDay),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: context.cs.primaryContainer, borderRadius: BorderRadius.circular(14)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('${date.day}', style: context.tt.titleMedium?.copyWith(color: context.cs.onPrimaryContainer, height: 1.1)),
              Text(DateFormat('MMM').format(date).toUpperCase(),
                  style: context.tt.labelSmall?.copyWith(color: context.cs.onPrimaryContainer)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.contains(',') ? DateFormat('EEEE').format(date) : f, style: context.tt.titleMedium),
              Text('${d.entryCount} items', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            ]),
          ),
          ValueUnit('${d.calories}', 'kcal', color: d.calories > goal ? C.protein : null),
          Icon(open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, color: context.cs.onSurfaceVariant),
        ]),
        const SizedBox(height: 12),
        MacroSplitBar(p: d.proteinG, c: d.carbsG, f: d.fatG),
        const SizedBox(height: 8),
        MacroDots(d.proteinG, d.carbsG, d.fatG),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: !open
              ? const SizedBox(width: double.infinity)
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final m in MealType.values)
                    if (items.any((e) => e.mealType == m)) ...[
                      const SizedBox(height: 12),
                      Row(children: [
                        TintedIcon(m.icon, m.tint, size: 24, circle: true),
                        const SizedBox(width: 8),
                        Text(m.label, style: context.tt.labelLarge),
                      ]),
                      for (final e in items.where((e) => e.mealType == m)) EntryRow(e, onTap: () => context.push('/log?day=${e.epochDay}&edit=${e.id}')),
                    ],
                ]),
        ),
      ]),
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.days, required this.goal});
  final List<DayTotals> days;
  final int goal;
  @override
  Widget build(BuildContext context) {
    final today = todayEpochDay();
    final by = {for (final d in days) d.epochDay: d};
    final week = [for (var i = 6; i >= 0; i--) today - i];
    final values = [for (final d in week) (by[d]?.calories ?? 0).toDouble()];
    final logged = values.where((v) => v > 0).toList();
    final avg = logged.isEmpty ? 0 : logged.reduce((a, b) => a + b) ~/ logged.length;
    // Same rule as Insights and the streak: logged and within 5 % of the goal.
    final hit = logged.where((v) => onTarget(v.round(), goal)).length;
    return BitelyCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Last 7 days', style: context.tt.titleMedium),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: StatTile(label: 'Daily average', value: '$avg', unit: 'kcal')),
          const SizedBox(width: 12),
          Expanded(child: StatTile(label: 'Days on target', value: '$hit', unit: '/ ${logged.length}')),
        ]),
        const SizedBox(height: 20),
        BarChart(
          values: values,
          labels: [for (final d in week) DateFormat('EEEEE').format(dateOfEpochDay(d))],
          goal: goal.toDouble(),
          goalLabel: 'Goal $goal',
        ),
      ]),
    );
  }
}

String thousandsKcal(int v) => thousands(v);
