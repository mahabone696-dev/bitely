import '../data/models.dart';
import '../data/settings.dart';

bool onTarget(int cal, int goal) => cal > 0 && cal <= goal * 1.05;

/// Consecutive on-target days ending today (or yesterday if today isn't logged yet).
int computeStreak(Map<int, int> byDay, int goal, int today) {
  var d = (byDay[today] ?? 0) == 0 ? today - 1 : today;
  var n = 0;
  while (onTarget(byDay[d] ?? 0, goal)) {
    n++;
    d--;
  }
  return n;
}

class InsightsData {
  final int rangeDays;
  final List<int> days;
  final List<int> calories;
  final int avgCalories, loggedDays, daysOnTarget, streak;
  final double avgProtein, avgCarbs, avgFat;
  final List<WeightEntry> weights;
  final int fastsInRange, fastsHitTarget;
  final double avgFastHours;
  final int avgWaterMl;
  const InsightsData({
    required this.rangeDays,
    required this.days,
    required this.calories,
    required this.avgCalories,
    required this.loggedDays,
    required this.daysOnTarget,
    required this.streak,
    required this.avgProtein,
    required this.avgCarbs,
    required this.avgFat,
    required this.weights,
    required this.fastsInRange,
    required this.fastsHitTarget,
    required this.avgFastHours,
    required this.avgWaterMl,
  });

  static InsightsData build({
    required int range,
    required int today,
    required List<DayTotals> totals,
    required UserSettings settings,
    required List<WeightEntry> weights,
    required List<FastSession> fasts,
    required List<DayWater> water,
    int? nowMillis,
    /// Per-day calorie target after the active companion skill (Goal Profiles, Recovery, Trailblazer); defaults to
    /// the plain goal. Keeps "days on target" consistent with Today and the streak.
    int Function(int day)? goalFor,
  }) {
    final goal = goalFor ?? (_) => settings.calorieGoal;
    final days = [for (var i = range - 1; i >= 0; i--) today - i];
    final by = {for (final t in totals) t.epochDay: t};
    final cals = [for (final d in days) by[d]?.calories ?? 0];
    final logged = [for (final d in days) ?by[d]].where((t) => t.calories > 0).toList();
    double avg(Iterable<double> xs) => xs.isEmpty ? 0 : xs.reduce((a, b) => a + b) / xs.length;
    final fromMillis = days.first * 86400000;
    final fr = fasts.where((f) => f.startMillis >= fromMillis - 86400000).toList();
    final waterIn = water.where((w) => w.epochDay >= days.first).toList();
    return InsightsData(
      rangeDays: range,
      days: days,
      calories: cals,
      avgCalories: logged.isEmpty ? 0 : avg(logged.map((t) => t.calories.toDouble())).round(),
      loggedDays: logged.length,
      daysOnTarget: logged.where((t) => onTarget(t.calories, goal(t.epochDay))).length,
      streak: computeStreak({for (final t in totals) t.epochDay: t.calories}, settings.calorieGoal, today),
      avgProtein: avg(logged.map((t) => t.proteinG)),
      avgCarbs: avg(logged.map((t) => t.carbsG)),
      avgFat: avg(logged.map((t) => t.fatG)),
      weights: weights.where((w) => w.epochDay >= days.first - 60).toList(),
      fastsInRange: fr.length,
      fastsHitTarget: fr.where((f) => f.reachedTarget(nowMillis)).length,
      avgFastHours: fr.isEmpty ? 0 : avg(fr.map((f) => f.durationMillis(nowMillis) / 3600000)),
      avgWaterMl: waterIn.isEmpty ? 0 : avg(waterIn.map((w) => w.totalMl.toDouble())).round(),
    );
  }
}
