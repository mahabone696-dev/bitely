// Stress and edge-case tests added during the robustness pass: hostile inputs, large data sets, concurrency.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:bitely/data/database.dart';
import 'package:bitely/data/models.dart';
import 'package:bitely/services/barcode.dart';
import 'package:bitely/services/csv_export.dart';
import 'package:bitely/services/food_ai.dart';
import 'package:bitely/services/goal_calculator.dart';
import 'package:bitely/services/insights.dart';
import 'package:bitely/services/photo_sweep.dart';
import 'package:bitely/services/portion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

FoodEntry food(String name, int kcal, int day, {MealType meal = MealType.lunch, int t = 0, String? photo}) => FoodEntry(
    name: name,
    servingDescription: '1 serving',
    calories: kcal,
    proteinG: 10,
    carbsG: 20,
    fatG: 5,
    mealType: meal,
    epochDay: day,
    createdAtMillis: t,
    source: EntrySource.manual,
    photoPath: photo);

void main() {
  sqfliteFfiInit();

  group('AI reply parser: hostile model output', () {
    String reply(Map<String, Object?> m) => jsonEncode(m);
    test('NaN / Infinity strings do not crash (NaN.round() used to throw)', () {
      final e = EstimateParser.parse(reply({'dish_name': 'Soup', 'calories': 'NaN', 'protein_g': 'Infinity', 'carbs_g': '-Infinity', 'fat_g': 2}));
      expect(e.calories, 0);
      expect(e.proteinG, 0);
      expect(e.carbsG, 0);
      expect(e.fatG, 2);
    });
    test('units inside strings are read', () {
      final e = EstimateParser.parse(reply({'dish_name': 'Rice', 'calories': '350 kcal', 'protein_g': '7.5g', 'carbs_g': '78,2 g', 'fat_g': '~1 g'}));
      expect(e.calories, 350);
      expect(e.proteinG, 7.5);
      expect(e.carbsG, 78.2);
      expect(e.fatG, 1);
    });
    test('absurd and negative numbers are clamped', () {
      final e = EstimateParser.parse(reply({'dish_name': 'Cake', 'calories': 1e12, 'protein_g': -5, 'carbs_g': 99999, 'fat_g': 12.3456}));
      expect(e.calories, EntryLimits.maxCalories);
      expect(e.proteinG, 0);
      expect(e.carbsG, EntryLimits.maxMacroG);
      expect(e.fatG, 12.3);
    });
    test('missing fields and garbage', () {
      expect(EstimateParser.parse('{"dish_name": "  "}').dishName, 'Unknown dish');
      expect(() => EstimateParser.parse('no json here'), throwsFormatException);
    });
  });

  group('Open Food Facts edge cases', () {
    String body(Map<String, Object?> n) => jsonEncode({'status': 1, 'product': {'product_name': 'Crisps', 'nutriments': n}});
    test('kJ-only products convert to kcal instead of logging 0', () {
      final p = BarcodeLookup.parse('12345678', body({'energy_100g': 2092, 'fat_100g': 30}));
      expect(p.calories, 500);
      expect(p.serving, '100 g');
    });
    test('no energy at all: estimated from macros (4/4/9)', () {
      final p = BarcodeLookup.parse('12345678', body({'proteins_100g': 10, 'carbohydrates_100g': 20, 'fat_100g': 10}));
      expect(p.calories, 210);
    });
    test('kcal wins over kJ, junk values ignored', () {
      final p = BarcodeLookup.parse('12345678', body({'energy-kcal_100g': 'abc', 'energy_100g': 418.4, 'proteins_100g': -3}));
      expect(p.calories, 100);
      expect(p.proteinG, 0);
    });
  });

  test('CSV export neutralises spreadsheet formulas (CSV injection)', () {
    final csv = buildFoodCsv([
      food('=HYPERLINK("http://evil.example","click")', 1, 20000, t: 1),
      food('+cmd', 1, 20000, t: 2),
      food('-2+3', 1, 20000, t: 3),
      food('@SUM(A1)', 1, 20000, t: 4),
      food('Normal - name', 1, 20000, t: 5),
    ]).trim().split('\n');
    expect(csv[1], contains('"\'=HYPERLINK'));
    expect(csv[2], contains('"\'+cmd"'));
    expect(csv[3], contains('"\'-2+3"'));
    expect(csv[4], contains('"\'@SUM(A1)"'));
    expect(csv[5], contains('"Normal - name"'));
  });

  group('Portion + validation', () {
    test('scaling', () {
      expect(const Nutrition(250, 10, 30, 7).scaled(1.5), const Nutrition(375, 15, 45, 10.5));
      expect(const Nutrition(101, 0.1, 0, 0).scaled(0.5), const Nutrition(51, 0.1, 0, 0));
    });
    test('serving text', () {
      expect(scaledServing('100 g', 1.5), '150 g');
      expect(scaledServing('250 ml', 0.5), '125 ml');
      expect(scaledServing('2 slices', 2), '2 slices × 2');
      expect(scaledServing('2 slices × 2', 1.5), '2 slices × 1.5');
      expect(scaledServing('2 slices × 2', 1), '2 slices');
      expect(portionLabel(0.5), '×0.5');
      expect(portionLabel(2), '×2');
    });
    test('entryProblem', () {
      expect(entryProblem(name: 'Toast', kcalText: '250', macroTexts: ['6', '30,5', '']), isNull);
      expect(entryProblem(name: ' ', kcalText: '250', macroTexts: const []), isNotNull);
      expect(entryProblem(name: 'Toast', kcalText: '', macroTexts: const []), isNotNull);
      expect(entryProblem(name: 'Toast', kcalText: '25000', macroTexts: const []), contains('extra zero'));
      expect(entryProblem(name: 'Toast', kcalText: '250', macroTexts: ['1.2.3']), isNotNull);
      expect(entryProblem(name: 'Toast', kcalText: '250', macroTexts: ['5000']), isNotNull);
    });
  });

  test('GoalCalculator fuzz: 20k random wizard profiles stay sane', () {
    final r = Random(42);
    for (var i = 0; i < 20000; i++) {
      final male = r.nextBool();
      final p = BodyProfile(
        male: male,
        age: 13 + r.nextInt(88),
        heightCm: 120 + r.nextDouble() * 110,
        weightKg: 30 + r.nextDouble() * 270,
        goalWeightKg: 30 + r.nextDouble() * 270,
        activity: ActivityLevel.values[r.nextInt(ActivityLevel.values.length)],
        direction: GoalDirection.values[r.nextInt(GoalDirection.values.length)],
        rateKgPerWeek: [0.25, 0.5, 0.75, 1.0][r.nextInt(4)],
      );
      final g = GoalCalculator.compute(p);
      expect(g.calories, greaterThanOrEqualTo(male ? 1500 : 1200));
      expect(g.calories % 10, 0);
      expect(g.proteinG, inInclusiveRange(50, 250));
      expect(g.fatG, greaterThan(0));
      expect(g.carbsG, greaterThanOrEqualTo(50));
      if (g.weeksToGoal != null) expect(g.weeksToGoal, greaterThan(0));
    }
  });

  test('streak over 10 years of data is fast and correct', () {
    const today = 30000;
    final by = {for (var d = today - 3650; d <= today; d++) d: 1800};
    final sw = Stopwatch()..start();
    expect(computeStreak(by, 2000, today), 3651);
    by[today - 100] = 2500; // over target breaks it
    expect(computeStreak(by, 2000, today), 100);
    expect(computeStreak(by, 0, today), 0); // a 0 goal can't loop forever
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });

  group('Database under load (sqflite ffi, in memory)', () {
    late AppDatabase db;
    setUp(() async => db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath));
    tearDown(() => db.close());

    test('5,000 entries: daily totals add up', () async {
      final repo = FoodRepository(db);
      await repo.addAll([for (var i = 0; i < 5000; i++) food('Item $i', 100 + i % 7, 20000 + i % 100, t: i)]);
      final totals = await repo.dailyTotals().first;
      expect(totals.length, 100);
      expect(totals.fold<int>(0, (a, t) => a + t.entryCount), 5000);
      var expected = 0;
      for (var i = 0; i < 5000; i++) {
        expected += 100 + i % 7;
      }
      expect(totals.fold<int>(0, (a, t) => a + t.calories), expected);
    });

    test('1,200 recipes load (no 999 bound-variable limit)', () async {
      final repo = RecipeRepository(db);
      await db.db.transaction((tx) async {
        for (var i = 0; i < 1200; i++) {
          final id = await tx.insert('recipes', {...Recipe(name: 'R$i', servings: 2, createdAtMillis: i).toMap(), 'owner': repo.owner});
          await tx.insert('recipe_ingredients', RecipeIngredient(name: 'I$i', calories: i).toMap(id, 0));
        }
      });
      final all = await repo.all().first;
      expect(all.length, 1200);
      expect(all.every((r) => r.ingredients.length == 1 && r.ingredients.single.name == 'I${r.recipe.name.substring(1)}'), isTrue);
      final one = await repo.get(all.last.recipe.id);
      expect(one!.ingredients.single.calories, int.parse(one.recipe.name.substring(1)));
    });

    test('ten simultaneous fast starts create exactly one active fast', () async {
      final repo = FastRepository(db);
      final ids = await Future.wait([
        for (var i = 0; i < 10; i++) repo.startIfIdle(FastSession(startMillis: i, targetHours: 16, presetLabel: '16:8')),
      ]);
      expect(ids.whereType<int>().length, 1);
      final rows = await db.db.query('fasts', where: 'endMillis IS NULL');
      expect(rows.length, 1);
    });

    test('edit, delete + undo, copy meal', () async {
      final repo = FoodRepository(db);
      final id = await repo.add(food('Toast', 250, 20000, meal: MealType.breakfast, photo: '/tmp/x.jpg'));
      await repo.add(food('Coffee', 5, 20000, meal: MealType.breakfast, t: 1));
      final e = (await repo.byId(id))!;
      expect(await repo.update(e.copyWith(calories: 300, name: 'Buttered toast', mealType: MealType.snack)), isTrue);
      final edited = (await repo.byId(id))!;
      expect((edited.name, edited.calories, edited.mealType, edited.photoPath), ('Buttered toast', 300, MealType.snack, '/tmp/x.jpg'));
      expect(await repo.update(food('ghost', 1, 1).copyWith(id: 999999)), isFalse);

      await repo.delete(edited);
      expect(await repo.byId(id), isNull);
      expect(await repo.photoInUse('/tmp/x.jpg'), isFalse);
      await repo.restore(edited);
      expect((await repo.byId(id))!.calories, 300);
      expect(await repo.photoPaths(), {'/tmp/x.jpg'});

      expect(await repo.copyMeal(20000, 20001, MealType.breakfast, nowMillis: 5), 1); // Coffee only now
      expect(await repo.copyMeal(20000, 20001, MealType.dinner), 0);
      final copied = await repo.forDay(20001);
      expect(copied.single.name, 'Coffee');
      expect(copied.single.id, isNot(anyOf(id, 0)));
    });

    test('rapid writes: the live query settles on the newest data', () async {
      final repo = FoodRepository(db);
      final seen = <int>[];
      final sub = repo.entriesForDay(20000).listen((l) => seen.add(l.length));
      await Future.wait([for (var i = 0; i < 50; i++) repo.add(food('F$i', 10, 20000, t: i))]);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await sub.cancel();
      expect(seen.last, 50);
      for (var i = 1; i < seen.length; i++) {
        expect(seen[i], greaterThanOrEqualTo(seen[i - 1]), reason: 'stale result emitted after a newer one: $seen');
      }
    });

    test('orphan photo sweep keeps referenced and recent files', () async {
      final dir = await Directory.systemTemp.createTemp('kcalora_photos');
      addTearDown(() => dir.delete(recursive: true));
      final now = DateTime.now();
      File mk(String n, Duration age) {
        final f = File('${dir.path}/$n')..writeAsBytesSync([1, 2, 3]);
        f.setLastModifiedSync(now.subtract(age));
        return f;
      }

      final used = mk('used.jpg', const Duration(days: 3));
      final orphan = mk('orphan.jpg', const Duration(days: 3));
      final fresh = mk('fresh.jpg', const Duration(minutes: 5));
      final repo = FoodRepository(db);
      await repo.add(food('Toast', 250, 20000, photo: used.path));
      expect(await sweepOrphanPhotos(repo, dir: dir, now: now), 1);
      expect(used.existsSync(), isTrue);
      expect(orphan.existsSync(), isFalse);
      expect(fresh.existsSync(), isTrue);
    });
  });
}
