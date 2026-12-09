import 'dart:math' as math;

enum ActivityLevel {
  sedentary('Sedentary', 'Desk job, little exercise', 1.2),
  light('Lightly active', 'Light exercise 1–3 days/week', 1.375),
  moderate('Moderately active', 'Exercise 3–5 days/week', 1.55),
  active('Very active', 'Hard exercise 6–7 days/week', 1.725),
  extra('Extremely active', 'Physical job or 2× daily training', 1.9);

  const ActivityLevel(this.label, this.blurb, this.factor);
  final String label, blurb;
  final double factor;
}

enum GoalDirection {
  lose('lose', 'Lose weight'),
  maintain('maintain', 'Maintain'),
  gain('gain', 'Build / gain');

  const GoalDirection(this.key, this.label);
  final String key, label;
  static GoalDirection of(String k) => values.firstWhere((d) => d.key == k, orElse: () => maintain);
}

class BodyProfile {
  final bool male;
  final int age;
  final double heightCm, weightKg, goalWeightKg;
  final ActivityLevel activity;
  final GoalDirection direction;
  final double rateKgPerWeek;
  const BodyProfile({
    required this.male,
    required this.age,
    required this.heightCm,
    required this.weightKg,
    required this.goalWeightKg,
    required this.activity,
    required this.direction,
    required this.rateKgPerWeek,
  });
}

class ComputedGoals {
  final int bmr, tdee, calories, proteinG, carbsG, fatG;
  /// Daily kcal adjustment vs maintenance (negative = deficit).
  final int adjustment;
  /// Rough weeks to reach goal weight at the chosen pace; null for maintain.
  final int? weeksToGoal;
  /// True when the safety floor raised the target.
  final bool flooredToMinimum;
  const ComputedGoals(this.bmr, this.tdee, this.calories, this.proteinG, this.carbsG, this.fatG, this.adjustment,
      this.weeksToGoal, this.flooredToMinimum);
}

/// Mifflin-St Jeor BMR × activity factor = TDEE, then ±(pace × 7,700 kcal/kg ÷ 7).
/// Macros: protein by body weight, fat ≈ 27 % of calories, carbs fill the rest.
/// General guidance only — not medical advice.
class GoalCalculator {
  static const kcalPerKg = 7700.0;

  static double bmr(bool male, double weightKg, double heightCm, int age) =>
      10 * weightKg + 6.25 * heightCm - 5 * age + (male ? 5 : -161);

  static ComputedGoals compute(BodyProfile p) {
    final b = bmr(p.male, p.weightKg, p.heightCm, p.age);
    final tdee = b * p.activity.factor;
    final daily = p.rateKgPerWeek * kcalPerKg / 7;
    final adj = switch (p.direction) { GoalDirection.lose => -daily, GoalDirection.gain => daily, GoalDirection.maintain => 0.0 };
    final floor = p.male ? 1500.0 : 1200.0;
    final raw = tdee + adj;
    final kcal = math.max(raw, floor);
    final kcalRounded = (kcal / 10).round() * 10;
    final perKg = switch (p.direction) { GoalDirection.lose => 2.0, GoalDirection.gain => 1.8, GoalDirection.maintain => 1.6 };
    final protein = (p.weightKg * perKg).round().clamp(50, 250);
    final fat = (kcalRounded * 0.27 / 9).round();
    final carbs = math.max(((kcalRounded - protein * 4 - fat * 9) / 4.0).round(), 50);
    final diff = (p.goalWeightKg - p.weightKg).abs();
    final weeks = (p.direction == GoalDirection.maintain || p.rateKgPerWeek <= 0 || diff < 0.1)
        ? null
        : (diff / p.rateKgPerWeek).ceil();
    return ComputedGoals(b.round(), tdee.round(), kcalRounded, protein, carbs, fat, (kcalRounded - tdee).round(), weeks,
        raw < floor);
  }

  static double lbToKg(double lb) => lb * 0.45359237;
  static double kgToLb(double kg) => kg / 0.45359237;
  static double ftInToCm(int ft, double inch) => (ft * 12 + inch) * 2.54;
  static (int, int) cmToFtIn(double cm) {
    final total = (cm / 2.54).round();
    return (total ~/ 12, total % 12);
  }
}
