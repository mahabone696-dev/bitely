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
import '../services/companion.dart';
import '../widgets/companion.dart';
import '../widgets/skills.dart';
import '../widgets/entry_actions.dart';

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
    final isPro = ref.watch(isProProvider);
    final entries = ref.watch(entriesForDayProvider(day)).value ?? const <FoodEntry>[];
    final water = ref.watch(waterForDayProvider(day)).value ?? const <WaterLog>[];
    final fast = ref.watch(activeFastProvider).value;
    // The 1 s ticker is only needed for the live fasting timer. Without a running fast, rebuild once a minute (the
    // greeting and the companion's time-of-day lines) instead of re-laying out the whole page every second.
    final now = fast != null
        ? ref.watch(nowProvider).value ?? DateTime.now().millisecondsSinceEpoch
        : (ref.watch(nowProvider.select((v) => (v.value ?? 0) ~/ 60000)) * 60000).nonZeroOr(DateTime.now().millisecondsSinceEpoch);
    final yesterday = day == today ? ref.watch(entriesForDayProvider(day - 1)).value ?? const <FoodEntry>[] : const <FoodEntry>[];
    final kcal = entries.fold<int>(0, (a, e) => a + e.calories);
    final p = entries.fold<double>(0, (a, e) => a + e.proteinG);
    final c = entries.fold<double>(0, (a, e) => a + e.carbsG);
    final f = entries.fold<double>(0, (a, e) => a + e.fatG);
    final waterMl = water.fold<int>(0, (a, w) => a + w.amountMl);
    final first = s.userName.trim().split(' ').first;
    final t = ref.watch(targetsProvider(day));

    final companion = ref.watch(companionProvider);
    final showCompanion = ref.watch(isProProvider) && companion != null;
    return PageList(gap: 14, padding: const EdgeInsets.fromLTRB(16, 8, 16, 130), children: [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: Row(children: [
          if (showCompanion)
            GestureDetector(
              onTap: () => context.push('/more/companion'),
              child: CompanionAvatar(companion: companion, size: 48, animate: false, badge: false),
            )
          else
            _Initials(first.isEmpty || s.isGuest ? null : first),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                day == today ? greeting() + (first.isNotEmpty && !s.isGuest ? ', $first' : '') : formatEpochDay(day, 'EEEE'),
                style: context.tt.titleLarge?.copyWith(fontSize: 21),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(day == today ? 'Stay consistent. Results follow.' : friendlyDay(day),
                  style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          CircleIconButton(
            icon: Icons.insights_rounded,
            tooltip: 'Insights',
            badge: entries.isNotEmpty,
            onTap: () => context.go('/insights'),
          ),
        ]),
      ),
      if (day == today && hardModeOver(ref, day, kcal)) HardModeBanner(day: day, kcal: kcal),
      _Hero(
        kcal: kcal,
        day: day,
        goal: t.kcal,
        notes: t.notes,
        dayPicker: _DayPicker(
          day: day,
          canForward: day < today,
          onShift: (d) => setState(() => _day = day + d),
          onToday: () => setState(() => _day = null),
        ),
      ),
      MacroChips(p: p, c: c, f: f, pGoal: t.proteinG, cGoal: t.carbsG, fGoal: t.fatG),
      if (day == today)
        CompanionSlot(
          reaction: reactTo(
            CompanionSignals(
              kcal: kcal,
              kcalGoal: t.kcal,
              proteinG: p,
              proteinGoal: t.proteinG,
              waterMl: waterMl,
              waterGoal: s.waterGoalMl,
              entriesToday: entries.length,
              streak: ref.watch(streakProvider),
              hour: DateTime.fromMillisecondsSinceEpoch(now).hour,
              fastActive: fast != null,
              fastProgress: fast == null ? 0 : (now - fast.startMillis) / (fast.targetHours * 3600000),
            ),
            name: companion?.name ?? 'Sprig',
            species: companion?.species ?? CompanionSpecies.sprig,
          ),
        ),
      if (day == today) CompanionSkillCard(day: day),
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
                  style: context.tt.titleLarge?.copyWith(fontWeight: FontWeight.w700), maxLines: 1),
              progress: fast == null ? 0 : fast.durationMillis(now) / (fast.targetHours * 3600000),
              onTap: () => context.push('/more/fasting'),
              action: fast != null ? const Dot(C.fast, 8) : null,
            ),
          ),
        ]),
      ),
      SectionHeader('Logged meals',
          trailing: Text('${entries.length} logged', style: context.tt.labelLarge?.copyWith(color: context.cs.onSurfaceVariant))),
      for (final m in MealType.values)
        MealCard(
          meal: m,
          items: entries.where((e) => e.mealType == m).toList(),
          onAdd: () => context.push('/log?day=$day&meal=${m.name}'),
          onDelete: (e) => deleteEntryWithUndo(context, ref, e),
          onEdit: (e) => context.push('/log?day=$day&edit=${e.id}'),
          onCopyPrevious: yesterday.any((e) => e.mealType == m) ? () => copyMealFromPreviousDay(context, ref, day, m) : null,
          previousKcal: () {
            final y = yesterday.where((e) => e.mealType == m);
            return y.isEmpty ? null : y.fold<int>(0, (a, e) => a + e.calories);
          }(),
        ),
      if (!isPro)
        ProUpsellCard(
          title: 'Hit your target more often',
          text: 'Pro adds full-week meal plans, 30-day insights, unlimited recipes, your Companion and its special skill. 7 days free.',
          onTap: () => openPaywall(context, 'today'),
        ),
    ]);
  }
}

class _Initials extends StatelessWidget {
  const _Initials(this.name);
  final String? name;
  @override
  Widget build(BuildContext context) => Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(colors: [Color(0xFF22272E), Color(0xFF14171B)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          border: Border.all(color: C.lime.withValues(alpha: 0.5), width: 1.4),
          boxShadow: [BoxShadow(color: C.lime.withValues(alpha: 0.18), blurRadius: 14)],
        ),
        child: name == null
            ? Icon(Icons.person_rounded, color: context.cs.onSurfaceVariant)
            : Text(name!.characters.first.toUpperCase(), style: context.tt.titleLarge?.copyWith(color: C.lime)),
      );
}

class _DayPicker extends StatelessWidget {
  const _DayPicker({required this.day, required this.canForward, required this.onShift, required this.onToday});
  final int day;
  final bool canForward;
  final ValueChanged<int> onShift;
  final VoidCallback onToday;
  @override
  Widget build(BuildContext context) {
    Widget arrow(IconData i, String tip, VoidCallback? on) => InkResponse(
          onTap: on,
          radius: 18,
          child: Tooltip(
            message: tip,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(i, size: 18, color: on == null ? context.cs.onSurfaceVariant.withValues(alpha: 0.4) : context.cs.onSurface),
            ),
          ),
        );
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: const Color(0x0DFFFFFF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.bx.cardBorder),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        arrow(Icons.chevron_left_rounded, 'Previous day', () => onShift(-1)),
        InkWell(
          onTap: onToday,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: Row(children: [
              Icon(Icons.calendar_today_rounded, size: 13, color: context.cs.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(formatEpochDay(day, 'MMM d'), style: context.tt.labelLarge),
            ]),
          ),
        ),
        arrow(Icons.chevron_right_rounded, 'Next day', canForward ? () => onShift(1) : null),
      ]),
    );
  }
}

class _Hero extends ConsumerWidget {
  const _Hero({required this.kcal, required this.day, required this.goal, required this.dayPicker, this.notes = const []});
  final int kcal, day, goal;
  final List<String> notes;
  final Widget dayPicker;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final left = goal - kcal;
    final frac = goal > 0 ? kcal / goal : 0.0;
    final status = kcal == 0
        ? 'Log your first meal to get the day moving.'
        : frac < 0.5
            ? 'Plenty of room left. Fuel up well.'
            : frac <= 1
                ? "Great job! You're on track to hit your goal."
                : 'A little over today. Tomorrow is a fresh start.';
    return BitelyCard(
      gradient: Brushes.hero,
      radius: 28,
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(friendlyDay(day), style: context.tt.labelLarge?.copyWith(color: context.cs.onSurfaceVariant)),
          const Spacer(),
          dayPicker,
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('CALORIES', style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant, letterSpacing: 1.4, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(thousands(kcal), style: context.tt.displayMedium?.copyWith(fontSize: 52, height: 1.05)),
              ),
              Text('of ${thousands(goal)} kcal', style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
              if (notes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    const Icon(Icons.auto_awesome_rounded, size: 12, color: C.teal),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(notes.join(' · '),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.labelSmall?.copyWith(color: C.teal, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              const SizedBox(height: 12),
              Row(children: [
                Icon(Icons.local_fire_department_rounded, size: 18, color: left >= 0 ? C.lime : C.danger,
                    shadows: [Shadow(color: (left >= 0 ? C.lime : C.danger).withValues(alpha: 0.7), blurRadius: 8)]),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(left >= 0 ? '${thousands(left)} kcal remaining' : '${thousands(-left)} kcal over',
                      style: context.tt.labelLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ]),
              const SizedBox(height: 10),
              Text(status, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(width: 8),
          CalorieRing(consumed: kcal, goal: goal, diameter: 148, stroke: 13),
        ]),
      ]),
    );
  }
}


class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color, this.onTap);
  final String text;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: color.withValues(alpha: 0.12),
        shape: StadiumBorder(side: BorderSide(color: color.withValues(alpha: 0.4))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Text(text, style: context.tt.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600)),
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
        radius: 22,
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [TintedIcon(icon, tint, size: 34, circle: true), const Spacer(), ?action]),
          const SizedBox(height: 14),
          Text(label.toUpperCase(),
              style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant, letterSpacing: 0.8), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: value),
          const SizedBox(height: 10),
          ProgressBar(progress, color: tint),
        ]),
      );
}

extension on int {
  int nonZeroOr(int fallback) => this == 0 ? fallback : this;
}
