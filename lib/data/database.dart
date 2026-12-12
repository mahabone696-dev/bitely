import 'dart:async';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// SQLite database (schema mirrors the native app's Room v3) plus a tiny change-notification
/// layer so repositories can expose live `Stream`s, like Room's Flow queries.
class AppDatabase {
  AppDatabase._(this.db);
  final Database db;
  final _changes = StreamController<Set<String>>.broadcast();

  static const version = 1;

  static Future<AppDatabase> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? databaseFactory;
    final location = path ?? p.join(await f.getDatabasesPath(), 'bitely.db');
    final db = await f.openDatabase(location,
        options: OpenDatabaseOptions(
          version: version,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, v) async {
            final b = db.batch();
            for (final s in schema) {
              b.execute(s);
            }
            await b.commit(noResult: true);
          },
        ));
    return AppDatabase._(db);
  }

  static const schema = [
    '''CREATE TABLE food_entries (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, servingDescription TEXT NOT NULL,
       calories INTEGER NOT NULL, proteinG REAL NOT NULL, carbsG REAL NOT NULL, fatG REAL NOT NULL, mealType TEXT NOT NULL,
       epochDay INTEGER NOT NULL, createdAtMillis INTEGER NOT NULL, source TEXT NOT NULL, barcode TEXT, photoPath TEXT)''',
    'CREATE INDEX idx_food_day ON food_entries(epochDay)',
    '''CREATE TABLE fasts (id INTEGER PRIMARY KEY AUTOINCREMENT, startMillis INTEGER NOT NULL, endMillis INTEGER,
       targetHours INTEGER NOT NULL, presetLabel TEXT NOT NULL)''',
    '''CREATE TABLE water_logs (id INTEGER PRIMARY KEY AUTOINCREMENT, epochDay INTEGER NOT NULL, amountMl INTEGER NOT NULL,
       createdAtMillis INTEGER NOT NULL)''',
    'CREATE INDEX idx_water_day ON water_logs(epochDay)',
    '''CREATE TABLE weights (id INTEGER PRIMARY KEY AUTOINCREMENT, epochDay INTEGER NOT NULL, weightKg REAL NOT NULL,
       createdAtMillis INTEGER NOT NULL)''',
    '''CREATE TABLE recipes (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, servings INTEGER NOT NULL,
       sourceUrl TEXT, notes TEXT, createdAtMillis INTEGER NOT NULL)''',
    '''CREATE TABLE recipe_ingredients (id INTEGER PRIMARY KEY AUTOINCREMENT,
       recipeId INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE, name TEXT NOT NULL, quantity TEXT NOT NULL,
       calories INTEGER NOT NULL, proteinG REAL NOT NULL, carbsG REAL NOT NULL, fatG REAL NOT NULL, position INTEGER NOT NULL)''',
    'CREATE INDEX idx_ing_recipe ON recipe_ingredients(recipeId)',
    '''CREATE TABLE meal_plan_items (id INTEGER PRIMARY KEY AUTOINCREMENT, epochDay INTEGER NOT NULL, mealType TEXT NOT NULL,
       recipeId INTEGER, name TEXT NOT NULL, servingDescription TEXT NOT NULL, calories INTEGER NOT NULL, proteinG REAL NOT NULL,
       carbsG REAL NOT NULL, fatG REAL NOT NULL, createdAtMillis INTEGER NOT NULL)''',
    'CREATE INDEX idx_plan_day ON meal_plan_items(epochDay)',
    '''CREATE TABLE user_accounts (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, email TEXT NOT NULL UNIQUE,
       passwordHash TEXT NOT NULL, salt TEXT NOT NULL, iterations INTEGER NOT NULL, createdAtMillis INTEGER NOT NULL)''',
  ];

  void notify(Set<String> tables) => _changes.add(tables);

  /// Emits [query] now and again every time one of [tables] changes.
  Stream<T> watch<T>(Set<String> tables, Future<T> Function() query) {
    late StreamController<T> c;
    StreamSubscription<Set<String>>? sub;
    // Queries can overlap when writes come in quick bursts (e.g. tapping +250 ml several times). Only the newest
    // query's result is emitted, so a slow older query can never overwrite fresher data on screen.
    var generation = 0;
    Future<void> run() async {
      final mine = ++generation;
      try {
        final v = await query();
        if (!c.isClosed && mine == generation) c.add(v);
      } catch (e, s) {
        if (!c.isClosed && mine == generation) c.addError(e, s);
      }
    }

    c = StreamController<T>(
      onListen: () {
        run();
        sub = _changes.stream.where((t) => t.any(tables.contains)).listen((_) => run());
      },
      onCancel: () => sub?.cancel(),
    );
    return c.stream;
  }

  Future<void> close() async {
    await _changes.close();
    await db.close();
  }
}

// ---------------------------------------------------------------- repositories

class FoodRepository {
  FoodRepository(this._d);
  final AppDatabase _d;
  static const _t = {'food_entries'};

  Stream<List<FoodEntry>> entriesForDay(int day) => _d.watch(_t, () => forDay(day));
  Future<List<FoodEntry>> forDay(int day) async => (await _d.db
          .query('food_entries', where: 'epochDay = ?', whereArgs: [day], orderBy: 'createdAtMillis ASC'))
      .map(FoodEntry.fromMap)
      .toList();

  Stream<List<FoodEntry>> recentEntries({int limit = 500}) => _d.watch(_t, () => recent(limit: limit));
  Future<List<FoodEntry>> recent({int limit = 500}) async =>
      (await _d.db.query('food_entries', orderBy: 'epochDay DESC, createdAtMillis DESC', limit: limit))
          .map(FoodEntry.fromMap)
          .toList();

  Future<List<FoodEntry>> all() async =>
      (await _d.db.query('food_entries', orderBy: 'epochDay ASC, createdAtMillis ASC')).map(FoodEntry.fromMap).toList();

  Stream<List<DayTotals>> dailyTotals() => _d.watch(_t, () async {
        final rows = await _d.db.rawQuery('''SELECT epochDay, SUM(calories) AS calories, SUM(proteinG) AS proteinG,
            SUM(carbsG) AS carbsG, SUM(fatG) AS fatG, COUNT(*) AS entryCount FROM food_entries
            GROUP BY epochDay ORDER BY epochDay DESC''');
        return rows.map(DayTotals.fromMap).toList();
      });

  /// Distinct recently logged foods, for quick re-adding.
  Stream<List<FoodEntry>> recentFoods({int limit = 12}) => _d.watch(_t, () async {
        final rows = await _d.db.rawQuery('''SELECT * FROM food_entries WHERE id IN (
            SELECT MAX(id) FROM food_entries GROUP BY LOWER(name)) ORDER BY createdAtMillis DESC LIMIT ?''', [limit]);
        return rows.map(FoodEntry.fromMap).toList();
      });

  Future<int> add(FoodEntry e) async {
    final id = await _d.db.insert('food_entries', e.toMap());
    _d.notify(_t);
    return id;
  }

  Future<void> addAll(List<FoodEntry> list) async {
    final b = _d.db.batch();
    for (final e in list) {
      b.insert('food_entries', e.toMap());
    }
    await b.commit(noResult: true);
    _d.notify(_t);
  }

  Future<FoodEntry?> byId(int id) async {
    final r = await _d.db.query('food_entries', where: 'id = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : FoodEntry.fromMap(r.first);
  }

  /// Saves edits to an existing entry (matched by id). Returns false if the entry no longer exists.
  Future<bool> update(FoodEntry e) async {
    if (e.id == 0) return false;
    final n = await _d.db.update('food_entries', e.toMap()..remove('id'), where: 'id = ?', whereArgs: [e.id]);
    _d.notify(_t);
    return n > 0;
  }

  Future<void> delete(FoodEntry e) async {
    await _d.db.delete('food_entries', where: 'id = ?', whereArgs: [e.id]);
    _d.notify(_t);
  }

  /// Puts a just-deleted entry back (Undo), keeping its id and photo.
  Future<void> restore(FoodEntry e) async {
    await _d.db.insert('food_entries', e.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    _d.notify(_t);
  }

  /// Whether any entry still points at [path] (photos can be shared after copying a meal).
  Future<bool> photoInUse(String path) async =>
      (Sqflite.firstIntValue(await _d.db.rawQuery('SELECT COUNT(*) FROM food_entries WHERE photoPath = ?', [path])) ?? 0) > 0;

  /// Every photo path still referenced by the log.
  Future<Set<String>> photoPaths() async => {
        for (final r in await _d.db.rawQuery('SELECT DISTINCT photoPath FROM food_entries WHERE photoPath IS NOT NULL'))
          r['photoPath'] as String
      };

  /// Copies every [meal] entry from [fromDay] onto [toDay] (new ids, fresh timestamps). Returns how many were copied.
  Future<int> copyMeal(int fromDay, int toDay, MealType meal, {int? nowMillis}) async {
    final src = (await forDay(fromDay)).where((e) => e.mealType == meal).toList();
    if (src.isEmpty) return 0;
    final now = nowMillis ?? DateTime.now().millisecondsSinceEpoch;
    await addAll([for (final (i, e) in src.indexed) e.copyWith(id: 0, epochDay: toDay, createdAtMillis: now + i)]);
    return src.length;
  }
}

class FastRepository {
  FastRepository(this._d);
  final AppDatabase _d;
  static const _t = {'fasts'};

  Stream<FastSession?> active() => _d.watch(_t, () async {
        final r = await _d.db.query('fasts', where: 'endMillis IS NULL', orderBy: 'startMillis DESC', limit: 1);
        return r.isEmpty ? null : FastSession.fromMap(r.first);
      });

  Stream<List<FastSession>> completed({int limit = 100}) => _d.watch(_t, () async =>
      (await _d.db.query('fasts', where: 'endMillis IS NOT NULL', orderBy: 'startMillis DESC', limit: limit))
          .map(FastSession.fromMap)
          .toList());

  Future<int> insert(FastSession f) async {
    final id = await _d.db.insert('fasts', f.toMap());
    _d.notify(_t);
    return id;
  }

  /// Starts [f] only if no fast is running, atomically, so a double tap (or two screens) can't create two
  /// overlapping "active" fasts. Returns the new id, or null when a fast was already running.
  Future<int?> startIfIdle(FastSession f) async {
    final id = await _d.db.transaction<int?>((tx) async {
      final running = Sqflite.firstIntValue(await tx.rawQuery('SELECT COUNT(*) FROM fasts WHERE endMillis IS NULL')) ?? 0;
      if (running > 0) return null;
      return tx.insert('fasts', f.toMap());
    });
    if (id != null) _d.notify(_t);
    return id;
  }

  Future<void> end(FastSession f, int endMillis) async {
    await _d.db.update('fasts', {'endMillis': endMillis}, where: 'id = ?', whereArgs: [f.id]);
    _d.notify(_t);
  }

  Future<void> delete(FastSession f) async {
    await _d.db.delete('fasts', where: 'id = ?', whereArgs: [f.id]);
    _d.notify(_t);
  }
}

class WaterRepository {
  WaterRepository(this._d);
  final AppDatabase _d;
  static const _t = {'water_logs'};

  Stream<List<WaterLog>> forDay(int day) => _d.watch(_t, () async =>
      (await _d.db.query('water_logs', where: 'epochDay = ?', whereArgs: [day], orderBy: 'createdAtMillis DESC'))
          .map(WaterLog.fromMap)
          .toList());

  Stream<List<DayWater>> dailyTotals(int fromDay) => _d.watch(_t, () async {
        final rows = await _d.db.rawQuery(
            'SELECT epochDay, SUM(amountMl) AS totalMl FROM water_logs WHERE epochDay >= ? GROUP BY epochDay ORDER BY epochDay',
            [fromDay]);
        return rows.map((m) => DayWater(m['epochDay'] as int, (m['totalMl'] as num).toInt())).toList();
      });

  Future<void> insert(WaterLog w) async {
    await _d.db.insert('water_logs', w.toMap());
    _d.notify(_t);
  }

  Future<void> delete(WaterLog w) async {
    await _d.db.delete('water_logs', where: 'id = ?', whereArgs: [w.id]);
    _d.notify(_t);
  }
}

class WeightRepository {
  WeightRepository(this._d);
  final AppDatabase _d;
  static const _t = {'weights'};

  Stream<List<WeightEntry>> all() => _d.watch(_t, list);
  Future<List<WeightEntry>> list() async =>
      (await _d.db.query('weights', orderBy: 'epochDay ASC, createdAtMillis ASC')).map(WeightEntry.fromMap).toList();

  Future<void> insert(WeightEntry w) async {
    await _d.db.insert('weights', w.toMap());
    _d.notify(_t);
  }

  Future<void> delete(WeightEntry w) async {
    await _d.db.delete('weights', where: 'id = ?', whereArgs: [w.id]);
    _d.notify(_t);
  }
}

class RecipeRepository {
  RecipeRepository(this._d);
  final AppDatabase _d;
  static const _t = {'recipes', 'recipe_ingredients'};

  Future<List<RecipeWithIngredients>> _load({int? id}) async {
    final rs = id == null
        ? await _d.db.query('recipes', orderBy: 'createdAtMillis DESC')
        : await _d.db.query('recipes', where: 'id = ?', whereArgs: [id]);
    if (rs.isEmpty) return [];
    // Loading everything: one plain query (no IN list). A single recipe: IN with one id. This avoids SQLite's
    // bound-variable limit (999 on older Android builds), which a big recipe library would otherwise hit.
    final ings = id == null
        ? await _d.db.query('recipe_ingredients', orderBy: 'recipeId, position')
        : await _d.db.query('recipe_ingredients', where: 'recipeId = ?', whereArgs: [id], orderBy: 'position');
    final by = <int, List<RecipeIngredient>>{};
    for (final m in ings) {
      final i = RecipeIngredient.fromMap(m);
      by.putIfAbsent(i.recipeId, () => []).add(i);
    }
    return rs.map((m) {
      final r = Recipe.fromMap(m);
      return RecipeWithIngredients(r, by[r.id] ?? const []);
    }).toList();
  }

  Stream<List<RecipeWithIngredients>> all() => _d.watch(_t, () => _load());
  Stream<RecipeWithIngredients?> byId(int id) => _d.watch(_t, () => get(id));
  Future<RecipeWithIngredients?> get(int id) async {
    final l = await _load(id: id);
    return l.isEmpty ? null : l.first;
  }

  Future<int> count() async => Sqflite.firstIntValue(await _d.db.rawQuery('SELECT COUNT(*) FROM recipes')) ?? 0;

  /// Inserts or updates the recipe and replaces its ingredient list, in one transaction.
  Future<int> save(Recipe recipe, List<RecipeIngredient> ingredients) async {
    final id = await _d.db.transaction((tx) async {
      int id;
      if (recipe.id == 0) {
        id = await tx.insert('recipes', recipe.toMap());
      } else {
        id = recipe.id;
        await tx.update('recipes', recipe.toMap(), where: 'id = ?', whereArgs: [id]);
      }
      await tx.delete('recipe_ingredients', where: 'recipeId = ?', whereArgs: [id]);
      for (var i = 0; i < ingredients.length; i++) {
        await tx.insert('recipe_ingredients', ingredients[i].toMap(id, i));
      }
      return id;
    });
    _d.notify(_t);
    return id;
  }

  Future<void> delete(int id) async {
    await _d.db.delete('recipes', where: 'id = ?', whereArgs: [id]);
    _d.notify(_t);
  }
}

class MealPlanRepository {
  MealPlanRepository(this._d);
  final AppDatabase _d;
  static const _t = {'meal_plan_items'};

  Stream<List<MealPlanItem>> range(int from, int to) => _d.watch(_t, () async => (await _d.db.query('meal_plan_items',
          where: 'epochDay BETWEEN ? AND ?', whereArgs: [from, to], orderBy: 'epochDay, createdAtMillis'))
      .map(MealPlanItem.fromMap)
      .toList());

  Future<List<MealPlanItem>> forDay(int day) async =>
      (await _d.db.query('meal_plan_items', where: 'epochDay = ?', whereArgs: [day], orderBy: 'createdAtMillis'))
          .map(MealPlanItem.fromMap)
          .toList();

  Future<void> insert(MealPlanItem i) async {
    await _d.db.insert('meal_plan_items', i.toMap());
    _d.notify(_t);
  }

  Future<void> delete(MealPlanItem i) async {
    await _d.db.delete('meal_plan_items', where: 'id = ?', whereArgs: [i.id]);
    _d.notify(_t);
  }
}

class UserRepository {
  UserRepository(this._d);
  final AppDatabase _d;

  Future<int> insert(UserAccount u) => _d.db.insert('user_accounts', u.toMap());
  Future<UserAccount?> byEmail(String email) async {
    final r = await _d.db.query('user_accounts', where: 'email = ?', whereArgs: [email], limit: 1);
    return r.isEmpty ? null : UserAccount.fromMap(r.first);
  }
}
