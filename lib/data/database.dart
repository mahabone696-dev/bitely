import 'dart:async';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// SQLite database (schema mirrors the native app's Room v3) plus a tiny change-notification
/// layer so repositories can expose live `Stream`s, like Room's Flow queries.
///
/// Every user-data table carries an `owner` column (schema v2): the signed-in account's id, [guestOwner] for the guest,
/// [noOwner] when nobody is signed in. Repositories are created for one owner and only ever see that owner's rows, so
/// two local accounts on one phone no longer share a food log.
class AppDatabase {
  AppDatabase._(this.db);
  final Database db;
  final _changes = StreamController<Set<String>>.broadcast();

  static const version = 2;

  /// Owner id used for the guest session. Account ids start at 1 (AUTOINCREMENT), so 0 never clashes.
  static const guestOwner = 0;
  /// Owner while signed out: nothing is stored or shown.
  static const noOwner = -1;

  /// Tables whose rows belong to one owner (recipe_ingredients follow their recipe).
  static const ownedTables = ['food_entries', 'fasts', 'water_logs', 'weights', 'recipes', 'meal_plan_items'];

  /// [legacyOwner]: who owns rows written before v2 (the account signed in when the app is upgraded; the guest otherwise).
  static Future<AppDatabase> open({DatabaseFactory? factory, String? path, int legacyOwner = guestOwner}) async {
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
            for (final s in migrateToV2(guestOwner)) {
              b.execute(s);
            }
            await b.commit(noResult: true);
          },
          onUpgrade: (db, from, to) async {
            if (from < 2) {
              final b = db.batch();
              for (final s in migrateToV2(legacyOwner < 0 ? guestOwner : legacyOwner)) {
                b.execute(s);
              }
              await b.commit(noResult: true);
            }
          },
        ));
    return AppDatabase._(db);
  }

  /// v1 → v2: add `owner` to every user-data table, hand existing rows to [owner], index (owner, day).
  static List<String> migrateToV2(int owner) => [
        // Default -1 (nobody): a write that forgot its owner stays invisible instead of leaking into someone's log.
        for (final t in ownedTables) 'ALTER TABLE $t ADD COLUMN owner INTEGER NOT NULL DEFAULT $noOwner',
        for (final t in ownedTables) 'UPDATE $t SET owner = $owner',
        'CREATE INDEX idx_food_owner_day ON food_entries(owner, epochDay)',
        'CREATE INDEX idx_water_owner_day ON water_logs(owner, epochDay)',
        'CREATE INDEX idx_weight_owner ON weights(owner, epochDay)',
        'CREATE INDEX idx_fast_owner ON fasts(owner, endMillis)',
        'CREATE INDEX idx_recipe_owner ON recipes(owner)',
        'CREATE INDEX idx_plan_owner_day ON meal_plan_items(owner, epochDay)',
      ];

  /// Whether [owner] has anything stored.
  Future<bool> hasData(int owner) async {
    for (final t in ownedTables) {
      if ((Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $t WHERE owner = ?', [owner])) ?? 0) > 0) return true;
    }
    return false;
  }

  /// Moves every row from one owner to another (a guest who creates an account keeps what they logged).
  Future<void> reassignOwner(int from, int to) async {
    await db.transaction((tx) async {
      for (final t in ownedTables) {
        await tx.update(t, {'owner': to}, where: 'owner = ?', whereArgs: [from]);
      }
    });
    notify(ownedTables.toSet()..add('recipe_ingredients'));
  }

  /// Deletes everything [owner] stored (used when an account is deleted).
  Future<void> deleteOwnerData(int owner) async {
    await db.transaction((tx) async {
      for (final t in ownedTables) {
        await tx.delete(t, where: 'owner = ?', whereArgs: [owner]);
      }
    });
    notify(ownedTables.toSet()..add('recipe_ingredients'));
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
//
// Each repository is bound to one owner (see AppDatabase). `owner` defaults to the guest so tests and tools that don't
// care about accounts keep working.

Map<String, Object?> _owned(Map<String, Object?> m, int owner) => {...m, 'owner': owner};

class FoodRepository {
  FoodRepository(this._d, {this.owner = AppDatabase.guestOwner});
  final AppDatabase _d;
  final int owner;
  static const _t = {'food_entries'};

  Stream<List<FoodEntry>> entriesForDay(int day) => _d.watch(_t, () => forDay(day));
  Future<List<FoodEntry>> forDay(int day) async => (await _d.db.query('food_entries',
          where: 'owner = ? AND epochDay = ?', whereArgs: [owner, day], orderBy: 'createdAtMillis ASC, id ASC'))
      .map(FoodEntry.fromMap)
      .toList();

  Stream<List<FoodEntry>> recentEntries({int limit = 500}) => _d.watch(_t, () => recent(limit: limit));
  Future<List<FoodEntry>> recent({int limit = 500}) async => (await _d.db.query('food_entries',
          where: 'owner = ?', whereArgs: [owner], orderBy: 'epochDay DESC, createdAtMillis DESC', limit: limit))
      .map(FoodEntry.fromMap)
      .toList();

  Future<List<FoodEntry>> all() async => (await _d.db
          .query('food_entries', where: 'owner = ?', whereArgs: [owner], orderBy: 'epochDay ASC, createdAtMillis ASC, id ASC'))
      .map(FoodEntry.fromMap)
      .toList();

  Stream<List<DayTotals>> dailyTotals() => _d.watch(_t, () async {
        final rows = await _d.db.rawQuery('''SELECT epochDay, SUM(calories) AS calories, SUM(proteinG) AS proteinG,
            SUM(carbsG) AS carbsG, SUM(fatG) AS fatG, COUNT(*) AS entryCount FROM food_entries WHERE owner = ?
            GROUP BY epochDay ORDER BY epochDay DESC''', [owner]);
        return rows.map(DayTotals.fromMap).toList();
      });

  /// Distinct recently logged foods, for quick re-adding.
  Stream<List<FoodEntry>> recentFoods({int limit = 12}) => _d.watch(_t, () async {
        final rows = await _d.db.rawQuery('''SELECT * FROM food_entries WHERE id IN (
            SELECT MAX(id) FROM food_entries WHERE owner = ? GROUP BY LOWER(name)) ORDER BY createdAtMillis DESC LIMIT ?''',
            [owner, limit]);
        return rows.map(FoodEntry.fromMap).toList();
      });

  Future<int> add(FoodEntry e) async {
    final id = await _d.db.insert('food_entries', _owned(e.toMap(), owner));
    _d.notify(_t);
    return id;
  }

  Future<void> addAll(List<FoodEntry> list) async {
    final b = _d.db.batch();
    for (final e in list) {
      b.insert('food_entries', _owned(e.toMap(), owner));
    }
    await b.commit(noResult: true);
    _d.notify(_t);
  }

  Future<FoodEntry?> byId(int id) async {
    final r = await _d.db.query('food_entries', where: 'id = ? AND owner = ?', whereArgs: [id, owner], limit: 1);
    return r.isEmpty ? null : FoodEntry.fromMap(r.first);
  }

  /// Saves edits to an existing entry (matched by id). Returns false if the entry no longer exists.
  Future<bool> update(FoodEntry e) async {
    if (e.id == 0) return false;
    final n = await _d.db
        .update('food_entries', e.toMap()..remove('id'), where: 'id = ? AND owner = ?', whereArgs: [e.id, owner]);
    _d.notify(_t);
    return n > 0;
  }

  Future<void> delete(FoodEntry e) async {
    await _d.db.delete('food_entries', where: 'id = ? AND owner = ?', whereArgs: [e.id, owner]);
    _d.notify(_t);
  }

  /// Puts a just-deleted entry back (Undo), keeping its id and photo.
  Future<void> restore(FoodEntry e) async {
    await _d.db.insert('food_entries', _owned(e.toMap(), owner), conflictAlgorithm: ConflictAlgorithm.replace);
    _d.notify(_t);
  }

  /// Whether any entry (of any owner) still points at [path]; photos can be shared after copying a meal.
  Future<bool> photoInUse(String path) async =>
      (Sqflite.firstIntValue(await _d.db.rawQuery('SELECT COUNT(*) FROM food_entries WHERE photoPath = ?', [path])) ?? 0) > 0;

  /// Every photo path still referenced by any log on this device (the orphan sweep must not touch other accounts').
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
  FastRepository(this._d, {this.owner = AppDatabase.guestOwner});
  final AppDatabase _d;
  final int owner;
  static const _t = {'fasts'};

  Stream<FastSession?> active() => _d.watch(_t, () async {
        final r = await _d.db.query('fasts',
            where: 'owner = ? AND endMillis IS NULL', whereArgs: [owner], orderBy: 'startMillis DESC', limit: 1);
        return r.isEmpty ? null : FastSession.fromMap(r.first);
      });

  Stream<List<FastSession>> completed({int limit = 100}) => _d.watch(_t, () async => (await _d.db.query('fasts',
          where: 'owner = ? AND endMillis IS NOT NULL', whereArgs: [owner], orderBy: 'startMillis DESC', limit: limit))
      .map(FastSession.fromMap)
      .toList());

  Future<int> insert(FastSession f) async {
    final id = await _d.db.insert('fasts', _owned(f.toMap(), owner));
    _d.notify(_t);
    return id;
  }

  /// Starts [f] only if no fast is running, atomically, so a double tap (or two screens) can't create two
  /// overlapping "active" fasts. Returns the new id, or null when a fast was already running.
  Future<int?> startIfIdle(FastSession f) async {
    final id = await _d.db.transaction<int?>((tx) async {
      final running = Sqflite.firstIntValue(
              await tx.rawQuery('SELECT COUNT(*) FROM fasts WHERE owner = ? AND endMillis IS NULL', [owner])) ??
          0;
      if (running > 0) return null;
      return tx.insert('fasts', _owned(f.toMap(), owner));
    });
    if (id != null) _d.notify(_t);
    return id;
  }

  /// Ends a running fast. An end time before the start (clock changed while fasting) is clamped to the start.
  Future<void> end(FastSession f, int endMillis) async {
    await _d.db.update('fasts', {'endMillis': endMillis < f.startMillis ? f.startMillis : endMillis},
        where: 'id = ? AND owner = ?', whereArgs: [f.id, owner]);
    _d.notify(_t);
  }

  Future<void> delete(FastSession f) async {
    await _d.db.delete('fasts', where: 'id = ? AND owner = ?', whereArgs: [f.id, owner]);
    _d.notify(_t);
  }
}

class WaterRepository {
  WaterRepository(this._d, {this.owner = AppDatabase.guestOwner});
  final AppDatabase _d;
  final int owner;
  static const _t = {'water_logs'};

  Stream<List<WaterLog>> forDay(int day) => _d.watch(_t, () async => (await _d.db.query('water_logs',
          where: 'owner = ? AND epochDay = ?', whereArgs: [owner, day], orderBy: 'createdAtMillis DESC'))
      .map(WaterLog.fromMap)
      .toList());

  Stream<List<DayWater>> dailyTotals(int fromDay) => _d.watch(_t, () async {
        final rows = await _d.db.rawQuery(
            'SELECT epochDay, SUM(amountMl) AS totalMl FROM water_logs WHERE owner = ? AND epochDay >= ? GROUP BY epochDay ORDER BY epochDay',
            [owner, fromDay]);
        return rows.map((m) => DayWater(m['epochDay'] as int, (m['totalMl'] as num).toInt())).toList();
      });

  Future<void> insert(WaterLog w) async {
    await _d.db.insert('water_logs', _owned(w.toMap(), owner));
    _d.notify(_t);
  }

  Future<void> delete(WaterLog w) async {
    await _d.db.delete('water_logs', where: 'id = ? AND owner = ?', whereArgs: [w.id, owner]);
    _d.notify(_t);
  }
}

class WeightRepository {
  WeightRepository(this._d, {this.owner = AppDatabase.guestOwner});
  final AppDatabase _d;
  final int owner;
  static const _t = {'weights'};

  Stream<List<WeightEntry>> all() => _d.watch(_t, list);
  Future<List<WeightEntry>> list() async => (await _d.db
          .query('weights', where: 'owner = ?', whereArgs: [owner], orderBy: 'epochDay ASC, createdAtMillis ASC'))
      .map(WeightEntry.fromMap)
      .toList();

  Future<void> insert(WeightEntry w) async {
    await _d.db.insert('weights', _owned(w.toMap(), owner));
    _d.notify(_t);
  }

  Future<void> delete(WeightEntry w) async {
    await _d.db.delete('weights', where: 'id = ? AND owner = ?', whereArgs: [w.id, owner]);
    _d.notify(_t);
  }
}

class RecipeRepository {
  RecipeRepository(this._d, {this.owner = AppDatabase.guestOwner});
  final AppDatabase _d;
  final int owner;
  static const _t = {'recipes', 'recipe_ingredients'};

  Future<List<RecipeWithIngredients>> _load({int? id}) async {
    final rs = id == null
        ? await _d.db.query('recipes', where: 'owner = ?', whereArgs: [owner], orderBy: 'createdAtMillis DESC')
        : await _d.db.query('recipes', where: 'id = ? AND owner = ?', whereArgs: [id, owner]);
    if (rs.isEmpty) return [];
    // Loading everything: one JOIN (no IN list). A single recipe: one bound id. This avoids SQLite's bound-variable
    // limit (999 on older Android builds), which a big recipe library would otherwise hit.
    final ings = id == null
        ? await _d.db.rawQuery('''SELECT i.* FROM recipe_ingredients i JOIN recipes r ON r.id = i.recipeId
            WHERE r.owner = ? ORDER BY i.recipeId, i.position''', [owner])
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

  Future<int> count() async =>
      Sqflite.firstIntValue(await _d.db.rawQuery('SELECT COUNT(*) FROM recipes WHERE owner = ?', [owner])) ?? 0;

  /// Inserts or updates the recipe and replaces its ingredient list, in one transaction. Updating a recipe that
  /// belongs to someone else (or no longer exists) throws instead of writing ingredients onto it.
  Future<int> save(Recipe recipe, List<RecipeIngredient> ingredients) async {
    final id = await _d.db.transaction((tx) async {
      int id;
      if (recipe.id == 0) {
        id = await tx.insert('recipes', _owned(recipe.toMap(), owner));
      } else {
        id = recipe.id;
        final n = await tx.update('recipes', recipe.toMap()..remove('id'),
            where: 'id = ? AND owner = ?', whereArgs: [id, owner]);
        if (n == 0) throw StateError('That recipe no longer exists.');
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
    await _d.db.delete('recipes', where: 'id = ? AND owner = ?', whereArgs: [id, owner]);
    _d.notify(_t);
  }
}

class MealPlanRepository {
  MealPlanRepository(this._d, {this.owner = AppDatabase.guestOwner});
  final AppDatabase _d;
  final int owner;
  static const _t = {'meal_plan_items'};

  Stream<List<MealPlanItem>> range(int from, int to) => _d.watch(_t, () async => (await _d.db.query('meal_plan_items',
          where: 'owner = ? AND epochDay BETWEEN ? AND ?', whereArgs: [owner, from, to], orderBy: 'epochDay, createdAtMillis'))
      .map(MealPlanItem.fromMap)
      .toList());

  Future<List<MealPlanItem>> forDay(int day) async => (await _d.db.query('meal_plan_items',
          where: 'owner = ? AND epochDay = ?', whereArgs: [owner, day], orderBy: 'createdAtMillis'))
      .map(MealPlanItem.fromMap)
      .toList();

  Future<void> insert(MealPlanItem i) async {
    await _d.db.insert('meal_plan_items', _owned(i.toMap(), owner));
    _d.notify(_t);
  }

  Future<void> delete(MealPlanItem i) async {
    await _d.db.delete('meal_plan_items', where: 'id = ? AND owner = ?', whereArgs: [i.id, owner]);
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

  Future<void> delete(int id) => _d.db.delete('user_accounts', where: 'id = ?', whereArgs: [id]);
}
