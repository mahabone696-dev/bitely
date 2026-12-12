// Per-account data isolation, the v1 → v2 migration, profile swapping, secret storage and Pro entitlement.
import 'dart:io';

import 'package:bitely/data/database.dart';
import 'package:bitely/data/models.dart';
import 'package:bitely/data/profile_vault.dart';
import 'package:bitely/data/secrets.dart';
import 'package:bitely/data/settings.dart';
import 'package:bitely/services/billing.dart';
import 'package:bitely/services/companion.dart';
import 'package:bitely/services/insights.dart';
import 'package:bitely/services/skills.dart';
import 'package:bitely/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

FoodEntry food(String name, int kcal, int day) => FoodEntry(
    name: name,
    servingDescription: '1 serving',
    calories: kcal,
    proteinG: 1,
    carbsG: 1,
    fatG: 1,
    mealType: MealType.lunch,
    epochDay: day,
    createdAtMillis: 1,
    source: EntrySource.manual);

UserAccount account(int id, String name) =>
    UserAccount(id: id, name: name, email: '$name@example.com', passwordHash: 'x', salt: 'y', iterations: 1, createdAtMillis: 1);

void main() {
  sqfliteFfiInit();

  group('database: rows are scoped by owner', () {
    late AppDatabase db;
    setUp(() async => db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath));
    tearDown(() => db.close());

    test('two accounts never see each other', () async {
      final a = FoodRepository(db, owner: 1), b = FoodRepository(db, owner: 2);
      final id = await a.add(food('Alice toast', 200, 100));
      await b.add(food('Bob rice', 300, 100));
      expect((await a.forDay(100)).map((e) => e.name), ['Alice toast']);
      expect((await b.forDay(100)).map((e) => e.name), ['Bob rice']);
      expect(await b.byId(id), isNull, reason: 'ids are global; ownership still applies');
      await b.delete((await a.byId(id))!);
      expect(await a.byId(id), isNotNull, reason: "Bob can't delete Alice's entry");
      expect(await b.update(food('hacked', 1, 100).copyWith(id: id)), isFalse);

      final fa = FastRepository(db, owner: 1), fb = FastRepository(db, owner: 2);
      expect(await fa.startIfIdle(const FastSession(startMillis: 1, targetHours: 16, presetLabel: '16:8')), isNotNull);
      expect(await fb.startIfIdle(const FastSession(startMillis: 1, targetHours: 16, presetLabel: '16:8')), isNotNull,
          reason: "Alice's running fast doesn't block Bob's");

      final ra = RecipeRepository(db, owner: 1), rb = RecipeRepository(db, owner: 2);
      final rid = await ra.save(const Recipe(name: 'Soup', servings: 2, createdAtMillis: 1), const [RecipeIngredient(name: 'Leek', calories: 50)]);
      expect(await rb.count(), 0);
      expect(await rb.get(rid), isNull);
      await expectLater(rb.save(Recipe(id: rid, name: 'Stolen', servings: 1, createdAtMillis: 1), const []), throwsStateError);
      expect((await ra.get(rid))!.ingredients.single.name, 'Leek');
    });

    test('hasData, reassignOwner (guest → new account), deleteOwnerData', () async {
      expect(await db.hasData(AppDatabase.guestOwner), isFalse);
      await FoodRepository(db).add(food('Guest oats', 300, 100));
      await WaterRepository(db).insert(const WaterLog(epochDay: 100, amountMl: 250, createdAtMillis: 1));
      expect(await db.hasData(AppDatabase.guestOwner), isTrue);
      await db.reassignOwner(AppDatabase.guestOwner, 7);
      expect(await db.hasData(AppDatabase.guestOwner), isFalse);
      expect((await FoodRepository(db, owner: 7).forDay(100)).single.name, 'Guest oats');
      await db.deleteOwnerData(7);
      expect(await db.hasData(7), isFalse);
    });
  });

  test('upgrade from schema v1 keeps the data and gives it to the signed-in account', () async {
    final dir = await Directory.systemTemp.createTemp('kcalora_mig');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/bitely.db';
    final v1 = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
            version: 1,
            onCreate: (d, _) async {
              for (final s in AppDatabase.schema) {
                await d.execute(s);
              }
            }));
    await v1.insert('food_entries', food('Old toast', 250, 100).toMap());
    await v1.insert('weights', const WeightEntry(epochDay: 100, weightKg: 70, createdAtMillis: 1).toMap());
    await v1.close();

    final db = await AppDatabase.open(factory: databaseFactoryFfi, path: path, legacyOwner: 3);
    addTearDown(db.close);
    expect((await FoodRepository(db, owner: 3).forDay(100)).single.name, 'Old toast');
    expect((await WeightRepository(db, owner: 3).list()).single.weightKg, 70);
    expect(await FoodRepository(db, owner: 4).forDay(100), isEmpty);
    expect(await db.db.getVersion(), AppDatabase.version);
  });

  test('ProfileVault swaps the person-specific keys only', () async {
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance();
    await const UserSettings(calorieGoal: 1500, heightCm: 165.5, goalsConfigured: true, sex: 'female', aiBaseUrl: 'https://x.example/v1')
        .save(p);
    await p.setString('companion_v1', '{"x":1}');
    final v = ProfileVault(p);
    await v.switchOwner(1, 2);
    expect(p.getInt('calorieGoal'), isNull);
    expect(p.getBool('goalsConfigured'), isNull);
    expect(p.getString('companion_v1'), isNull);
    expect(p.getString('aiBaseUrl'), 'https://x.example/v1', reason: 'device settings stay');
    await p.setInt('calorieGoal', 2600);
    await v.switchOwner(2, 1);
    expect(p.getInt('calorieGoal'), 1500);
    expect(p.getDouble('heightCm'), 165.5);
    expect(p.getString('sex'), 'female');
    expect(p.getString('companion_v1'), '{"x":1}');
    await v.switchOwner(1, 2);
    expect(p.getInt('calorieGoal'), 2600);
  });

  group('SettingsController sessions', () {
    late AppDatabase db;
    late ProviderContainer c;
    late SharedPreferences prefs;
    late MemorySecretStore secrets;
    setUp(() async {
      db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      secrets = MemorySecretStore();
      c = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
        secretStoreProvider.overrideWithValue(secrets),
      ]);
    });
    tearDown(() async {
      c.dispose();
      await db.close();
    });

    test('guest → new account keeps the log; other accounts start empty; signing back in restores', () async {
      final ctl = c.read(settingsProvider.notifier);
      await ctl.continueAsGuest();
      await ctl.update((s) => s.copyWith(goalsConfigured: true, calorieGoal: 1800));
      await c.read(foodRepoProvider).add(food('Guest oats', 300, 100));
      await c.read(companionProvider.notifier).set(Companion.preset(CompanionSpecies.knight));

      await ctl.startSession(account(1, 'alice')); // brand-new account: claims the guest's data
      expect(c.read(ownerProvider), 1);
      expect((await c.read(foodRepoProvider).forDay(100)).single.name, 'Guest oats');
      expect(c.read(settingsProvider).calorieGoal, 1800);
      expect(c.read(companionProvider)?.species, CompanionSpecies.knight);

      await ctl.signOut();
      expect(c.read(ownerProvider), AppDatabase.noOwner);
      await ctl.startSession(account(2, 'bob'));
      expect(await c.read(foodRepoProvider).forDay(100), isEmpty);
      expect(c.read(settingsProvider).goalsConfigured, isFalse, reason: 'Bob gets the goal wizard');
      expect(c.read(companionProvider), isNull);
      await ctl.update((s) => s.copyWith(goalsConfigured: true, calorieGoal: 2700));

      await ctl.signOut();
      await ctl.startSession(account(1, 'alice'));
      expect((await c.read(foodRepoProvider).forDay(100)).single.name, 'Guest oats');
      expect(c.read(settingsProvider).calorieGoal, 1800);
      expect(c.read(companionProvider)?.species, CompanionSpecies.knight);
    });

    test('deleteAccount removes the data and signs out', () async {
      final ctl = c.read(settingsProvider.notifier);
      await ctl.startSession(account(5, 'carol'));
      await c.read(foodRepoProvider).add(food('Carol salad', 200, 100));
      await ctl.deleteAccount();
      expect(c.read(settingsProvider).signedIn, isFalse);
      expect(await db.hasData(5), isFalse);
      expect(ProfileVault(prefs).hasProfile(5), isFalse);
    });

    test('API keys go to the secret store, never to SharedPreferences', () async {
      final ctl = c.read(settingsProvider.notifier);
      await ctl.update((s) => s.copyWith(aiApiKey: 'sk-test-123', aiImageApiKey: 'img-456'));
      expect(prefs.getString('aiApiKey'), isNull);
      expect(prefs.getString('aiImageApiKey'), isNull);
      expect(secrets.values, {'aiApiKey': 'sk-test-123', 'aiImageApiKey': 'img-456'});
      await ctl.update((s) => s.copyWith(aiApiKey: ''));
      expect(secrets.values.containsKey('aiApiKey'), isFalse);
    });
  });

  test('keys left in SharedPreferences by older builds are migrated once', () async {
    SharedPreferences.setMockInitialValues({'aiApiKey': 'legacy-key'});
    final prefs = await SharedPreferences.getInstance();
    final secrets = MemorySecretStore();
    final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs), secretStoreProvider.overrideWithValue(secrets)]);
    addTearDown(c.dispose);
    expect(c.read(settingsProvider).aiApiKey, 'legacy-key');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(secrets.values['aiApiKey'], 'legacy-key');
    expect(prefs.getString('aiApiKey'), isNull);
  });

  test('keys from the secret store are loaded at start-up', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [
      prefsProvider.overrideWithValue(prefs),
      initialSecretsProvider.overrideWithValue(const {'aiApiKey': 'from-keystore'}),
    ]);
    addTearDown(c.dispose);
    expect(c.read(settingsProvider).aiApiKey, 'from-keystore');
  });

  group('Pro entitlement', () {
    test('store confirmations expire after the grace period; mock never does', () {
      const now = 1000000;
      expect(const UserSettings(isPro: true).proActiveAt(now), isTrue);
      expect(const UserSettings(isPro: true, proValidUntilMillis: now + 1).proActiveAt(now), isTrue);
      expect(const UserSettings(isPro: true, proValidUntilMillis: now).proActiveAt(now), isFalse);
      expect(const UserSettings(proValidUntilMillis: now + 1).proActiveAt(now), isFalse);
    });
    test('debug/test builds use the simulator', () {
      expect(useStoreBilling, isFalse);
    });
    test('isProProvider honours expiry', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await const UserSettings(isPro: true, proValidUntilMillis: 1).save(prefs);
      final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
      addTearDown(c.dispose);
      expect(c.read(isProProvider), isFalse);
      expect(c.read(activeSkillProvider), isNull);
    });
  });

  group('consistency fixes', () {
    test('Insights counts days on target against the per-day (skill) target', () {
      final d = InsightsData.build(
        range: 7,
        today: 107,
        totals: const [DayTotals(107, 2500, 0, 0, 0, 1), DayTotals(106, 2500, 0, 0, 0, 1)],
        settings: const UserSettings(calorieGoal: 2000),
        weights: const [],
        fasts: const [],
        water: const [],
        goalFor: (day) => day == 107 ? 2600 : 2000,
      );
      expect(d.daysOnTarget, 1);
    });
    test('skill streak is not capped at 180 days', () {
      const today = 5000;
      final by = {for (var d = today - 399; d <= today; d++) d: 1500};
      expect(skillStreak(byDay: by, goalFor: (_) => 2000, today: today).streak, 400);
      expect(computeStreak(by, 2000, today), 400);
    });
  });
}
