import 'dart:convert';

import 'package:bitely/data/database.dart';
import 'package:bitely/data/models.dart';
import 'package:bitely/services/auth.dart';
import 'package:bitely/services/barcode.dart';
import 'package:bitely/services/csv_export.dart';
import 'package:bitely/services/food_ai.dart';
import 'package:bitely/services/goal_calculator.dart';
import 'package:bitely/services/insights.dart';
import 'package:bitely/services/recipe_import.dart';
import 'package:bitely/core/router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

String hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  sqfliteFfiInit();

  group('GoalCalculator (Mifflin-St Jeor)', () {
    test('matches the native app for the reference profile', () {
      final g = GoalCalculator.compute(const BodyProfile(
          male: false,
          age: 32,
          heightCm: 165,
          weightKg: 68,
          goalWeightKg: 62,
          activity: ActivityLevel.light,
          direction: GoalDirection.lose,
          rateKgPerWeek: 0.5));
      expect(g.calories, 1360);
      expect(g.proteinG, 136);
      expect(g.fatG, 41);
      expect(g.carbsG, 112);
      expect(g.weeksToGoal, 12);
    });
    test('BMR formula', () {
      expect(GoalCalculator.bmr(true, 80, 180, 30), closeTo(10 * 80 + 6.25 * 180 - 5 * 30 + 5, 1e-9));
    });
  });

  group('PasswordHasher', () {
    test('PBKDF2-HMAC-SHA256 RFC 7914 vector', () {
      expect(hex(PasswordHasher.pbkdf2(utf8.encode('passwd'), utf8.encode('salt'), 1, 64)),
          '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc49ca9cccf179b645991664b39d77ef317c71b845b1e30bd509112041d3a19783');
    });
    test('hash + verify round trip (salted, not plaintext)', () async {
      final salt = PasswordHasher.newSalt();
      final h = await PasswordHasher.hash('s3cret-pass', salt, 1000);
      expect(h.contains('s3cret'), isFalse);
      expect(await PasswordHasher.verify('s3cret-pass', base64.encode(salt), h, 1000), isTrue);
      expect(await PasswordHasher.verify('wrong-pass', base64.encode(salt), h, 1000), isFalse);
    });
  });

  group('Auth + repos on sqflite (ffi, in memory)', () {
    late AppDatabase db;
    setUp(() async => db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath));
    tearDown(() => db.close());

    test('sign up, duplicate, sign in', () async {
      UserAccount? session;
      final auth = AuthService(UserRepository(db), (u) async => session = u, iterations: 1000);
      expect(await auth.signUp('Eve', 'Eve@Example.com', 'password123'), isA<AuthSuccess>());
      expect(session!.email, 'eve@example.com');
      expect(session!.passwordHash, isNot(contains('password123')));
      expect(await auth.signUp('Eve', 'eve@example.com', 'password123'), isA<AuthError>());
      expect(await auth.signIn('eve@example.com', 'nope-nope-nope'), isA<AuthError>());
      expect(await auth.signIn('EVE@example.com', 'password123'), isA<AuthSuccess>());
    });

    test('food log persists and exports CSV', () async {
      final repo = FoodRepository(db);
      final day = todayEpochDay();
      await repo.add(FoodEntry(
          name: 'Toast, "buttered"',
          servingDescription: '2 slices',
          calories: 250,
          proteinG: 6,
          carbsG: 30,
          fatG: 11,
          mealType: MealType.breakfast,
          epochDay: day,
          createdAtMillis: 1,
          source: EntrySource.photoAi));
      final rows = await repo.forDay(day);
      expect(rows.single.calories, 250);
      final csv = buildFoodCsv(rows).trim().split('\n');
      expect(csv.first, csvHeader);
      expect(csv[1], contains('"Toast, ""buttered"""'));
      expect(csv[1], endsWith('PHOTO_AI'));
    });
  });

  group('Food AI', () {
    test('mock is deterministic and badged', () {
      const fp = ImageFingerprint(123456, 120, 90, 60);
      final a = MockFoodEstimator().estimateFor(fp), b = MockFoodEstimator().estimateFor(fp);
      expect(a.dishName, b.dishName);
      expect(a.calories, b.calories);
      expect(a.isMock, isTrue);
    });
    test('parser handles fenced JSON', () {
      final e = EstimateParser.parse('Sure!\n```json\n{"dish_name":"Ramen","portion":"1 bowl","calories":540.4,'
          '"protein_g":22,"carbs_g":"70","fat_g":18,"confidence":1.4}\n```');
      expect(e.dishName, 'Ramen');
      expect(e.calories, 540);
      expect(e.carbsG, 70);
      expect(e.confidence, 1.0);
      expect(e.isMock, isFalse);
    });
    test('chat completion content', () {
      expect(EstimateParser.contentFromChatCompletion('{"choices":[{"message":{"content":"hi"}}]}'), 'hi');
    });
  });

  test('Open Food Facts parse (per 100 g)', () {
    final p = BarcodeLookup.parse('123', jsonEncode({
      'status': 1,
      'product': {
        'product_name': 'Oat Drink',
        'brands': 'Oatly, X',
        'nutriments': {'energy-kcal_100g': 46, 'proteins_100g': 1, 'carbohydrates_100g': 6.66, 'fat_100g': 1.5}
      }
    }));
    expect(p.name, 'Oatly Oat Drink');
    expect(p.serving, '100 g');
    expect(p.carbsG, 6.7);
    expect(() => BarcodeLookup.parse('1', '{"status":0}'), throwsA(isA<BarcodeException>()));
  });

  test('JSON-LD recipe import', () {
    const html = '''<html><head><script type="application/ld+json">
      {"@context":"https://schema.org","@graph":[{"@type":"WebPage"},{"@type":["Recipe"],"name":"Chili &amp; Rice",
      "recipeYield":["4 servings"],"recipeIngredient":["1 can beans","200 g beef"],
      "nutrition":{"calories":"450 kcal","proteinContent":"30 g","carbohydrateContent":"40g","fatContent":"15 g"}}]}
      </script></head></html>''';
    final r = RecipeJsonLd.parse(html, 'https://example.com/chili')!;
    expect(r.name, 'Chili & Rice');
    expect(r.servings, 4);
    expect(r.ingredients, hasLength(2));
    expect(r.caloriesPerServing, 450);
    expect(r.proteinPerServing, 30);
    expect(RecipeJsonLd.parse('<html></html>', 'u'), isNull);
  });

  test('streak counts consecutive on-target days', () {
    const today = 20000;
    final by = {today: 1800, today - 1: 1900, today - 2: 2500, today - 3: 1500};
    expect(computeStreak(by, 2000, today), 2);
  });

  test('onboarding gate', () {
    ({bool onboardingSeen, bool signedIn, bool goalsConfigured, bool isGuest}) s(bool o, bool si, bool g, [bool guest = false]) =>
        (onboardingSeen: o, signedIn: si, goalsConfigured: g, isGuest: guest);
    expect(gateRedirect(s(false, false, false), '/today'), '/welcome');
    expect(gateRedirect(s(true, false, false), '/today'), '/auth?mode=signin');
    expect(gateRedirect(s(true, true, false), '/today'), '/goals');
    expect(gateRedirect(s(true, true, true), '/today'), isNull);
    expect(gateRedirect(s(true, true, true), '/auth'), '/today');
    expect(gateRedirect(s(true, true, true, true), '/auth'), isNull);
  });
}
