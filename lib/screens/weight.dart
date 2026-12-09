import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

class WeightScreen extends ConsumerStatefulWidget {
  const WeightScreen({super.key});
  @override
  ConsumerState<WeightScreen> createState() => _WeightState();
}

class _WeightState extends ConsumerState<WeightScreen> {
  final input = TextEditingController(), goalInput = TextEditingController();
  int date = todayEpochDay();
  String? error;

  @override
  void initState() {
    super.initState();
    input.addListener(() => setState(() {}));
    goalInput.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    input.dispose();
    goalInput.dispose();
    super.dispose();
  }

  double? _parse(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

  Future<void> add() async {
    final v = _parse(input.text);
    if (v == null || v < 20 || v > 400) {
      setState(() => error = 'Enter a weight between 20 and 400 kg');
      return;
    }
    await ref.read(weightRepoProvider).insert(WeightEntry(epochDay: date, weightKg: round1(v), createdAtMillis: DateTime.now().millisecondsSinceEpoch));
    input.clear();
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      error = null;
      date = todayEpochDay();
    });
  }

  Future<void> saveGoal() async {
    final v = _parse(goalInput.text);
    if (v == null || v < 20 || v > 400) {
      setState(() => error = 'Enter a weight between 20 and 400 kg');
      return;
    }
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(weightGoalKg: round1(v)));
    goalInput.clear();
    if (mounted) {
      FocusScope.of(context).unfocus();
      setState(() => error = null);
    }
  }

  Future<void> pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
        context: context, initialDate: dateOfEpochDay(date), firstDate: DateTime(now.year - 5), lastDate: now);
    if (d != null) setState(() => date = epochDayOf(d));
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(weightsProvider).value ?? const <WeightEntry>[];
    final goalKg = ref.watch(settingsProvider.select((s) => s.weightGoalKg));
    final current = entries.isEmpty ? null : entries.last.weightKg;
    final start = entries.isEmpty ? null : entries.first.weightKg;
    final change = current != null && start != null ? current - start : null;
    final shown = entries.length > 30 ? entries.sublist(entries.length - 30) : entries;
    final muted = context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant);
    return Scaffold(
      body: PageList(gap: 16, padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        ScreenHeader(eyebrow: 'Body', title: 'Weight', onBack: () => context.pop()),
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Current', style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
                  ValueUnit(current != null ? formatKg(current) : '–', 'kg', style: context.tt.displaySmall),
                ]),
              ),
              if (change != null && entries.length > 1)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                      color: (change <= 0 ? context.cs.primary : C.weight).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                  child: Text('${change <= 0 ? '▼' : '▲'} ${formatKg(change.abs())} kg',
                      style: context.tt.labelLarge?.copyWith(color: change <= 0 ? context.cs.primary : C.weight)),
                ),
            ]),
            const SizedBox(height: 16),
            if (entries.length >= 2) ...[
              LineChart(points: shown.map((w) => w.weightKg).toList(), goal: goalKg > 0 ? goalKg : null, color: C.weight),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(child: Text(formatEpochDay(shown.first.epochDay, 'd MMM'), style: muted)),
                if (goalKg > 0) Text('– – goal ${formatKg(goalKg)} kg  ', style: muted),
                Text(formatEpochDay(shown.last.epochDay, 'd MMM'), style: muted),
              ]),
            ] else
              const InfoBanner(
                  title: 'Your trend starts here', text: 'Log at least two weigh-ins to see a trend line.', icon: Icons.monitor_weight_rounded),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: StatTile(label: 'Goal', value: goalKg > 0 ? formatKg(goalKg) : '–', unit: goalKg > 0 ? 'kg' : '', accent: C.weight)),
              const SizedBox(width: 12),
              Expanded(
                  child: StatTile(
                      label: 'To go',
                      value: goalKg > 0 && current != null ? formatKg((current - goalKg).abs()) : '–',
                      unit: goalKg > 0 && current != null ? 'kg' : '')),
              const SizedBox(width: 12),
              Expanded(child: StatTile(label: 'Start', value: start != null ? formatKg(start) : '–', unit: start != null ? 'kg' : '')),
            ]),
          ]),
        ),
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Log a weigh-in', style: context.tt.titleMedium),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: BitelyTextField(controller: input, label: 'Weight', decimal: true, suffix: 'kg', accent: C.weight)),
              const SizedBox(width: 8),
              SecondaryButton(date == todayEpochDay() ? 'Today' : formatEpochDay(date, 'd MMM'),
                  icon: Icons.calendar_month_rounded, onPressed: pickDate),
            ]),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(error!, style: context.tt.bodySmall?.copyWith(color: context.cs.error)),
              ),
            const SizedBox(height: 12),
            SizedBox(
                width: double.infinity,
                child: GradientButton('Save weigh-in', onPressed: input.text.trim().isEmpty ? null : add)),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: BitelyTextField(
                    controller: goalInput,
                    label: goalKg > 0 ? 'Goal (now ${formatKg(goalKg)})' : 'Goal weight',
                    decimal: true,
                    suffix: 'kg'),
              ),
              const SizedBox(width: 8),
              SecondaryButton('Set goal', onPressed: goalInput.text.trim().isEmpty ? null : saveGoal),
            ]),
          ]),
        ),
        const SectionHeader('Weigh-ins'),
        if (entries.isEmpty)
          const EmptyState(
              icon: Icons.monitor_weight_rounded, title: 'No weigh-ins yet', text: 'Your entries will show up here.', tint: C.weight),
        for (final w in entries.reversed)
          BitelyCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(children: [
              Expanded(child: Text(formatEpochDay(w.epochDay), style: context.tt.bodyMedium)),
              Text('${formatKg(w.weightKg)} kg', style: context.tt.titleSmall),
              const SizedBox(width: 8),
              SmallIconCircle(icon: Icons.close_rounded, tooltip: 'Delete weigh-in', onTap: () => ref.read(weightRepoProvider).delete(w)),
            ]),
          ),
      ]),
    );
  }
}
