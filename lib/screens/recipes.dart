import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../data/models.dart';
import '../services/billing.dart';
import '../services/portion.dart' show EntryLimits;
import '../services/recipe_import.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/charts.dart';
import '../widgets/pro.dart';

String servingText(double servings, int of) =>
    '${servings == 1 ? '1 serving' : '${servings.toStringAsFixed(1)} servings'} (recipe makes $of)';

MealPlanItem planItemFrom(RecipeWithIngredients r, int day, MealType meal) => MealPlanItem(
      epochDay: day,
      mealType: meal,
      recipeId: r.recipe.id,
      name: r.recipe.name,
      servingDescription: '1 serving',
      calories: r.caloriesPerServing,
      proteinG: round1(r.proteinPerServing),
      carbsG: round1(r.carbsPerServing),
      fatG: round1(r.fatPerServing),
      createdAtMillis: DateTime.now().millisecondsSinceEpoch,
    );

/// Saves an imported recipe the same way the native app does.
Future<int> saveImported(RecipeRepository repo, ImportedRecipe r) {
  final lines = [for (final i in r.ingredients) RecipeIngredient(name: i)];
  final has = r.caloriesPerServing != null;
  if (has) {
    // The source lists nutrition per serving only; store it as one line covering the whole recipe.
    lines.insert(
        0,
        RecipeIngredient(
          name: 'Nutrition from source (whole recipe)',
          quantity: '${r.servings} servings',
          calories: r.caloriesPerServing! * r.servings,
          proteinG: round1((r.proteinPerServing ?? 0) * r.servings),
          carbsG: round1((r.carbsPerServing ?? 0) * r.servings),
          fatG: round1((r.fatPerServing ?? 0) * r.servings),
        ));
  }
  return repo.save(
    Recipe(
      name: r.name,
      servings: r.servings,
      sourceUrl: r.sourceUrl,
      createdAtMillis: DateTime.now().millisecondsSinceEpoch,
      notes: has
          ? 'Imported. Nutrition comes from the source page; ingredient lines have no macros.'
          : 'Imported without nutrition info. Edit the ingredients to add calories and macros.',
    ),
    lines,
  );
}

// ---------------------------------------------------------------- list
class RecipesScreen extends ConsumerWidget {
  const RecipesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recipes = ref.watch(recipesProvider).value ?? const <RecipeWithIngredients>[];
    final isPro = ref.watch(isProProvider);
    final atLimit = !isPro && recipes.length >= ProLimits.freeRecipes;
    VoidCallback gate(String route) => () => atLimit ? openPaywall(context, 'recipes') : context.push(route);
    return Scaffold(
      body: PageList(gap: 12, padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        ScreenHeader(eyebrow: 'Cook & save', title: 'Recipes', onBack: () => context.pop()),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: GradientButton('New recipe', icon: Icons.menu_book_rounded, onPressed: gate('/more/recipes/edit/0'))),
            const SizedBox(width: 12),
            Expanded(child: SecondaryButton('Import link', icon: Icons.link_rounded, onPressed: gate('/more/recipes/import'))),
          ]),
        ),
        if (atLimit)
          ProLockRow(
            title: "You've used all ${ProLimits.freeRecipes} free recipes",
            text: 'Go Pro for unlimited recipes and imports',
            onTap: () => openPaywall(context, 'recipes'),
          ),
        if (recipes.isEmpty)
          const BitelyCard(
            child: EmptyState(
                icon: Icons.menu_book_rounded,
                title: 'No recipes yet',
                text: 'Build one from ingredients or import it from a recipe website.',
                tint: C.recipe),
          )
        else
          SectionHeader('Your recipes',
              trailing: Text(isPro ? '${recipes.length}' : '${recipes.length} of ${ProLimits.freeRecipes} free',
                  style: context.tt.labelLarge?.copyWith(color: context.cs.onSurfaceVariant))),
        for (final r in recipes) _RecipeCard(r, () => context.push('/more/recipes/${r.recipe.id}')),
      ]),
    );
  }
}

class _RecipeCard extends StatelessWidget {
  const _RecipeCard(this.r, this.onTap);
  final RecipeWithIngredients r;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = r.recipe.servings, n = r.ingredients.length;
    return BitelyCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: C.recipe.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(16)),
          child: Text(r.recipe.name.isEmpty ? '?' : r.recipe.name.characters.first.toUpperCase(), style: context.tt.headlineSmall?.copyWith(color: C.recipe)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.recipe.name, style: context.tt.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
                '$s serving${s == 1 ? '' : 's'} · $n ingredient${n == 1 ? '' : 's'}${r.recipe.sourceUrl != null ? ' · imported' : ''}',
                style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            const SizedBox(height: 4),
            MacroDots(r.proteinPerServing, r.carbsPerServing, r.fatPerServing),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${r.caloriesPerServing}', style: context.tt.titleLarge),
          Text('kcal/serving', style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant)),
        ]),
      ]),
    );
  }
}

// ---------------------------------------------------------------- detail
class RecipeDetailScreen extends ConsumerStatefulWidget {
  const RecipeDetailScreen({super.key, required this.id});
  final int id;
  @override
  ConsumerState<RecipeDetailScreen> createState() => _RecipeDetailState();
}

class _RecipeDetailState extends ConsumerState<RecipeDetailScreen> {
  MealType meal = MealType.forHour(DateTime.now().hour);
  int planDay = 0;
  String? message;

  Future<void> logServing(RecipeWithIngredients r) async {
    await ref.read(foodRepoProvider).add(FoodEntry(
          name: r.recipe.name,
          servingDescription: servingText(1, r.recipe.servings),
          calories: r.caloriesPerServing,
          proteinG: round1(r.proteinPerServing),
          carbsG: round1(r.carbsPerServing),
          fatG: round1(r.fatPerServing),
          mealType: meal,
          epochDay: todayEpochDay(),
          createdAtMillis: DateTime.now().millisecondsSinceEpoch,
          source: EntrySource.recipe,
        ));
    if (mounted) setState(() => message = "Logged to today's ${meal.label.toLowerCase()}");
  }

  Future<void> addToPlan(RecipeWithIngredients r) async {
    final day = todayEpochDay() + planDay;
    await ref.read(planRepoProvider).insert(planItemFrom(r, day, meal));
    if (mounted) setState(() => message = 'Added to plan for ${formatEpochDay(day, 'EEEE')} ${meal.label.toLowerCase()}');
  }

  Future<void> delete(RecipeWithIngredients r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete recipe?'),
        content: Text('"${r.recipe.name}" will be removed. Logged meals stay in your history.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(recipeRepoProvider).delete(r.recipe.id);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(recipeProvider(widget.id));
    final r = async.value;
    if (r == null) {
      return Scaffold(
        body: PageList(children: [
          ScreenHeader(eyebrow: 'Recipe', title: async.isLoading ? 'Loading…' : 'Not found', onBack: () => context.pop()),
        ]),
      );
    }
    final isPro = ref.watch(isProProvider);
    return Scaffold(
      body: PageList(gap: 16, padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        ScreenHeader(eyebrow: 'Recipe · ${r.recipe.servings} servings', title: r.recipe.name, onBack: () => context.pop()),
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Per serving', style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              ValueUnit('${r.caloriesPerServing}', 'kcal', style: context.tt.displaySmall),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('${r.totalCalories} kcal total', style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
              ),
            ]),
            const SizedBox(height: 12),
            MacroSplitBar(p: r.proteinPerServing, c: r.carbsPerServing, f: r.fatPerServing),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: StatTile(label: 'Protein', value: '${r.proteinPerServing.round()}', unit: 'g', accent: C.protein)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: 'Carbs', value: '${r.carbsPerServing.round()}', unit: 'g', accent: C.carbs)),
              const SizedBox(width: 8),
              Expanded(child: StatTile(label: 'Fat', value: '${r.fatPerServing.round()}', unit: 'g', accent: C.fat)),
            ]),
          ]),
        ),
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Log or plan a serving', style: context.tt.titleMedium),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in MealType.values) PillChip(m.label, selected: meal == m, accent: m.tint, onTap: () => setState(() => meal = m)),
            ]),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: GradientButton('Log 1 serving to today', onPressed: () => logServing(r))),
            const SizedBox(height: 16),
            Text('Or add to your meal plan', style: context.tt.labelLarge?.copyWith(color: context.cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (var i = 0; i < 7; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PillChip(
                      '${i == 0 ? 'Today' : formatEpochDay(todayEpochDay() + i, 'EEE d')}${!isPro && i >= ProLimits.freePlanDays ? ' · PRO' : ''}',
                      selected: planDay == i,
                      onTap: () => !isPro && i >= ProLimits.freePlanDays ? openPaywall(context, 'plan') : setState(() => planDay = i),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            SizedBox(
                width: double.infinity,
                child: SecondaryButton('Add to plan', icon: Icons.calendar_month_rounded, onPressed: () => addToPlan(r))),
            if (message != null) ...[
              const SizedBox(height: 12),
              InfoBanner(
                  title: 'Done',
                  text: message!,
                  container: context.cs.primaryContainer,
                  content: context.cs.onPrimaryContainer,
                  accent: context.cs.primary),
            ],
          ]),
        ),
        SectionHeader('Ingredients',
            trailing: Text('${r.ingredients.length}', style: context.tt.labelLarge?.copyWith(color: context.cs.onSurfaceVariant))),
        BitelyCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(children: [
            for (final (i, ing) in r.sorted.indexed) ...[
              if (i > 0) Divider(height: 1, color: context.cs.outlineVariant),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  const Dot(C.recipe, 8),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(ing.name, style: context.tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                      if (ing.quantity.trim().isNotEmpty)
                        Text(ing.quantity, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                    ]),
                  ),
                  Text(ing.calories > 0 ? '${ing.calories} kcal' : '—',
                      style: context.tt.labelLarge?.copyWith(color: context.cs.onSurfaceVariant)),
                ]),
              ),
            ],
          ]),
        ),
        if (r.recipe.notes != null) InfoBanner(title: 'Notes', text: r.recipe.notes!),
        if (r.recipe.sourceUrl != null)
          Text('Source: ${r.recipe.sourceUrl}', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
        Row(children: [
          Expanded(child: SecondaryButton('Edit', onPressed: () => context.push('/more/recipes/edit/${r.recipe.id}'))),
          const SizedBox(width: 12),
          Expanded(child: SecondaryButton('Delete', onPressed: () => delete(r))),
        ]),
      ]),
    );
  }
}

// ---------------------------------------------------------------- editor
class _IngredientDraft {
  final name = TextEditingController(),
      qty = TextEditingController(),
      kcal = TextEditingController(),
      p = TextEditingController(),
      c = TextEditingController(),
      f = TextEditingController();
  List<TextEditingController> get all => [name, qty, kcal, p, c, f];
  static double _d(TextEditingController t) => double.tryParse(t.text.replaceAll(',', '.')) ?? 0;
  int get kcalV => int.tryParse(kcal.text) ?? 0;
  double get pV => _d(p);
  double get cV => _d(c);
  double get fV => _d(f);
  void dispose() {
    for (final t in all) {
      t.dispose();
    }
  }
}

class RecipeEditorScreen extends ConsumerStatefulWidget {
  const RecipeEditorScreen({super.key, required this.id});
  final int id;
  @override
  ConsumerState<RecipeEditorScreen> createState() => _RecipeEditorState();
}

class _RecipeEditorState extends ConsumerState<RecipeEditorScreen> {
  final name = TextEditingController(), servings = TextEditingController(text: '2'), notes = TextEditingController();
  final List<_IngredientDraft> items = [];
  String? sourceUrl;
  int createdAt = DateTime.now().millisecondsSinceEpoch;
  String? error;
  bool get isNew => widget.id == 0;

  @override
  void initState() {
    super.initState();
    servings.addListener(() => setState(() {}));
    if (isNew) {
      _add();
    } else {
      ref.read(recipeRepoProvider).get(widget.id).then((r) {
        if (r == null || !mounted) return;
        setState(() {
          name.text = r.recipe.name;
          servings.text = '${r.recipe.servings}';
          notes.text = r.recipe.notes ?? '';
          sourceUrl = r.recipe.sourceUrl;
          createdAt = r.recipe.createdAtMillis;
          for (final i in r.sorted) {
            final d = _add();
            d.name.text = i.name;
            d.qty.text = i.quantity;
            d.kcal.text = i.calories > 0 ? '${i.calories}' : '';
            d.p.text = i.proteinG > 0 ? fmtNum(i.proteinG) : '';
            d.c.text = i.carbsG > 0 ? fmtNum(i.carbsG) : '';
            d.f.text = i.fatG > 0 ? fmtNum(i.fatG) : '';
          }
          if (items.isEmpty) _add();
        });
      });
    }
  }

  _IngredientDraft _add() {
    final d = _IngredientDraft();
    for (final t in d.all) {
      t.addListener(() => setState(() {}));
    }
    items.add(d);
    return d;
  }

  @override
  void dispose() {
    name.dispose();
    servings.dispose();
    notes.dispose();
    for (final d in items) {
      d.dispose();
    }
    super.dispose();
  }

  int get servingsInt => (int.tryParse(servings.text) ?? 1).clamp(1, 999);

  bool saving = false;

  Future<void> save() async {
    if (saving) return; // a double tap must not create the recipe twice (or slip past the free limit)
    final lines = items.where((d) => d.name.text.trim().isNotEmpty).toList();
    if (name.text.trim().isEmpty) return setState(() => error = 'Give your recipe a name');
    if (lines.isEmpty) return setState(() => error = 'Add at least one ingredient');
    if (lines.any((d) => d.kcalV > EntryLimits.maxCalories * 10)) {
      return setState(() => error = 'One ingredient has over ${EntryLimits.maxCalories * 10} kcal. Check for an extra zero.');
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final repo = ref.read(recipeRepoProvider);
      if (isNew && !ref.read(isProProvider) && await repo.count() >= ProLimits.freeRecipes) {
        if (mounted) openPaywall(context, 'recipes');
        return;
      }
      final id = await repo.save(
        Recipe(
            id: widget.id,
            name: name.text.trim(),
            servings: servingsInt,
            sourceUrl: sourceUrl,
            notes: notes.text.trim().isEmpty ? null : notes.text.trim(),
            createdAtMillis: createdAt),
        [
          for (final d in lines)
            RecipeIngredient(name: d.name.text.trim(), quantity: d.qty.text.trim(), calories: d.kcalV, proteinG: d.pV, carbsG: d.cV, fatG: d.fV),
        ],
      );
      if (!mounted) return;
      if (isNew) {
        context.pushReplacement('/more/recipes/$id');
      } else {
        context.pop();
      }
    } catch (e) {
      if (mounted) setState(() => error = e is StateError ? e.message : 'Could not save the recipe: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = servingsInt;
    final kcal = items.fold<int>(0, (a, d) => a + d.kcalV) ~/ s;
    double sum(double Function(_IngredientDraft) f) => items.fold<double>(0, (a, d) => a + f(d)) / s;
    return Scaffold(
      body: PageList(gap: 16, padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
        ScreenHeader(
            eyebrow: isNew ? 'Build from ingredients' : 'Edit recipe', title: isNew ? 'New recipe' : 'Edit recipe', onBack: () => context.pop()),
        BitelyCard(
          child: Column(children: [
            BitelyTextField(controller: name, label: 'Recipe name'),
            const SizedBox(height: 12),
            BitelyTextField(controller: servings, label: 'Servings', digitsOnly: true, suffix: 'servings'),
          ]),
        ),
        BitelyCard(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            const TintedIcon(Icons.bolt_rounded, C.recipe),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Per serving', style: context.tt.labelMedium?.copyWith(color: context.cs.onSurfaceVariant)),
                MacroDots(sum((d) => d.pV), sum((d) => d.cV), sum((d) => d.fV)),
              ]),
            ),
            ValueUnit('$kcal', 'kcal', style: context.tt.headlineSmall),
          ]),
        ),
        const SectionHeader('Ingredients'),
        for (final (i, d) in items.indexed) _ingredientCard(i, d),
        DashedBorder(
          color: C.recipe.withValues(alpha: 0.45),
          radius: 16,
          child: Material(
            color: C.recipe.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => setState(_add),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.add_rounded, color: C.recipe, size: 18),
                  const SizedBox(width: 8),
                  Text('Add ingredient', style: context.tt.labelLarge?.copyWith(color: C.recipe)),
                ]),
              ),
            ),
          ),
        ),
        BitelyTextField(controller: notes, label: 'Notes (optional)', maxLines: 3),
        if (error != null)
          InfoBanner(
              title: 'Almost there',
              text: error!,
              container: context.cs.errorContainer,
              content: context.cs.onErrorContainer,
              accent: context.cs.error),
        GradientButton('Save recipe', onPressed: save),
      ]),
    );
  }

  Widget _ingredientCard(int i, _IngredientDraft d) => BitelyCard(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Row(children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: C.recipe.withValues(alpha: 0.14)),
              child: Text('${i + 1}', style: context.tt.labelLarge?.copyWith(color: C.recipe)),
            ),
            const SizedBox(width: 10),
            Expanded(
                child: Text(d.name.text.trim().isEmpty ? 'Ingredient' : d.name.text,
                    style: context.tt.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
            SmallIconCircle(
              icon: Icons.close_rounded,
              tooltip: 'Remove ingredient',
              onTap: () => setState(() {
                if (items.length > 1) {
                  items.removeAt(i).dispose();
                } else {
                  for (final t in d.all) {
                    t.clear();
                  }
                }
              }),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(flex: 16, child: BitelyTextField(controller: d.name, label: 'Name')),
            const SizedBox(width: 8),
            Expanded(flex: 10, child: BitelyTextField(controller: d.qty, label: 'Amount')),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: BitelyTextField(controller: d.kcal, label: 'kcal', digitsOnly: true)),
            const SizedBox(width: 8),
            Expanded(child: BitelyTextField(controller: d.p, label: 'P g', decimal: true, accent: C.protein)),
            const SizedBox(width: 8),
            Expanded(child: BitelyTextField(controller: d.c, label: 'C g', decimal: true, accent: C.carbs)),
            const SizedBox(width: 8),
            Expanded(child: BitelyTextField(controller: d.f, label: 'F g', decimal: true, accent: C.fat)),
          ]),
        ]),
      );
}

// ---------------------------------------------------------------- import
class RecipeImportScreen extends ConsumerStatefulWidget {
  const RecipeImportScreen({super.key});
  @override
  ConsumerState<RecipeImportScreen> createState() => _RecipeImportState();
}

class _RecipeImportState extends ConsumerState<RecipeImportScreen> {
  final url = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    url.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    url.dispose();
    super.dispose();
  }

  Future<void> run() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    final repo = ref.read(recipeRepoProvider);
    if (!ref.read(isProProvider) && await repo.count() >= ProLimits.freeRecipes) {
      if (mounted) openPaywall(context, 'recipes');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await ref.read(recipeImporterProvider).import(url.text);
      final id = await saveImported(repo, r);
      if (mounted) context.pushReplacement('/more/recipes/$id');
    } on RecipeImportError catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (e) {
      if (mounted) setState(() => error = 'Import failed: $e. You can add the recipe manually.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget step(int n, String t) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: context.cs.primaryContainer),
              child: Text('$n', style: context.tt.labelMedium?.copyWith(color: context.cs.onPrimaryContainer)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(t, style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant))),
          ]),
        );
    return Scaffold(
      body: PageList(gap: 16, padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
        ScreenHeader(eyebrow: 'Recipes', title: 'Import from link', onBack: () => context.pop()),
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const TintedIcon(Icons.link_rounded, C.recipe, size: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Paste a recipe URL', style: context.tt.titleMedium),
                  Text("We'll pull the name, servings and ingredients",
                      style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            BitelyTextField(controller: url, label: 'https://…', keyboardType: TextInputType.url),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: GradientButton(busy ? 'Reading the page…' : 'Import recipe',
                  icon: Icons.link_rounded, loading: busy, onPressed: url.text.trim().length > 4 ? run : null),
            ),
          ]),
        ),
        if (error != null) ...[
          InfoBanner(
              title: "Couldn't import",
              text: error!,
              container: context.cs.errorContainer,
              content: context.cs.onErrorContainer,
              accent: context.cs.error),
          SecondaryButton('Create it manually instead',
              icon: Icons.menu_book_rounded, onPressed: () => context.pushReplacement('/more/recipes/edit/0')),
        ],
        BitelyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('How it works', style: context.tt.titleMedium),
            const SizedBox(height: 12),
            step(1, 'Most recipe sites publish structured recipe data (schema.org Recipe) inside the page.'),
            step(2, 'KCALORA downloads the page and reads that data. Nothing else is sent anywhere.'),
            step(3, "If the site lists nutrition per serving, it's used. Otherwise add calories per ingredient afterwards."),
          ]),
        ),
        const InfoBanner(
            title: 'Tip',
            text: "Sites that block apps or have no recipe data can't be imported. You can always build the recipe by hand.",
            icon: Icons.auto_awesome_rounded),
      ]),
    );
  }
}
