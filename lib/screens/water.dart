import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

class WaterScreen extends ConsumerStatefulWidget {
  const WaterScreen({super.key});
  @override
  ConsumerState<WaterScreen> createState() => _WaterState();
}

class _WaterState extends ConsumerState<WaterScreen> {
  final custom = TextEditingController();

  @override
  void initState() {
    super.initState();
    custom.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    custom.dispose();
    super.dispose();
  }

  Future<void> add(int ml) async {
    if (ml <= 0 || ml > 5000) return;
    await ref.read(waterRepoProvider).insert(
        WaterLog(epochDay: todayEpochDay(), amountMl: ml, createdAtMillis: DateTime.now().millisecondsSinceEpoch));
  }

  Future<void> setGoal(int g) =>
      ref.read(settingsProvider.notifier).update((s) => s.copyWith(waterGoalMl: g.clamp(500, 8000)));

  @override
  Widget build(BuildContext context) {
    final today = todayEpochDay();
    final goal = ref.watch(settingsProvider.select((s) => s.waterGoalMl));
    final logs = ref.watch(waterForDayProvider(today)).value ?? const <WaterLog>[];
    final week = ref.watch(waterTotalsProvider(today - 6)).value ?? const <DayWater>[];
    final total = logs.fold<int>(0, (a, w) => a + w.amountMl);
    final byDay = {for (final w in week) w.epochDay: w.totalMl};
    final days = [for (var i = 6; i >= 0; i--) today - i];
    final ml = int.tryParse(custom.text) ?? 0;
    final quickColor = context.bx.isDark ? C.water : const Color(0xFF0369A1);
    return Scaffold(
      body: PageList(gap: 16, padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        ScreenHeader(eyebrow: 'Hydration', title: 'Water', onBack: () => context.pop()),
        BitelyCard(
          child: Column(children: [
            GradientRing(
              fraction: total / (goal < 1 ? 1 : goal),
              diameter: 200,
              stroke: 18,
              colors: Brushes.waterRing,
              track: C.water.withValues(alpha: 0.12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.water_drop_rounded, size: 22, color: C.water),
                Text(formatMl(total), style: context.tt.displaySmall),
                Text('of ${formatMl(goal)} ml', style: context.tt.labelLarge?.copyWith(color: context.cs.onSurfaceVariant)),
              ]),
            ),
            const SizedBox(height: 20),
            Row(children: [
              for (final q in const [250, 500, 750]) ...[
                if (q != 250) const SizedBox(width: 8),
                Expanded(
                  child: Material(
                    color: C.water.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => add(q),
                      child: SizedBox(
                        height: 64,
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text('+$q', style: context.tt.titleMedium?.copyWith(color: quickColor)),
                          Text('ml', style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: BitelyTextField(controller: custom, label: 'Custom amount', digitsOnly: true, suffix: 'ml')),
              const SizedBox(width: 12),
              Material(
                color: ml > 0 ? C.water : context.cs.surfaceContainerHighest,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: ml > 0 && ml <= 5000
                      ? () {
                          add(ml);
                          custom.clear();
                          FocusScope.of(context).unfocus();
                        }
                      : null,
                  child: const SizedBox(width: 52, height: 52, child: Icon(Icons.add_rounded, color: Colors.white, semanticLabel: 'Add custom')),
                ),
              ),
            ]),
            if (ml > 5000)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Enter up to 5,000 ml at a time', style: context.tt.bodySmall?.copyWith(color: context.cs.error)),
              ),
          ]),
        ),
        BitelyCard(
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Daily goal', style: context.tt.titleMedium),
                Text('Adjust in 250 ml steps', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
              ]),
            ),
            _Stepper('−', () => setGoal(goal - 250)),
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('${formatMl(goal)} ml', style: context.tt.titleMedium)),
            _Stepper('+', () => setGoal(goal + 250)),
          ]),
        ),
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Last 7 days', style: context.tt.titleMedium),
            const SizedBox(height: 16),
            BarChart(
              values: [for (final d in days) (byDay[d] ?? 0).toDouble()],
              labels: [for (final d in days) DateFormat('EEEEE').format(dateOfEpochDay(d))],
              goal: goal.toDouble(),
              goalLabel: 'Goal',
              overIsBad: false,
              gradient: Brushes.waterBars,
              height: 120,
            ),
          ]),
        ),
        const SectionHeader("Today's sips"),
        if (logs.isEmpty)
          const EmptyState(
              icon: Icons.water_drop_rounded, title: 'No water yet', text: 'Tap a quick-add button to log your first glass.', tint: C.water),
        for (final w in logs)
          BitelyCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(children: [
              const Icon(Icons.water_drop_rounded, size: 20, color: C.water),
              const SizedBox(width: 12),
              Expanded(child: Text('${w.amountMl} ml', style: context.tt.titleSmall)),
              Text(formatClock(w.createdAtMillis), style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
              const SizedBox(width: 8),
              SmallIconCircle(icon: Icons.close_rounded, tooltip: 'Remove', onTap: () => ref.read(waterRepoProvider).delete(w)),
            ]),
          ),
      ]),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: context.cs.surfaceContainerHigh,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: SizedBox(width: 36, height: 36, child: Center(child: Text(label, style: context.tt.titleMedium)))),
      );
}
