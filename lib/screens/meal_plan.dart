import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/billing.dart';
import '../state/providers.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/pro.dart';
import 'recipes.dart';

class MealPlanScreen extends ConsumerStatefulWidget {
  const MealPlanScreen({super.key});
  @override
  ConsumerState<MealPlanScreen> createState() => _MealPlanState();
}

class _MealPlanState extends ConsumerState<MealPlanScreen> {
  final int start = todayEpochDay();
  int selected = 0;
  String? message;

  int get day => start + selected;

  Future<void> apply(int day) async {
    final list = await ref.read(planRepoProvider).forDay(day);
    if (!mounted) return;
    if (list.isEmpty) return setState(() => message = 'Nothing planned for this day yet');
    // Tapping the button twice must not double the day's calories: plan items already in the log are skipped.
    final logged = await ref.read(foodRepoProvider).forDay(day);
    // Counted, not a set: a plan with two identical bananas still logs both the first time.
    final already = <(String, MealType, int), int>{};
    for (final e in logged.where((e) => e.source == EntrySource.mealPlan)) {
      final k = (e.name, e.mealType, e.calories);
      already[k] = (already[k] ?? 0) + 1;
    }
    final fresh = <MealPlanItem>[];
    for (final p in list) {
      final k = (p.name, p.mealType, p.calories);
      final n = already[k] ?? 0;
      if (n > 0) {
        already[k] = n - 1;
      } else {
        fresh.add(p);
      }
    }
    if (fresh.isEmpty) {
      if (mounted) setState(() => message = 'This day is already in your log');
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    await ref.read(foodRepoProvider).addAll([
      for (final (i, p) in fresh.indexed)
        FoodEntry(
            name: p.name,
            servingDescription: p.servingDescription,
            calories: p.calories,
            proteinG: p.proteinG,
            carbsG: p.carbsG,
            fatG: p.fatG,
            mealType: p.mealType,
            epochDay: p.epochDay,
            createdAtMillis: now + i,
            source: EntrySource.mealPlan),
    ]);
    if (!mounted) return;
    final skipped = list.length - fresh.length;
    setState(() => message = 'Added ${fresh.length} item${fresh.length > 1 ? 's' : ''} to your log'
        '${skipped > 0 ? ' ($skipped already logged)' : ''}');
  }

  @override
  Widget build(BuildContext context) {
    final isPro = ref.watch(isProProvider);
    final goal = ref.watch(settingsProvider.select((s) => s.calorieGoal));
    final items = ref.watch(planRangeProvider((start, start + 6))).value ?? const <MealPlanItem>[];
    bool locked(int i) => !isPro && i >= ProLimits.freePlanDays;
    // Pro lapsed while a later day was selected → back to today.
    final sel = locked(selected) ? 0 : selected;
    final dayItems = items.where((i) => i.epochDay == start + sel).toList();
    final total = dayItems.fold<int>(0, (a, i) => a + i.calories);
    double sum(double Function(MealPlanItem) f) => dayItems.fold<double>(0, (a, i) => a + f(i));

    return Scaffold(
      body: PageList(gap: 16, padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        ScreenHeader(eyebrow: 'Your week ahead', title: 'Meal plan', onBack: () => context.pop()),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(children: [
            for (var i = 0; i < 7; i++) _dayChip(i, sel == i, locked(i), items.where((x) => x.epochDay == start + i).length),
          ]),
        ),
        if (!isPro)
          ProLockRow(
              title: 'Plan the full week', text: 'Free covers today + 2 days. Pro unlocks all 7.', onTap: () => openPaywall(context, 'plan')),
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Planned for ${sel == 0 ? 'today' : formatEpochDay(start + sel, 'EEEE')}',
                      style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
                  ValueUnit('$total', '/ $goal kcal', style: context.tt.headlineMedium),
                ]),
              ),
              const TintedIcon(Icons.calendar_month_rounded, C.plan, size: 48),
            ]),
            const SizedBox(height: 12),
            ProgressBar(total / (goal < 1 ? 1 : goal), color: C.plan, height: 8),
            const SizedBox(height: 8),
            MacroDots(sum((i) => i.proteinG), sum((i) => i.carbsG), sum((i) => i.fatG)),
          ]),
        ),
        for (final m in MealType.values)
          _PlanMealCard(
            meal: m,
            items: dayItems.where((i) => i.mealType == m).toList(),
            onAdd: () => _openSheet(m, start + sel),
            onDelete: (i) => ref.read(planRepoProvider).delete(i),
          ),
        if (message != null)
          InfoBanner(
              title: 'Meal plan',
              text: message!,
              container: context.cs.primaryContainer,
              content: context.cs.onPrimaryContainer,
              accent: context.cs.primary),
        GradientButton('Add this day to my food log', onPressed: dayItems.isEmpty ? null : () => apply(start + sel)),
      ]),
    );
  }

  Widget _dayChip(int i, bool sel, bool lock, int count) {
    final d = dateOfEpochDay(start + i);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: sel ? C.plan : (lock ? context.cs.surfaceContainerHigh : context.cs.surface),
        elevation: sel ? 6 : 0,
        shadowColor: C.plan.withValues(alpha: 0.5),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18), side: sel ? BorderSide.none : BorderSide(color: context.cs.outlineVariant)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => lock
              ? openPaywall(context, 'plan')
              : setState(() {
                  selected = i;
                  message = null;
                }),
          child: SizedBox(
            width: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(children: [
                Text(formatDay(d, 'EEE'),
                    style: context.tt.labelSmall?.copyWith(color: sel ? Colors.white.withValues(alpha: 0.85) : context.cs.onSurfaceVariant)),
                Text('${d.day}', style: context.tt.titleLarge?.copyWith(color: sel ? Colors.white : context.cs.onSurface)),
                SizedBox(
                  height: 12,
                  child: lock
                      ? const Icon(Icons.lock_rounded, size: 12, color: C.proGoldDeep, semanticLabel: 'Pro')
                      : Center(child: Dot(count == 0 ? Colors.transparent : (sel ? Colors.white : C.plan), 6)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  void _openSheet(MealType meal, int day) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.cs.surface,
      builder: (_) => _AddToPlanSheet(meal: meal, day: day),
    );
  }
}

class _PlanMealCard extends StatelessWidget {
  const _PlanMealCard({required this.meal, required this.items, required this.onAdd, required this.onDelete});
  final MealType meal;
  final List<MealPlanItem> items;
  final VoidCallback onAdd;
  final ValueChanged<MealPlanItem> onDelete;
  @override
  Widget build(BuildContext context) => BitelyCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
        child: Column(children: [
          Row(children: [
            TintedIcon(meal.icon, meal.tint),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(meal.label, style: context.tt.titleMedium),
                Text(items.isEmpty ? 'Nothing planned' : '${items.fold<int>(0, (a, i) => a + i.calories)} kcal planned',
                    style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
              ]),
            ),
            SmallIconCircle(icon: Icons.add_rounded, color: meal.tint, size: 32, tooltip: 'Plan ${meal.label}', onTap: onAdd),
          ]),
          for (final p in items) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: context.cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.name, style: context.tt.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('${p.servingDescription}${p.recipeId != null ? ' · recipe' : ''}',
                        style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                  ]),
                ),
                Text('${p.calories} kcal', style: context.tt.labelLarge),
                const SizedBox(width: 8),
                SmallIconCircle(icon: Icons.close_rounded, size: 24, tooltip: 'Remove ${p.name}', onTap: () => onDelete(p)),
              ]),
            ),
          ],
        ]),
      );
}

class _AddToPlanSheet extends ConsumerStatefulWidget {
  const _AddToPlanSheet({required this.meal, required this.day});
  final MealType meal;
  final int day;
  @override
  ConsumerState<_AddToPlanSheet> createState() => _AddToPlanSheetState();
}

class _AddToPlanSheetState extends ConsumerState<_AddToPlanSheet> {
  int tab = 0;
  final name = TextEditingController(), kcal = TextEditingController();

  @override
  void initState() {
    super.initState();
    name.addListener(() => setState(() {}));
    kcal.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    name.dispose();
    kcal.dispose();
    super.dispose();
  }

  Future<void> _insert(MealPlanItem i) async {
    await ref.read(planRepoProvider).insert(i);
    if (mounted) Navigator.pop(context);
  }

  MealPlanItem _item(String n, String serving, int c, double p, double cb, double f) => MealPlanItem(
      epochDay: widget.day,
      mealType: widget.meal,
      name: n,
      servingDescription: serving,
      calories: c,
      proteinG: p,
      carbsG: cb,
      fatG: f,
      createdAtMillis: DateTime.now().millisecondsSinceEpoch);

  @override
  Widget build(BuildContext context) {
    final recipes = ref.watch(recipesProvider).value ?? const <RecipeWithIngredients>[];
    final recent = ref.watch(recentFoodsProvider).value ?? const <FoodEntry>[];
    final muted = TextStyle(color: context.cs.onSurfaceVariant);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Text('Add to ${widget.meal.label.toLowerCase()}', style: context.tt.titleLarge),
          const SizedBox(height: 12),
          PillSegmented(options: const ['Recipes', 'Recent', 'Quick'], selected: tab, onSelect: (i) => setState(() => tab = i)),
          const SizedBox(height: 12),
          if (tab == 0)
            if (recipes.isEmpty)
              Text('No recipes yet. Create one under Recipes.', style: muted)
            else
              for (final r in recipes)
                _SheetRow(r.recipe.name, '${r.caloriesPerServing} kcal / serving', () => _insert(planItemFrom(r, widget.day, widget.meal))),
          if (tab == 1)
            if (recent.isEmpty)
              Text('Foods you log will show up here.', style: muted)
            else
              for (final e in recent)
                _SheetRow(e.name, '${e.calories} kcal · ${e.servingDescription}',
                    () => _insert(_item(e.name, e.servingDescription, e.calories, e.proteinG, e.carbsG, e.fatG))),
          if (tab == 2) ...[
            BitelyTextField(controller: name, label: 'Food name'),
            const SizedBox(height: 12),
            BitelyTextField(controller: kcal, label: 'Calories', digitsOnly: true, suffix: 'kcal'),
            const SizedBox(height: 12),
            GradientButton('Add to plan',
                onPressed: name.text.trim().isEmpty || kcal.text.isEmpty
                    ? null
                    : () => _insert(_item(name.text.trim(), '1 serving', int.tryParse(kcal.text) ?? 0, 0, 0, 0))),
          ],
          const SizedBox(height: 12),
          SecondaryButton('Close', onPressed: () => Navigator.pop(context)),
        ]),
      ),
    );
  }
}

class _SheetRow extends StatelessWidget {
  const _SheetRow(this.title, this.subtitle, this.onTap);
  final String title, subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: context.cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: context.tt.titleSmall),
                    Text(subtitle, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                  ]),
                ),
                Icon(Icons.add_rounded, color: context.cs.primary),
              ]),
            ),
          ),
        ),
      );
}
