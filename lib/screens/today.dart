import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/pro.dart';
import '../widgets/storybook.dart';
import '../services/companion.dart';
import '../widgets/companion.dart';

class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});
  @override
  ConsumerState<TodayScreen> createState() => _TodayState();
}

class _TodayState extends ConsumerState<TodayScreen> {
  int? _day;

  @override
  Widget build(BuildContext context) {
    final today = todayEpochDay();
    final day = _day ?? today;
    final s = ref.watch(settingsProvider);
    final entries = ref.watch(entriesForDayProvider(day)).value ?? const <FoodEntry>[];
    final water = ref.watch(waterForDayProvider(day)).value ?? const <WaterLog>[];
    final fast = ref.watch(activeFastProvider).value;
    final now = ref.watch(nowProvider).value ?? DateTime.now().millisecondsSinceEpoch;
    final kcal = entries.fold<int>(0, (a, e) => a + e.calories);
    final p = entries.fold<double>(0, (a, e) => a + e.proteinG);
    final c = entries.fold<double>(0, (a, e) => a + e.carbsG);
    final f = entries.fold<double>(0, (a, e) => a + e.fatG);
    final waterMl = water.fold<int>(0, (a, w) => a + w.amountMl);
    final first = s.userName.trim().split(' ').first;

    return PageList(gap: 16, padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                day == today ? greeting() + (first.isNotEmpty && !s.isGuest ? ', $first' : '') : formatEpochDay(day, 'EEEE'),
                style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant),
              ),
              Text(friendlyDay(day), style: context.tt.headlineLarge),
            ]),
          ),
          _DayPicker(
            day: day,
            canForward: day < today,
            onShift: (d) => setState(() => _day = day + d),
            onToday: () => setState(() => _day = null),
          ),
        ]),
      ),
      _Hero(kcal: kcal, p: p, c: c, f: f),
      if (day == today)
        CompanionSlot(
          reaction: reactTo(
            CompanionSignals(
              kcal: kcal,
              kcalGoal: s.calorieGoal,
              proteinG: p,
              proteinGoal: s.proteinGoalG,
              waterMl: waterMl,
              waterGoal: s.waterGoalMl,
              entriesToday: entries.length,
              streak: ref.watch(streakProvider),
              hour: DateTime.fromMillisecondsSinceEpoch(now).hour,
              fastActive: fast != null,
              fastProgress: fast == null ? 0 : (now - fast.startMillis) / (fast.targetHours * 3600000),
            ),
            name: ref.watch(companionProvider)?.name ?? 'Sprig',
            species: ref.watch(companionProvider)?.species ?? CompanionSpecies.sprig,
          ),
        ),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: _MiniCard(
              icon: Icons.water_drop_rounded,
              tint: C.water,
              label: 'Water',
              value: ValueUnit(formatMl(waterMl), '/ ${formatMl(s.waterGoalMl)} ml', style: context.tt.titleLarge),
              progress: waterMl / (s.waterGoalMl < 1 ? 1 : s.waterGoalMl),
              barGradient: Brushes.waterBars,
              onTap: () => context.push('/more/water'),
              action: _Chip('+250', C.water, () => ref.read(waterRepoProvider).insert(
                  WaterLog(epochDay: day, amountMl: 250, createdAtMillis: DateTime.now().millisecondsSinceEpoch))),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _MiniCard(
              icon: Icons.timer_rounded,
              tint: C.fast,
              label: fast != null ? 'Fasting · ${fast.presetLabel}' : 'Fasting',
              value: Text(fast != null ? formatDuration(fast.durationMillis(now)) : 'Not started',
                  style: context.tt.titleLarge?.copyWith(fontWeight: FontWeight.w800), maxLines: 1),
              progress: fast == null ? 0 : fast.durationMillis(now) / (fast.targetHours * 3600000),
              onTap: () => context.push('/more/fasting'),
              action: fast != null ? const Dot(C.fast, 8) : null,
            ),
          ),
        ]),
      ),
      SectionHeader('Meals',
          trailing: Text('${entries.length} logged', style: context.tt.labelLarge?.copyWith(color: context.cs.onSurfaceVariant))),
      for (final m in MealType.values)
        MealCard(
          meal: m,
          items: entries.where((e) => e.mealType == m).toList(),
          onAdd: () => context.push('/log?day=$day&meal=${m.name}'),
          onDelete: (e) => ref.read(foodRepoProvider).delete(e),
        ),
      if (!s.isPro)
        ProUpsellCard(
          title: 'Hit your target more often',
          text: 'Pro adds full-week meal plans, 30-day insights and unlimited recipes. 7 days free.',
          onTap: () => openPaywall(context, 'today'),
        ),
    ]);
  }
}

class _DayPicker extends StatelessWidget {
  const _DayPicker({required this.day, required this.canForward, required this.onShift, required this.onToday});
  final int day;
  final bool canForward;
  final ValueChanged<int> onShift;
  final VoidCallback onToday;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: context.cs.surface,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [BoxShadow(color: context.bx.cardShadow, blurRadius: 12, offset: const Offset(0, 4), spreadRadius: -4)],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Previous day',
              onPressed: () => onShift(-1),
              icon: const Icon(Icons.chevron_left_rounded)),
          InkWell(
            onTap: onToday,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Text(formatEpochDay(day, 'd MMM'), style: context.tt.labelLarge),
            ),
          ),
          IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Next day',
              onPressed: canForward ? () => onShift(1) : null,
              icon: const Icon(Icons.chevron_right_rounded)),
        ]),
      );
}

class _Hero extends ConsumerWidget {
  const _Hero({required this.kcal, required this.p, required this.c, required this.f});
  final int kcal;
  final double p, c, f;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final pct = s.calorieGoal > 0 ? kcal * 100 ~/ s.calorieGoal : 0;
    Widget stat(String label, String v) => Expanded(
          child: Column(children: [
            Text(v, style: context.tt.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
            Text(label, style: context.tt.labelMedium?.copyWith(color: Colors.white60)),
          ]),
        );
    Widget vdiv() => Container(width: 1, height: 36, color: Colors.white.withValues(alpha: 0.15));
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: context.bx.hero,
        borderRadius: BorderRadius.circular(32),
        boxShadow: const [BoxShadow(color: Color(0x55302545), blurRadius: 30, offset: Offset(0, 12), spreadRadius: -10)],
      ),
      child: Stack(children: [
        const Positioned.fill(child: CustomPaint(painter: HeroScenery())),
        Positioned(right: -90, top: -90, child: _blob(220, Colors.white.withValues(alpha: 0.05))),
        Positioned(left: -70, bottom: -70, child: _blob(180, const Color(0x14F4D98A))),
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            CalorieRing(consumed: kcal, goal: s.calorieGoal, diameter: 216, stroke: 20),
            const SizedBox(height: 20),
            Row(children: [
              stat('Eaten', '$kcal'),
              vdiv(),
              stat('Goal', '${s.calorieGoal}'),
              vdiv(),
              stat('Of goal', '$pct%'),
            ]),
            const SizedBox(height: 20),
            Container(height: 1, color: Colors.white.withValues(alpha: 0.1)),
            const SizedBox(height: 20),
            MacroRow(p: p, c: c, f: f, pGoal: s.proteinGoalG, cGoal: s.carbsGoalG, fGoal: s.fatGoalG, onDark: true),
          ]),
        ),
      ]),
    );
  }
}

Widget _blob(double s, Color c) => Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: c));

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color, this.onTap);
  final String text;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: color.withValues(alpha: 0.14),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(text, style: context.tt.labelMedium?.copyWith(color: color)),
          ),
        ),
      );
}

class _MiniCard extends StatelessWidget {
  const _MiniCard({
    required this.icon,
    required this.tint,
    required this.label,
    required this.value,
    required this.progress,
    required this.onTap,
    this.action,
    this.barGradient,
  });
  final IconData icon;
  final Color tint;
  final String label;
  final Widget value;
  final double progress;
  final VoidCallback onTap;
  final Widget? action;
  final Gradient? barGradient;
  @override
  Widget build(BuildContext context) => BitelyCard(
        onTap: onTap,
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [TintedIcon(icon, tint, size: 32), const Spacer(), ?action]),
          const SizedBox(height: 12),
          Text(label,
              style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: value),
          const SizedBox(height: 8),
          ProgressBar(progress, color: tint),
        ]),
      );
}
