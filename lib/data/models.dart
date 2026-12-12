/// Plain data classes mirroring the native app's Room entities.
library;

int epochDayOf(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;
DateTime dateOfEpochDay(int day) {
  final u = DateTime.fromMillisecondsSinceEpoch(day * 86400000, isUtc: true);
  return DateTime(u.year, u.month, u.day);
}
int todayEpochDay() => epochDayOf(DateTime.now());

double round1(double x) => (x * 10).round() / 10.0;
String fmtNum(double x) => x % 1 == 0 ? x.toInt().toString() : x.toStringAsFixed(1);

enum MealType {
  breakfast('Breakfast'),
  lunch('Lunch'),
  dinner('Dinner'),
  snack('Snack');

  const MealType(this.label);
  final String label;

  /// Sensible default meal for a given hour of day.
  static MealType forHour(int h) {
    if (h >= 4 && h <= 10) return breakfast;
    if (h >= 11 && h <= 15) return lunch;
    if (h >= 17 && h <= 21) return dinner;
    return snack;
  }

  static MealType parse(String s) => MealType.values.firstWhere((m) => m.name == s.toLowerCase(), orElse: () => snack);
}

/// Where a log entry came from. Mock estimates are flagged so the UI can label them.
enum EntrySource {
  manual('Manual'),
  barcode('Barcode'),
  photoAi('Photo · AI'),
  photoMock('Photo · demo estimate'),
  recipe('Recipe'),
  mealPlan('Meal plan');

  const EntrySource(this.label);
  final String label;
  static EntrySource parse(String s) => EntrySource.values.firstWhere((e) => e.name == s, orElse: () => manual);
}

class FoodEntry {
  final int id;
  final String name;
  final String servingDescription;
  final int calories;
  final double proteinG, carbsG, fatG;
  final MealType mealType;
  final int epochDay;
  final int createdAtMillis;
  final EntrySource source;
  final String? barcode;
  final String? photoPath;

  const FoodEntry({
    this.id = 0,
    required this.name,
    required this.servingDescription,
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.mealType,
    required this.epochDay,
    required this.createdAtMillis,
    required this.source,
    this.barcode,
    this.photoPath,
  });

  Map<String, Object?> toMap() => {
        if (id != 0) 'id': id,
        'name': name,
        'servingDescription': servingDescription,
        'calories': calories,
        'proteinG': proteinG,
        'carbsG': carbsG,
        'fatG': fatG,
        'mealType': mealType.name,
        'epochDay': epochDay,
        'createdAtMillis': createdAtMillis,
        'source': source.name,
        'barcode': barcode,
        'photoPath': photoPath,
      };

  FoodEntry copyWith({
    int? id,
    String? name,
    String? servingDescription,
    int? calories,
    double? proteinG,
    double? carbsG,
    double? fatG,
    MealType? mealType,
    int? epochDay,
    int? createdAtMillis,
    EntrySource? source,
  }) =>
      FoodEntry(
        id: id ?? this.id,
        name: name ?? this.name,
        servingDescription: servingDescription ?? this.servingDescription,
        calories: calories ?? this.calories,
        proteinG: proteinG ?? this.proteinG,
        carbsG: carbsG ?? this.carbsG,
        fatG: fatG ?? this.fatG,
        mealType: mealType ?? this.mealType,
        epochDay: epochDay ?? this.epochDay,
        createdAtMillis: createdAtMillis ?? this.createdAtMillis,
        source: source ?? this.source,
        barcode: barcode,
        photoPath: photoPath,
      );

  factory FoodEntry.fromMap(Map<String, Object?> m) => FoodEntry(
        id: m['id'] as int,
        name: m['name'] as String,
        servingDescription: m['servingDescription'] as String,
        calories: (m['calories'] as num).toInt(),
        proteinG: (m['proteinG'] as num).toDouble(),
        carbsG: (m['carbsG'] as num).toDouble(),
        fatG: (m['fatG'] as num).toDouble(),
        mealType: MealType.parse(m['mealType'] as String),
        epochDay: m['epochDay'] as int,
        createdAtMillis: m['createdAtMillis'] as int,
        source: EntrySource.parse(m['source'] as String),
        barcode: m['barcode'] as String?,
        photoPath: m['photoPath'] as String?,
      );
}

class DayTotals {
  final int epochDay;
  final int calories;
  final double proteinG, carbsG, fatG;
  final int entryCount;
  const DayTotals(this.epochDay, this.calories, this.proteinG, this.carbsG, this.fatG, this.entryCount);
  factory DayTotals.fromMap(Map<String, Object?> m) => DayTotals(
        m['epochDay'] as int,
        (m['calories'] as num? ?? 0).toInt(),
        (m['proteinG'] as num? ?? 0).toDouble(),
        (m['carbsG'] as num? ?? 0).toDouble(),
        (m['fatG'] as num? ?? 0).toDouble(),
        (m['entryCount'] as num? ?? 0).toInt(),
      );
}

class FastSession {
  final int id;
  final int startMillis;
  final int? endMillis; // null while running
  final int targetHours;
  final String presetLabel;
  const FastSession({this.id = 0, required this.startMillis, this.endMillis, required this.targetHours, required this.presetLabel});
  bool get isActive => endMillis == null;
  int durationMillis([int? now]) => (endMillis ?? now ?? DateTime.now().millisecondsSinceEpoch) - startMillis;
  bool reachedTarget([int? now]) => durationMillis(now) >= targetHours * 3600000;
  Map<String, Object?> toMap() => {
        if (id != 0) 'id': id,
        'startMillis': startMillis,
        'endMillis': endMillis,
        'targetHours': targetHours,
        'presetLabel': presetLabel,
      };
  factory FastSession.fromMap(Map<String, Object?> m) => FastSession(
        id: m['id'] as int,
        startMillis: m['startMillis'] as int,
        endMillis: m['endMillis'] as int?,
        targetHours: m['targetHours'] as int,
        presetLabel: m['presetLabel'] as String,
      );
}

class WaterLog {
  final int id;
  final int epochDay;
  final int amountMl;
  final int createdAtMillis;
  const WaterLog({this.id = 0, required this.epochDay, required this.amountMl, required this.createdAtMillis});
  Map<String, Object?> toMap() =>
      {if (id != 0) 'id': id, 'epochDay': epochDay, 'amountMl': amountMl, 'createdAtMillis': createdAtMillis};
  factory WaterLog.fromMap(Map<String, Object?> m) => WaterLog(
      id: m['id'] as int, epochDay: m['epochDay'] as int, amountMl: m['amountMl'] as int, createdAtMillis: m['createdAtMillis'] as int);
}

class DayWater {
  final int epochDay;
  final int totalMl;
  const DayWater(this.epochDay, this.totalMl);
}

class WeightEntry {
  final int id;
  final int epochDay;
  final double weightKg;
  final int createdAtMillis;
  const WeightEntry({this.id = 0, required this.epochDay, required this.weightKg, required this.createdAtMillis});
  Map<String, Object?> toMap() =>
      {if (id != 0) 'id': id, 'epochDay': epochDay, 'weightKg': weightKg, 'createdAtMillis': createdAtMillis};
  factory WeightEntry.fromMap(Map<String, Object?> m) => WeightEntry(
      id: m['id'] as int,
      epochDay: m['epochDay'] as int,
      weightKg: (m['weightKg'] as num).toDouble(),
      createdAtMillis: m['createdAtMillis'] as int);
}

class Recipe {
  final int id;
  final String name;
  final int servings;
  final String? sourceUrl;
  final String? notes;
  final int createdAtMillis;
  const Recipe({this.id = 0, required this.name, required this.servings, this.sourceUrl, this.notes, required this.createdAtMillis});
  Map<String, Object?> toMap() => {
        if (id != 0) 'id': id,
        'name': name,
        'servings': servings,
        'sourceUrl': sourceUrl,
        'notes': notes,
        'createdAtMillis': createdAtMillis,
      };
  factory Recipe.fromMap(Map<String, Object?> m) => Recipe(
      id: m['id'] as int,
      name: m['name'] as String,
      servings: m['servings'] as int,
      sourceUrl: m['sourceUrl'] as String?,
      notes: m['notes'] as String?,
      createdAtMillis: m['createdAtMillis'] as int);
}

class RecipeIngredient {
  final int id;
  final int recipeId;
  final String name;
  final String quantity;
  final int calories;
  final double proteinG, carbsG, fatG;
  final int position;
  const RecipeIngredient({
    this.id = 0,
    this.recipeId = 0,
    required this.name,
    this.quantity = '',
    this.calories = 0,
    this.proteinG = 0,
    this.carbsG = 0,
    this.fatG = 0,
    this.position = 0,
  });
  Map<String, Object?> toMap(int recipeId, int position) => {
        'recipeId': recipeId,
        'name': name,
        'quantity': quantity,
        'calories': calories,
        'proteinG': proteinG,
        'carbsG': carbsG,
        'fatG': fatG,
        'position': position,
      };
  factory RecipeIngredient.fromMap(Map<String, Object?> m) => RecipeIngredient(
      id: m['id'] as int,
      recipeId: m['recipeId'] as int,
      name: m['name'] as String,
      quantity: m['quantity'] as String,
      calories: m['calories'] as int,
      proteinG: (m['proteinG'] as num).toDouble(),
      carbsG: (m['carbsG'] as num).toDouble(),
      fatG: (m['fatG'] as num).toDouble(),
      position: m['position'] as int);
}

class RecipeWithIngredients {
  final Recipe recipe;
  final List<RecipeIngredient> ingredients;
  const RecipeWithIngredients(this.recipe, this.ingredients);
  int get _s => recipe.servings < 1 ? 1 : recipe.servings;
  int get totalCalories => ingredients.fold(0, (a, i) => a + i.calories);
  int get caloriesPerServing => totalCalories ~/ _s;
  double get proteinPerServing => ingredients.fold(0.0, (a, i) => a + i.proteinG) / _s;
  double get carbsPerServing => ingredients.fold(0.0, (a, i) => a + i.carbsG) / _s;
  double get fatPerServing => ingredients.fold(0.0, (a, i) => a + i.fatG) / _s;
  List<RecipeIngredient> get sorted => [...ingredients]..sort((a, b) => a.position.compareTo(b.position));
}

class MealPlanItem {
  final int id;
  final int epochDay;
  final MealType mealType;
  final int? recipeId;
  final String name;
  final String servingDescription;
  final int calories;
  final double proteinG, carbsG, fatG;
  final int createdAtMillis;
  const MealPlanItem({
    this.id = 0,
    required this.epochDay,
    required this.mealType,
    this.recipeId,
    required this.name,
    required this.servingDescription,
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.createdAtMillis,
  });
  Map<String, Object?> toMap() => {
        if (id != 0) 'id': id,
        'epochDay': epochDay,
        'mealType': mealType.name,
        'recipeId': recipeId,
        'name': name,
        'servingDescription': servingDescription,
        'calories': calories,
        'proteinG': proteinG,
        'carbsG': carbsG,
        'fatG': fatG,
        'createdAtMillis': createdAtMillis,
      };
  factory MealPlanItem.fromMap(Map<String, Object?> m) => MealPlanItem(
      id: m['id'] as int,
      epochDay: m['epochDay'] as int,
      mealType: MealType.parse(m['mealType'] as String),
      recipeId: m['recipeId'] as int?,
      name: m['name'] as String,
      servingDescription: m['servingDescription'] as String,
      calories: m['calories'] as int,
      proteinG: (m['proteinG'] as num).toDouble(),
      carbsG: (m['carbsG'] as num).toDouble(),
      fatG: (m['fatG'] as num).toDouble(),
      createdAtMillis: m['createdAtMillis'] as int);
}

/// A local, on-device account. The password is never stored — only a salted PBKDF2 hash.
class UserAccount {
  final int id;
  final String name;
  final String email;
  final String passwordHash;
  final String salt;
  final int iterations;
  final int createdAtMillis;
  const UserAccount({
    this.id = 0,
    required this.name,
    required this.email,
    required this.passwordHash,
    required this.salt,
    required this.iterations,
    required this.createdAtMillis,
  });
  Map<String, Object?> toMap() => {
        if (id != 0) 'id': id,
        'name': name,
        'email': email,
        'passwordHash': passwordHash,
        'salt': salt,
        'iterations': iterations,
        'createdAtMillis': createdAtMillis,
      };
  factory UserAccount.fromMap(Map<String, Object?> m) => UserAccount(
      id: m['id'] as int,
      name: m['name'] as String,
      email: m['email'] as String,
      passwordHash: m['passwordHash'] as String,
      salt: m['salt'] as String,
      iterations: m['iterations'] as int,
      createdAtMillis: m['createdAtMillis'] as int);
}
