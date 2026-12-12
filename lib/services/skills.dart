/// Companion Skills (Pro): every companion carries one special skill that unlocks an extra feature.
/// Only ONE skill is active at a time — the skill of the companion the user has chosen.
///
/// This file is pure Dart (no Flutter) so the maths is unit-testable: the skill catalogue, the persisted
/// [SkillState], and the calculations behind each skill (targets, streaks, forecasts, balance, stats).
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../data/settings.dart';
import 'companion.dart';

enum CompanionSkill {
  streakShield(CompanionSpecies.knight, 'Streak Shield', 'I hold the line when you slip.',
      'Auto-saves your streak once every 7 days if you miss a day.'),
  insightForecast(CompanionSpecies.mage, 'Insight Forecast', 'Let us peek at what the stars say.',
      'Projects the date you reach your goal weight from your weigh-in trend, with a what-if calorie slider.'),
  quickLogDeck(CompanionSpecies.ranger, 'Quick-Log Deck', 'Travel light, log fast.',
      'Your most-logged foods as one-tap cards with a quick portion stepper.'),
  recoveryMode(CompanionSpecies.healer, 'Recovery Mode', 'Rest is part of the plan.',
      "Rest or sick day: raises today's calorie target, keeps your streak safe and adds water and sleep check-ins."),
  goalProfiles(CompanionSpecies.god, 'Goal Profiles', 'Choose your path, champion.',
      'Switch between Cut, Maintain, Bulk or your own presets, each with its own calorie and macro targets.'),
  harmonyBalance(CompanionSpecies.goddess, 'Harmony Balance', 'Balance makes you glow.',
      'Shows which macro to prioritise for the rest of today, and meals that fit what is left.'),
  hardMode(CompanionSpecies.demon, 'Hard Mode', 'No excuses. Just results.',
      'A hard calorie cap with zero tolerance, a cheat counter and a no-cheat challenge streak.'),
  trailblazer(CompanionSpecies.elfRanger, 'Trailblazer', 'Every step earns its keep.',
      'Log your steps to earn activity calories back into your budget, plus an active-day bonus.'),
  moonlightFasting(CompanionSpecies.elfMystic, 'Moonlight Fasting', 'Fasting has its own tides.',
      'Save custom fasting windows and see your average fast, longest fast and adherence.'),
  greenStreak(CompanionSpecies.sprig, 'Green Streak', 'Grow something green today!',
      'Plant-based day challenges with a fibre goal and a veggie servings counter.'),
  lightDay(CompanionSpecies.puff, 'Light Day', 'Float through the day, nice and light.',
      'Boosted hydration check-ins and low-calorie recipe and meal picks.'),
  mealStash(CompanionSpecies.nib, 'Meal Stash', 'Squirrel away the good stuff!',
      'Save logged meals as one-tap combos and keep a weekly meal-prep list.'),
  nightGuide(CompanionSpecies.glim, 'Night Guide', "I'll light the way to bed.",
      'A late-night eating cutoff, an evening wind-down prompt and a preview of tomorrow.');

  const CompanionSkill(this.species, this.title, this.motto, this.perk);
  final CompanionSpecies species;
  final String title;
  /// One line in the companion's own voice.
  final String motto;
  /// What the skill unlocks.
  final String perk;

  static CompanionSkill of(CompanionSpecies s) => values.firstWhere((k) => k.species == s);
}

extension CompanionSpeciesSkill on CompanionSpecies {
  CompanionSkill get skill => CompanionSkill.of(this);
}

/// The active skill: only with Pro and a chosen companion. Everyone else sees skills as locked teasers.
CompanionSkill? activeSkillFor({required bool isPro, required Companion? companion}) =>
    isPro && companion != null ? companion.species.skill : null;

// ---------------------------------------------------------------------------------------------------------------
// Persisted state

class GoalProfile {
  final String id, name;
  final int kcal, proteinG, carbsG, fatG;
  const GoalProfile({required this.id, required this.name, required this.kcal, required this.proteinG, required this.carbsG, required this.fatG});
  Map<String, Object?> toJson() => {'id': id, 'name': name, 'kcal': kcal, 'p': proteinG, 'c': carbsG, 'f': fatG};
  static GoalProfile fromJson(Map o) => GoalProfile(
      id: o['id'] as String,
      name: o['name'] as String,
      kcal: (o['kcal'] as num).toInt(),
      proteinG: (o['p'] as num).toInt(),
      carbsG: (o['c'] as num).toInt(),
      fatG: (o['f'] as num).toInt());

  /// Cut / Maintain / Bulk seeded from the user's current (goal wizard) targets.
  static List<GoalProfile> seeded(UserSettings s) {
    GoalProfile mk(String id, String name, double k, double carbScale, double fatScale) => GoalProfile(
        id: id,
        name: name,
        kcal: (s.calorieGoal * k / 10).round() * 10,
        proteinG: s.proteinGoalG,
        carbsG: (s.carbsGoalG * carbScale).round(),
        fatG: (s.fatGoalG * fatScale).round());
    return [mk('cut', 'Cut', 0.85, 0.74, 0.86), mk('maintain', 'Maintain', 1.0, 1.0, 1.0), mk('bulk', 'Bulk', 1.12, 1.22, 1.1)];
  }
}

class ComboItem {
  final String name, serving;
  final int kcal;
  final double p, c, f;
  const ComboItem({required this.name, required this.serving, required this.kcal, required this.p, required this.c, required this.f});
  factory ComboItem.of(FoodEntry e) =>
      ComboItem(name: e.name, serving: e.servingDescription, kcal: e.calories, p: e.proteinG, c: e.carbsG, f: e.fatG);
  Map<String, Object?> toJson() => {'n': name, 's': serving, 'k': kcal, 'p': p, 'c': c, 'f': f};
  static ComboItem fromJson(Map o) => ComboItem(
      name: o['n'] as String,
      serving: o['s'] as String? ?? '',
      kcal: (o['k'] as num).toInt(),
      p: (o['p'] as num).toDouble(),
      c: (o['c'] as num).toDouble(),
      f: (o['f'] as num).toDouble());
}

class MealCombo {
  final String name;
  final List<ComboItem> items;
  const MealCombo(this.name, this.items);
  int get kcal => items.fold(0, (a, i) => a + i.kcal);
  Map<String, Object?> toJson() => {'name': name, 'items': [for (final i in items) i.toJson()]};
  static MealCombo fromJson(Map o) => MealCombo(o['name'] as String, [for (final i in (o['items'] as List)) ComboItem.fromJson(i as Map)]);
}

class PrepItem {
  final String text;
  /// 1 = Monday … 7 = Sunday.
  final int weekday;
  final bool done;
  const PrepItem(this.text, this.weekday, {this.done = false});
  PrepItem toggled() => PrepItem(text, weekday, done: !done);
  Map<String, Object?> toJson() => {'t': text, 'w': weekday, 'd': done};
  static PrepItem fromJson(Map o) => PrepItem(o['t'] as String, (o['w'] as num).toInt(), done: o['d'] == true);
}

/// Everything the skills remember, saved as one JSON blob in shared_preferences.
class SkillState {
  // Healer
  final Set<int> recoveryDays;
  final int recoveryBoostPct;
  final Map<int, double> sleepHours;
  // God
  final List<GoalProfile> profiles;
  final String? activeProfileId;
  // Demon
  final Map<int, int> cheats;
  // Elf Ranger
  final Map<int, int> steps;
  final Set<int> demoStepDays;
  // Elf Mystic
  final List<int> fastWindows;
  // Sprig
  final Map<int, double> fiberG;
  final Map<int, int> veggies;
  final Set<int> plantDays;
  final int fiberGoalG, veggieGoal;
  // Puff
  final int sipIntervalMin;
  // Nib
  final List<MealCombo> combos;
  final List<PrepItem> prep;
  // Glim (minutes after midnight)
  final int cutoffMin, windDownMin;
  final Map<int, int> windDownDone; // day → bitmask of checklist items
  // Mage
  final int whatIfKcal;

  const SkillState({
    this.recoveryDays = const {},
    this.recoveryBoostPct = 10,
    this.sleepHours = const {},
    this.profiles = const [],
    this.activeProfileId,
    this.cheats = const {},
    this.steps = const {},
    this.demoStepDays = const {},
    this.fastWindows = const [],
    this.fiberG = const {},
    this.veggies = const {},
    this.plantDays = const {},
    this.fiberGoalG = 30,
    this.veggieGoal = 5,
    this.sipIntervalMin = 60,
    this.combos = const [],
    this.prep = const [],
    this.cutoffMin = 20 * 60,
    this.windDownMin = 21 * 60 + 30,
    this.windDownDone = const {},
    this.whatIfKcal = 0,
  });

  GoalProfile? get activeProfile => profiles.where((p) => p.id == activeProfileId).firstOrNull;

  SkillState copyWith({
    Set<int>? recoveryDays,
    int? recoveryBoostPct,
    Map<int, double>? sleepHours,
    List<GoalProfile>? profiles,
    String? Function()? activeProfileId,
    Map<int, int>? cheats,
    Map<int, int>? steps,
    Set<int>? demoStepDays,
    List<int>? fastWindows,
    Map<int, double>? fiberG,
    Map<int, int>? veggies,
    Set<int>? plantDays,
    int? fiberGoalG,
    int? veggieGoal,
    int? sipIntervalMin,
    List<MealCombo>? combos,
    List<PrepItem>? prep,
    int? cutoffMin,
    int? windDownMin,
    Map<int, int>? windDownDone,
    int? whatIfKcal,
  }) =>
      SkillState(
        recoveryDays: recoveryDays ?? this.recoveryDays,
        recoveryBoostPct: recoveryBoostPct ?? this.recoveryBoostPct,
        sleepHours: sleepHours ?? this.sleepHours,
        profiles: profiles ?? this.profiles,
        activeProfileId: activeProfileId != null ? activeProfileId() : this.activeProfileId,
        cheats: cheats ?? this.cheats,
        steps: steps ?? this.steps,
        demoStepDays: demoStepDays ?? this.demoStepDays,
        fastWindows: fastWindows ?? this.fastWindows,
        fiberG: fiberG ?? this.fiberG,
        veggies: veggies ?? this.veggies,
        plantDays: plantDays ?? this.plantDays,
        fiberGoalG: fiberGoalG ?? this.fiberGoalG,
        veggieGoal: veggieGoal ?? this.veggieGoal,
        sipIntervalMin: sipIntervalMin ?? this.sipIntervalMin,
        combos: combos ?? this.combos,
        prep: prep ?? this.prep,
        cutoffMin: cutoffMin ?? this.cutoffMin,
        windDownMin: windDownMin ?? this.windDownMin,
        windDownDone: windDownDone ?? this.windDownDone,
        whatIfKcal: whatIfKcal ?? this.whatIfKcal,
      );

  static Map<String, Object?> _im(Map<int, num> m) => {for (final e in m.entries) '${e.key}': e.value};
  static Map<int, T> _mi<T>(Object? o, T Function(num) f) =>
      o is Map ? {for (final e in o.entries) int.parse('${e.key}'): f(e.value as num)} : <int, T>{};
  static Set<int> _si(Object? o) => o is List ? {for (final x in o) (x as num).toInt()} : <int>{};

  Map<String, Object?> toJson() => {
        'recoveryDays': recoveryDays.toList(),
        'recoveryBoostPct': recoveryBoostPct,
        'sleepHours': _im(sleepHours),
        'profiles': [for (final p in profiles) p.toJson()],
        'activeProfileId': activeProfileId,
        'cheats': _im(cheats),
        'steps': _im(steps),
        'demoStepDays': demoStepDays.toList(),
        'fastWindows': fastWindows,
        'fiberG': _im(fiberG),
        'veggies': _im(veggies),
        'plantDays': plantDays.toList(),
        'fiberGoalG': fiberGoalG,
        'veggieGoal': veggieGoal,
        'sipIntervalMin': sipIntervalMin,
        'combos': [for (final c in combos) c.toJson()],
        'prep': [for (final p in prep) p.toJson()],
        'cutoffMin': cutoffMin,
        'windDownMin': windDownMin,
        'windDownDone': _im(windDownDone),
        'whatIfKcal': whatIfKcal,
      };

  static SkillState fromJson(Map o) {
    const d = SkillState();
    int i(String k, int def) => (o[k] as num?)?.toInt() ?? def;
    return SkillState(
      recoveryDays: _si(o['recoveryDays']),
      recoveryBoostPct: i('recoveryBoostPct', d.recoveryBoostPct),
      sleepHours: _mi(o['sleepHours'], (v) => v.toDouble()),
      profiles: [for (final p in (o['profiles'] as List? ?? const [])) GoalProfile.fromJson(p as Map)],
      activeProfileId: o['activeProfileId'] as String?,
      cheats: _mi(o['cheats'], (v) => v.toInt()),
      steps: _mi(o['steps'], (v) => v.toInt()),
      demoStepDays: _si(o['demoStepDays']),
      fastWindows: [for (final x in (o['fastWindows'] as List? ?? const [])) (x as num).toInt()],
      fiberG: _mi(o['fiberG'], (v) => v.toDouble()),
      veggies: _mi(o['veggies'], (v) => v.toInt()),
      plantDays: _si(o['plantDays']),
      fiberGoalG: i('fiberGoalG', d.fiberGoalG),
      veggieGoal: i('veggieGoal', d.veggieGoal),
      sipIntervalMin: i('sipIntervalMin', d.sipIntervalMin),
      combos: [for (final c in (o['combos'] as List? ?? const [])) MealCombo.fromJson(c as Map)],
      prep: [for (final p in (o['prep'] as List? ?? const [])) PrepItem.fromJson(p as Map)],
      cutoffMin: i('cutoffMin', d.cutoffMin),
      windDownMin: i('windDownMin', d.windDownMin),
      windDownDone: _mi(o['windDownDone'], (v) => v.toInt()),
      whatIfKcal: i('whatIfKcal', d.whatIfKcal),
    );
  }
}

class SkillStore {
  SkillStore(this._p);
  final SharedPreferences _p;
  static const key = 'companion_skills_v1';
  SkillState load() {
    final raw = _p.getString(key);
    if (raw == null) return const SkillState();
    try {
      return SkillState.fromJson(jsonDecode(raw) as Map);
    } catch (_) {
      return const SkillState();
    }
  }

  Future<void> save(SkillState s) => _p.setString(key, jsonEncode(s.toJson()));
}

// ---------------------------------------------------------------------------------------------------------------
// Targets

class DayTargets {
  final int kcal, proteinG, carbsG, fatG;
  /// Short notes on what changed the base targets (e.g. "Recovery +10%").
  final List<String> notes;
  const DayTargets(this.kcal, this.proteinG, this.carbsG, this.fatG, [this.notes = const []]);
}

/// Activity calories earned back from steps (~0.04 kcal/step), plus an active-day bonus at 10k steps.
const kActiveDaySteps = 10000;
const kActiveDayBonus = 75;
int stepKcal(int steps) => (steps * 0.04).round();
int activityKcal(int steps) => stepKcal(steps) + (steps >= kActiveDaySteps ? kActiveDayBonus : 0);

/// Deterministic on-device DEMO step count for a day (no step sensor or health API is connected).
int demoStepsFor(int day) => 4200 + ((day * 7919) % 8600);

/// The calorie + macro targets for [day], after the active skill's adjustments.
DayTargets targetsFor(UserSettings s, CompanionSkill? skill, SkillState st, int day) {
  var k = s.calorieGoal, p = s.proteinGoalG, c = s.carbsGoalG, f = s.fatGoalG;
  final notes = <String>[];
  switch (skill) {
    case CompanionSkill.goalProfiles:
      final g = st.activeProfile;
      if (g != null) {
        k = g.kcal;
        p = g.proteinG;
        c = g.carbsG;
        f = g.fatG;
        notes.add('${g.name} profile');
      }
    case CompanionSkill.recoveryMode when st.recoveryDays.contains(day):
      final extra = (k * st.recoveryBoostPct / 100).round();
      k += extra;
      c += (extra * 0.6 / 4).round();
      f += (extra * 0.4 / 9).round();
      notes.add('Recovery +${st.recoveryBoostPct}%');
    case CompanionSkill.trailblazer:
      final extra = activityKcal(st.steps[day] ?? 0);
      if (extra > 0) {
        k += extra;
        c += (extra * 0.6 / 4).round();
        f += (extra * 0.4 / 9).round();
        notes.add('+$extra kcal activity');
      }
    default:
      break;
  }
  return DayTargets(k, p, c, f, notes);
}

// ---------------------------------------------------------------------------------------------------------------
// Streaks (Knight shield, Healer relaxed days, Demon strict cap)

class StreakResult {
  final int streak;
  /// Days the Streak Shield covered.
  final List<int> shieldedDays;
  final bool shieldReady;
  /// When the next shield recharges (null when ready).
  final int? shieldReadyDay;
  const StreakResult(this.streak, {this.shieldedDays = const [], this.shieldReady = false, this.shieldReadyDay});
}

/// Same rules as `computeStreak` (count on-target days ending today, or yesterday while today is unlogged),
/// plus the skill modifiers: [relaxed] days always count, [strict] drops the 5% tolerance, [failDays] break
/// the streak (Hard Mode cheats), and with [shield] one missed day per 7 is saved.
StreakResult skillStreak({
  required Map<int, int> byDay,
  required int Function(int day) goalFor,
  required int today,
  bool shield = false,
  Set<int> relaxed = const {},
  bool strict = false,
  Set<int> failDays = const {},
  int? lookback,
}) {
  // Look back to the first logged (or relaxed) day so a long streak isn't capped; at most 10 years.
  final first = [...byDay.keys.where((d) => (byDay[d] ?? 0) > 0), ...relaxed].fold<int>(today, (a, d) => d < a ? d : a);
  lookback ??= (today - first).clamp(0, 3650);
  var streak = 0;
  int? lastShield;
  final shielded = <int>[];
  for (var d = today - lookback; d <= today; d++) {
    final cal = byDay[d] ?? 0;
    final g = goalFor(d);
    final ok = !failDays.contains(d) && (relaxed.contains(d) || (cal > 0 && cal <= (strict ? g : g * 1.05)));
    if (ok) {
      streak++;
      continue;
    }
    if (d == today && cal == 0 && !failDays.contains(d)) break; // today is still open
    if (shield && d < today && streak > 0 && (lastShield == null || d - lastShield >= 7)) {
      lastShield = d;
      shielded.add(d);
      continue; // the shield holds the streak (the missed day itself doesn't add to it)
    }
    streak = 0;
  }
  final ready = lastShield == null || today - lastShield >= 7;
  return StreakResult(streak, shieldedDays: shielded, shieldReady: shield && ready, shieldReadyDay: ready ? null : lastShield + 7);
}

/// Consecutive days in [days] ending today (or yesterday if today isn't in the set yet).
int consecutiveDays(Set<int> days, int today) {
  var d = days.contains(today) ? today : today - 1;
  var n = 0;
  while (days.contains(d)) {
    n++;
    d--;
  }
  return n;
}

// ---------------------------------------------------------------------------------------------------------------
// Mage: Insight Forecast (least-squares line through the weigh-ins)

class WeightForecast {
  /// kg per day from the trend (negative = losing).
  final double slopePerDay;
  /// Trend weight today.
  final double trendToday;
  /// Projected epoch day the goal is reached; null if the trend isn't heading there.
  final int? goalDay;
  final int points;
  const WeightForecast({required this.slopePerDay, required this.trendToday, required this.goalDay, required this.points});
  double get kgPerWeek => slopePerDay * 7;
}

const kKcalPerKg = 7700.0;

WeightForecast? forecastWeight(List<WeightEntry> weights, double goalKg, int today, {int kcalDelta = 0, int windowDays = 90}) {
  final pts = weights.where((w) => w.epochDay >= today - windowDays && w.epochDay <= today).toList();
  if (pts.map((w) => w.epochDay).toSet().length < 2) return null;
  final n = pts.length;
  final mx = pts.fold<double>(0, (a, w) => a + w.epochDay) / n;
  final my = pts.fold<double>(0, (a, w) => a + w.weightKg) / n;
  var sxy = 0.0, sxx = 0.0;
  for (final w in pts) {
    sxy += (w.epochDay - mx) * (w.weightKg - my);
    sxx += (w.epochDay - mx) * (w.epochDay - mx);
  }
  final b = sxx == 0 ? 0.0 : sxy / sxx;
  final slope = b + kcalDelta / kKcalPerKg; // eating more per day → slower loss / faster gain
  final trend = my + b * (today - mx);
  int? goalDay;
  if (goalKg > 0) {
    final gap = goalKg - trend;
    if (gap.abs() < 0.05) {
      goalDay = today;
    } else if (slope.abs() > 1e-5 && gap.sign == slope.sign) {
      final days = (gap / slope).ceil();
      if (days <= 3 * 365) goalDay = today + days;
    }
  }
  return WeightForecast(slopePerDay: slope, trendToday: trend, goalDay: goalDay, points: n);
}

// ---------------------------------------------------------------------------------------------------------------
// Goddess: Harmony Balance

enum Macro { protein, carbs, fat }

class MealIdea {
  final String name, serving;
  final int kcal;
  final double p, c, f;
  final int? recipeId;
  const MealIdea({required this.name, required this.serving, required this.kcal, required this.p, required this.c, required this.f, this.recipeId});
  factory MealIdea.food(FoodEntry e) =>
      MealIdea(name: e.name, serving: e.servingDescription, kcal: e.calories, p: e.proteinG, c: e.carbsG, f: e.fatG);
  factory MealIdea.recipe(RecipeWithIngredients r) => MealIdea(
      name: r.recipe.name,
      serving: '1 serving',
      kcal: r.caloriesPerServing,
      p: r.proteinPerServing,
      c: r.carbsPerServing,
      f: r.fatPerServing,
      recipeId: r.recipe.id);
}

class Harmony {
  final double remP, remC, remF;
  final int remKcal;
  /// Macro furthest from its goal (null = balanced or nothing left).
  final Macro? focus;
  final List<MealIdea> ideas;
  const Harmony({required this.remP, required this.remC, required this.remF, required this.remKcal, required this.focus, required this.ideas});
}

Harmony harmonize({
  required DayTargets t,
  required int kcal,
  required double p,
  required double c,
  required double f,
  List<MealIdea> candidates = const [],
  int maxIdeas = 3,
}) {
  final rp = math.max(0.0, t.proteinG - p), rc = math.max(0.0, t.carbsG - c), rf = math.max(0.0, t.fatG - f);
  final rk = t.kcal - kcal;
  double frac(double r, int g) => g <= 0 ? 0 : r / g;
  final fr = {Macro.protein: frac(rp, t.proteinG), Macro.carbs: frac(rc, t.carbsG), Macro.fat: frac(rf, t.fatG)};
  final top = fr.entries.reduce((a, b) => b.value > a.value ? b : a);
  final focus = rk <= 0 || top.value < 0.12 ? null : top.key;
  // Similarity between each idea's macro mix (in kcal) and what's left, favouring the focus macro.
  final want = [rp * 4 * (focus == Macro.protein ? 1.4 : 1), rc * 4 * (focus == Macro.carbs ? 1.4 : 1), rf * 9 * (focus == Macro.fat ? 1.4 : 1)];
  double cos(List<double> a, List<double> b) {
    final dot = a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    final na = math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]), nb = math.sqrt(b[0] * b[0] + b[1] * b[1] + b[2] * b[2]);
    return na == 0 || nb == 0 ? 0 : dot / (na * nb);
  }

  final seen = <String>{};
  final fits = [
    for (final m in candidates)
      if (rk > 0 && m.kcal > 0 && m.kcal <= rk * 1.05 && seen.add(m.name.toLowerCase())) m
  ]..sort((a, b) => cos([b.p * 4, b.c * 4, b.f * 9], want).compareTo(cos([a.p * 4, a.c * 4, a.f * 9], want)));
  return Harmony(remP: rp, remC: rc, remF: rf, remKcal: rk, focus: focus, ideas: fits.take(maxIdeas).toList());
}

// ---------------------------------------------------------------------------------------------------------------
// Ranger: Quick-Log Deck

class FavoriteFood {
  final FoodEntry entry;
  final int count;
  const FavoriteFood(this.entry, this.count);
}

/// Most-logged foods (by name), most frequent first, ties broken by recency.
List<FavoriteFood> topFoods(List<FoodEntry> recent, {int limit = 6}) {
  final by = <String, (FoodEntry, int)>{};
  for (final e in recent) {
    final k = e.name.trim().toLowerCase();
    if (k.isEmpty) continue;
    final cur = by[k];
    // `recent` is newest first, so the first one seen is the latest version.
    by[k] = cur == null ? (e, 1) : (cur.$1, cur.$2 + 1);
  }
  final list = [for (final v in by.values) FavoriteFood(v.$1, v.$2)];
  list.sort((a, b) {
    final c = b.count.compareTo(a.count);
    return c != 0 ? c : b.entry.createdAtMillis.compareTo(a.entry.createdAtMillis);
  });
  return list.take(limit).toList();
}

/// A logged copy of [e] scaled by [portion] for [day] / [meal].
FoodEntry scaledEntry(FoodEntry e, double portion, int day, MealType meal, int nowMillis) => FoodEntry(
      name: e.name,
      servingDescription: portion == 1 ? e.servingDescription : '${fmtNum(portion)} × ${e.servingDescription}',
      calories: (e.calories * portion).round(),
      proteinG: round1(e.proteinG * portion),
      carbsG: round1(e.carbsG * portion),
      fatG: round1(e.fatG * portion),
      mealType: meal,
      epochDay: day,
      createdAtMillis: nowMillis,
      source: EntrySource.manual,
    );

// ---------------------------------------------------------------------------------------------------------------
// Elf Mystic: fasting analytics

class FastStats {
  final int count, hitTarget;
  final double avgHours, longestHours;
  const FastStats(this.count, this.hitTarget, this.avgHours, this.longestHours);
  int get adherencePct => count == 0 ? 0 : (hitTarget * 100 / count).round();
}

FastStats fastStats(List<FastSession> completed, {int? sinceMillis}) {
  final fs = completed.where((f) => f.endMillis != null && (sinceMillis == null || f.startMillis >= sinceMillis)).toList();
  if (fs.isEmpty) return const FastStats(0, 0, 0, 0);
  final hours = [for (final f in fs) f.durationMillis() / 3600000];
  return FastStats(fs.length, fs.where((f) => f.reachedTarget()).length, hours.reduce((a, b) => a + b) / hours.length,
      hours.reduce(math.max));
}

String windowLabel(int fastHours) => '$fastHours:${24 - fastHours}';

// ---------------------------------------------------------------------------------------------------------------
// Puff: Light Day

/// Minutes until the next sip check-in (0 = due now).
int minutesToNextSip(int? lastSipMillis, int nowMillis, int intervalMin) {
  if (lastSipMillis == null) return 0;
  final next = lastSipMillis + intervalMin * 60000;
  return math.max(0, ((next - nowMillis) / 60000).ceil());
}

/// Where hydration should be by [hour] (spread evenly from 07:00 to 21:00).
int waterPaceMl(int goalMl, int hour, [int minute = 0]) {
  final t = ((hour + minute / 60) - 7) / 14;
  return (goalMl * t.clamp(0.0, 1.0)).round();
}

bool isLowCal(int kcal, {bool meal = true}) => kcal > 0 && kcal <= (meal ? 400 : 200);

// ---------------------------------------------------------------------------------------------------------------
// Glim: Night Guide

enum NightPhase { day, closingSoon, kitchenClosed, windDown }

NightPhase nightPhase(int minuteOfDay, int cutoffMin, int windDownMin) {
  if (minuteOfDay < 4 * 60) return NightPhase.windDown; // after midnight: still bedtime
  if (minuteOfDay >= windDownMin) return NightPhase.windDown;
  if (minuteOfDay >= cutoffMin) return NightPhase.kitchenClosed;
  if (minuteOfDay >= cutoffMin - 120) return NightPhase.closingSoon;
  return NightPhase.day;
}

String clockLabel(int minuteOfDay) =>
    '${(minuteOfDay ~/ 60).toString().padLeft(2, '0')}:${(minuteOfDay % 60).toString().padLeft(2, '0')}';

const kWindDownSteps = ['Kitchen closed', 'Screens dimmed', 'Water by the bed', "Tomorrow's plan checked"];
