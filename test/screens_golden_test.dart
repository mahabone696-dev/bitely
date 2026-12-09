// Renders real screens (real widgets, real sqflite DB via ffi, seeded sample data) to PNGs.
// Regenerate:  flutter test --update-goldens test/screens_golden_test.dart   → docs/screens/*.png
@Tags(['golden'])
library;

import 'dart:io';

import 'package:bitely/app.dart';
import 'package:bitely/core/router.dart';
import 'package:bitely/data/database.dart';
import 'package:bitely/data/models.dart';
import 'package:bitely/data/settings.dart';
import 'package:bitely/services/companion.dart';
import 'package:bitely/state/providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _loadFonts() async {
  Future<ByteData> f(String path) async => ByteData.view((await File(path).readAsBytes()).buffer);
  for (final (family, files) in [
    ('Fredoka', ['fredoka_500', 'fredoka_600', 'fredoka_700']),
    ('Nunito', ['nunito_400', 'nunito_500', 'nunito_600', 'nunito_700', 'nunito_800']),
    ('BitelySymbols', ['symbols_fallback', 'symbols_fallback_bold']),
  ]) {
    final l = FontLoader(family);
    for (final f0 in files) {
      l.addFont(f('assets/fonts/$f0.ttf'));
    }
    await l.load();
  }
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/home/box/flutter';
  final icons = FontLoader('MaterialIcons')..addFont(f('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

Future<void> _seed(AppDatabase db, int today) async {
  final food = FoodRepository(db);
  final now = DateTime.now().millisecondsSinceEpoch;
  FoodEntry e(String n, String s, int k, double p, double c, double f, MealType m, int d, EntrySource src) => FoodEntry(
      name: n, servingDescription: s, calories: k, proteinG: p, carbsG: c, fatG: f, mealType: m, epochDay: d, createdAtMillis: now, source: src);
  await food.addAll([
    e('Oatmeal with banana', '1 bowl', 310, 9, 58, 5, MealType.breakfast, today, EntrySource.manual),
    e('Greek yogurt with honey', '1 cup (200 g)', 220, 18, 24, 6, MealType.breakfast, today, EntrySource.barcode),
    e('Grilled chicken with rice', '1 plate (380 g)', 610, 45, 70, 14, MealType.lunch, today, EntrySource.photoAi),
    for (var i = 1; i < 30; i++)
      e('Sample day', '1 day', 1500 + (i * 137) % 700, 90 + (i * 7) % 40, 160, 50, MealType.dinner, today - i, EntrySource.manual),
  ]);
  final water = WaterRepository(db);
  for (var i = 0; i < 5; i++) {
    await water.insert(WaterLog(epochDay: today, amountMl: 250, createdAtMillis: now));
  }
  final weight = WeightRepository(db);
  for (var i = 0; i < 6; i++) {
    await weight.insert(WeightEntry(epochDay: today - 25 + i * 5, weightKg: 68 - i * 0.4, createdAtMillis: now));
  }
  await FastRepository(db).insert(FastSession(
      startMillis: now - 20 * 3600000, endMillis: now - 4 * 3600000, targetHours: 16, presetLabel: '16:8'));
  await FastRepository(db).insert(FastSession(startMillis: now - 9 * 3600000, targetHours: 16, presetLabel: '16:8'));
  final recipes = RecipeRepository(db);
  await recipes.save(Recipe(name: 'Chicken burrito bowl', servings: 4, createdAtMillis: now), const [
    RecipeIngredient(name: 'Chicken breast', quantity: '500 g', calories: 825, proteinG: 155, carbsG: 0, fatG: 18),
    RecipeIngredient(name: 'Brown rice', quantity: '300 g dry', calories: 1080, proteinG: 23, carbsG: 228, fatG: 8),
    RecipeIngredient(name: 'Black beans', quantity: '1 can', calories: 340, proteinG: 22, carbsG: 60, fatG: 1),
  ]);
  await recipes.save(Recipe(name: 'Overnight oats', servings: 2, createdAtMillis: now), const [
    RecipeIngredient(name: 'Rolled oats', quantity: '100 g', calories: 380, proteinG: 13, carbsG: 66, fatG: 7),
    RecipeIngredient(name: 'Milk', quantity: '300 ml', calories: 190, proteinG: 10, carbsG: 15, fatG: 10),
  ]);
  await MealPlanRepository(db).insert(MealPlanItem(
      epochDay: today, mealType: MealType.dinner, name: 'Chicken burrito bowl', servingDescription: '1 serving',
      calories: 561, proteinG: 50, carbsG: 72, fatG: 7, createdAtMillis: now));
}

UserSettings _user({bool pro = false}) => UserSettings(
      onboardingSeen: true,
      userId: 1,
      userName: 'Eve',
      userEmail: 'eve@example.com',
      goalsConfigured: true,
      sex: 'female',
      birthYear: DateTime.now().year - 32,
      heightCm: 165,
      weightKg: 68,
      weightGoalKg: 62,
      activity: 1,
      direction: 'lose',
      rateKgPerWeek: 0.5,
      calorieGoal: 1360,
      proteinGoalG: 136,
      carbsGoalG: 112,
      fatGoalG: 41,
      isPro: pro,
      proPlan: pro ? 'bitely_pro_annual' : '',
      trialEndsMillis: pro ? DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch : 0,
    );

/// The fasting screens show a live elapsed timer, so allow a tiny pixel drift (<0.5%).
class _TolerantComparator extends LocalFileComparator {
  _TolerantComparator(super.testFile);
  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(imageBytes, await getGoldenBytes(golden));
    if (result.passed || result.diffPercent < 0.005) return true;
    final error = await generateFailureOutput(result, golden, basedir);
    throw FlutterError(error);
  }
}

void main() {
  sqfliteFfiInit();
  setUpAll(_loadFonts);
  setUpAll(() {
    final current = goldenFileComparator;
    if (current is LocalFileComparator) {
      goldenFileComparator = _TolerantComparator(Uri.file('${current.basedir.toFilePath()}screens_golden_test.dart'));
    }
  });

  Future<void> shot(WidgetTester t, String name, String location,
      {UserSettings? settings, ThemeMode mode = ThemeMode.light, bool seed = true, Companion? companion, bool celebrate = false, double height = 2340}) async {
    t.view.physicalSize = Size(1080, height);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    late AppDatabase db;
    SharedPreferences.setMockInitialValues({});
    late SharedPreferences prefs;
    await t.runAsync(() async {
      db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      if (seed) await _seed(db, todayEpochDay());
      if (celebrate) {
        final now = DateTime.now().millisecondsSinceEpoch;
        await FoodRepository(db).add(FoodEntry(
            name: 'Apple & peanut butter', servingDescription: '1 apple, 1 tbsp', calories: 200, proteinG: 5, carbsG: 22, fatG: 8,
            mealType: MealType.snack, epochDay: todayEpochDay(), createdAtMillis: now, source: EntrySource.manual));
        for (var i = 0; i < 5; i++) {
          await WaterRepository(db).insert(WaterLog(epochDay: todayEpochDay(), amountMl: 250, createdAtMillis: now));
        }
      }
      prefs = await SharedPreferences.getInstance();
      await (settings ?? const UserSettings()).save(prefs);
      if (companion != null) await CompanionStore(prefs).save(companion);
    });
    await t.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
        routerProvider.overrideWith((ref) => buildRouter(ref, initialLocation: location)),
      ],
      child: BitelyApp(themeMode: mode),
    ));
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
      await t.pump(const Duration(milliseconds: 400));
      // Decode the painted backgrounds and companion art for real (asset images load asynchronously).
      await t.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await t.pump();
    }
    await expectLater(find.byType(BitelyApp), matchesGoldenFile('../docs/screens/$name.png'));
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
  }

  final u = _user();
  testWidgets('welcome', (t) => shot(t, '01-welcome', '/welcome', seed: false));
  testWidgets('signup', (t) => shot(t, '02-signup', '/auth?mode=signup',
      settings: const UserSettings(onboardingSeen: true), seed: false));
  testWidgets('goal wizard', (t) => shot(t, '03-goal-wizard', '/goals',
      settings: const UserSettings(onboardingSeen: true, isGuest: true), seed: false));
  testWidgets('paywall', (t) => shot(t, '04-paywall', '/paywall?from=onboarding', settings: u));
  testWidgets('today', (t) => shot(t, '05-today', '/today', settings: u));
  testWidgets('today dark', (t) => shot(t, '06-today-dark', '/today', settings: u, mode: ThemeMode.dark));
  testWidgets('log food', (t) => shot(t, '07-log-food', '/log?day=${todayEpochDay()}', settings: u));
  testWidgets('insights free', (t) => shot(t, '08-insights', '/insights', settings: u));
  testWidgets('insights pro', (t) => shot(t, '09-insights-pro', '/insights', settings: _user(pro: true)));
  testWidgets('more', (t) => shot(t, '10-more', '/more', settings: u));
  testWidgets('fasting', (t) => shot(t, '11-fasting', '/more/fasting', settings: u));
  testWidgets('water', (t) => shot(t, '12-water', '/more/water', settings: u));
  testWidgets('weight', (t) => shot(t, '13-weight', '/more/weight', settings: u));
  testWidgets('recipes', (t) => shot(t, '14-recipes', '/more/recipes', settings: u));
  testWidgets('recipe detail', (t) => shot(t, '15-recipe-detail', '/more/recipes/1', settings: u));
  testWidgets('meal plan', (t) => shot(t, '16-meal-plan', '/more/plan', settings: u));
  testWidgets('history', (t) => shot(t, '17-history', '/more/history', settings: u));
  testWidgets('settings', (t) => shot(t, '18-settings', '/more/settings', settings: u));
  testWidgets('settings pro', (t) => shot(t, '19-settings-pro', '/more/settings', settings: _user(pro: true)));
  // Companion (Pro).
  final buddy = Companion.preset(CompanionSpecies.knight);
  final pro = _user(pro: true);
  testWidgets('companion teaser', (t) => shot(t, '25-companion-free', '/more/companion', settings: u));
  testWidgets('companion screen', (t) => shot(t, '26-companion-create', '/more/companion', settings: pro, companion: buddy));
  testWidgets('companion picker full', (t) => shot(t, '26b-companion-picker-full', '/more/companion', settings: pro, companion: buddy, height: 6200));
  testWidgets('today companion', (t) => shot(t, '27-today-companion', '/today', settings: pro, companion: buddy));
  testWidgets('today celebrate', (t) => shot(t, '28-today-celebrate', '/today', settings: pro, companion: buddy, celebrate: true));
  testWidgets('today ranger night', (t) => shot(t, '30-today-ranger-night', '/today',
      settings: pro, companion: Companion.preset(CompanionSpecies.ranger), mode: ThemeMode.dark));
  testWidgets('insights healer', (t) => shot(t, '31-insights-healer', '/insights', settings: pro, companion: Companion.preset(CompanionSpecies.healer)));
  testWidgets('today demon', (t) => shot(t, '33-today-demon-night', '/today', settings: pro, companion: Companion.preset(CompanionSpecies.demon), mode: ThemeMode.dark));
  testWidgets('today goddess celebrate', (t) => shot(t, '34-today-goddess-celebrate', '/today',
      settings: pro, companion: Companion.preset(CompanionSpecies.goddess), celebrate: true));
  testWidgets('today spirit', (t) => shot(t, '32-today-glim', '/today', settings: pro, companion: Companion.preset(CompanionSpecies.glim)));
  testWidgets('companion night', (t) => shot(t, '29-companion-night', '/more/companion', settings: pro, mode: ThemeMode.dark,
      companion: Companion.preset(CompanionSpecies.mage)));
  // Night / starlight variants.
  const night = ThemeMode.dark;
  testWidgets('insights night', (t) => shot(t, '20-insights-night', '/insights', settings: _user(pro: true), mode: night));
  testWidgets('fasting night', (t) => shot(t, '21-fasting-night', '/more/fasting', settings: u, mode: night));
  testWidgets('more night', (t) => shot(t, '22-more-night', '/more', settings: u, mode: night));
  testWidgets('log night', (t) => shot(t, '23-log-food-night', '/log?day=${todayEpochDay()}', settings: u, mode: night));
  testWidgets('settings night', (t) => shot(t, '24-settings-night', '/more/settings', settings: u, mode: night));
}
