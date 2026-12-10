import 'package:bitely/data/models.dart';
import 'package:bitely/data/settings.dart';
import 'package:bitely/services/companion.dart';
import 'package:bitely/services/insights.dart';
import 'package:bitely/services/skills.dart';
import 'package:bitely/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const base = UserSettings(calorieGoal: 2000, proteinGoalG: 120, carbsGoalG: 220, fatGoalG: 65, waterGoalMl: 2500);

FoodEntry food(String n, int k, {double p = 10, double c = 10, double f = 5, int day = 100, int at = 0}) => FoodEntry(
    name: n, servingDescription: '1 serving', calories: k, proteinG: p, carbsG: c, fatG: f, mealType: MealType.lunch,
    epochDay: day, createdAtMillis: at, source: EntrySource.manual);

void main() {
  group('Skill catalogue', () {
    test('13 skills, one unique skill per companion, in picker order', () {
      expect(CompanionSkill.values.length, 13);
      expect(CompanionSkill.values.map((k) => k.species).toSet().length, 13);
      expect([for (final sp in CompanionSpecies.pickerOrder) sp.skill.title], [
        'Streak Shield', 'Insight Forecast', 'Quick-Log Deck', 'Recovery Mode', 'Goal Profiles', 'Harmony Balance', 'Hard Mode',
        'Trailblazer', 'Moonlight Fasting', 'Green Streak', 'Light Day', 'Meal Stash', 'Night Guide',
      ]);
    });

    test('gating: only Pro with a chosen companion has an active skill', () {
      final knight = Companion.preset(CompanionSpecies.knight);
      expect(activeSkillFor(isPro: false, companion: knight), isNull);
      expect(activeSkillFor(isPro: true, companion: null), isNull);
      expect(activeSkillFor(isPro: true, companion: knight), CompanionSkill.streakShield);
      expect(activeSkillFor(isPro: true, companion: Companion.preset(CompanionSpecies.glim)), CompanionSkill.nightGuide);
    });
  });

  group('Providers: one active skill drives targets, free users get base', () {
    Future<ProviderContainer> make({required bool pro, CompanionSpecies? sp, SkillState st = const SkillState()}) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await base.copyWith(isPro: pro).save(prefs);
      if (sp != null) await CompanionStore(prefs).save(Companion.preset(sp));
      await SkillStore(prefs).save(st);
      final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
      addTearDown(c.dispose);
      return c;
    }

    final profiles = SkillState(profiles: GoalProfile.seeded(base), activeProfileId: 'cut');
    test('free user with a saved Goal Profile still sees base targets', () async {
      final c = await make(pro: false, sp: CompanionSpecies.god, st: profiles);
      expect(c.read(activeSkillProvider), isNull);
      expect(c.read(targetsProvider(100)).kcal, 2000);
    });
    test('Pro + God: the active profile drives the targets', () async {
      final c = await make(pro: true, sp: CompanionSpecies.god, st: profiles);
      expect(c.read(activeSkillProvider), CompanionSkill.goalProfiles);
      expect(c.read(targetsProvider(100)).kcal, 1700);
      expect(c.read(targetsProvider(100)).notes, ['Cut profile']);
    });
    test('switching companion switches the skill (profile no longer applies)', () async {
      final c = await make(pro: true, sp: CompanionSpecies.god, st: profiles);
      await c.read(companionProvider.notifier).set(Companion.preset(CompanionSpecies.knight));
      expect(c.read(activeSkillProvider), CompanionSkill.streakShield);
      expect(c.read(targetsProvider(100)).kcal, 2000);
    });
    test('skill state persists across restarts', () async {
      final c = await make(pro: true, sp: CompanionSpecies.demon);
      await c.read(skillStateProvider.notifier).update((x) => x.copyWith(cheats: {100: 2}));
      final again = SkillStore(c.read(prefsProvider)).load();
      expect(again.cheats[100], 2);
    });
  });

  group('Targets', () {
    test('Recovery Mode raises only the recovery day', () {
      const st = SkillState(recoveryDays: {100}, recoveryBoostPct: 10);
      final t = targetsFor(base, CompanionSkill.recoveryMode, st, 100);
      expect(t.kcal, 2200);
      expect(t.carbsG, greaterThan(220));
      expect(targetsFor(base, CompanionSkill.recoveryMode, st, 101).kcal, 2000);
      // Not applied when another skill is active.
      expect(targetsFor(base, CompanionSkill.hardMode, st, 100).kcal, 2000);
    });
    test('Trailblazer eats back step calories plus the active-day bonus', () {
      expect(activityKcal(5000), 200);
      expect(activityKcal(10000), 400 + kActiveDayBonus);
      final t = targetsFor(base, CompanionSkill.trailblazer, const SkillState(steps: {100: 10000}), 100);
      expect(t.kcal, 2000 + 475);
      expect(demoStepsFor(100), demoStepsFor(100)); // deterministic demo
      expect(demoStepsFor(100), inInclusiveRange(4200, 12800));
    });
  });

  group('Streaks', () {
    int g(int _) => 2000;
    test('matches computeStreak without modifiers', () {
      final by = {for (var d = 80; d <= 100; d++) d: d == 90 ? 2500 : 1800};
      for (final today in [95, 100, 101]) {
        expect(skillStreak(byDay: by, goalFor: g, today: today).streak, computeStreak(by, 2000, today));
      }
      final over = {...by, 100: 2600};
      expect(skillStreak(byDay: over, goalFor: g, today: 100).streak, computeStreak(over, 2000, 100));
    });
    test('Streak Shield saves one missed day per 7', () {
      final by = {for (var d = 80; d <= 100; d++) d: 1800}..remove(95);
      final plain = skillStreak(byDay: by, goalFor: g, today: 100);
      expect(plain.streak, 5);
      final r = skillStreak(byDay: by, goalFor: g, today: 100, shield: true);
      expect(r.streak, 20); // 80..94 + 96..100, day 95 held by the shield
      expect(r.shieldedDays, [95]);
      expect(r.shieldReady, isFalse);
      expect(r.shieldReadyDay, 102);
      // A second miss within 7 days breaks it.
      final two = {...by}..remove(98);
      expect(skillStreak(byDay: two, goalFor: g, today: 100, shield: true).streak, 2);
    });
    test('Recovery days count, Hard Mode is strict and cheats break it', () {
      final by = {for (var d = 90; d <= 100; d++) d: 1800, 97: 2050};
      expect(skillStreak(byDay: by, goalFor: g, today: 100).streak, 11); // within 5%
      expect(skillStreak(byDay: by, goalFor: g, today: 100, strict: true).streak, 3);
      expect(skillStreak(byDay: by, goalFor: g, today: 100, relaxed: {97}, strict: true).streak, 11);
      expect(skillStreak(byDay: by, goalFor: g, today: 100, failDays: {99}).streak, 1);
    });
    test('consecutive plant days', () {
      expect(consecutiveDays({97, 98, 99}, 100), 3);
      expect(consecutiveDays({97, 98, 99, 100}, 100), 4);
      expect(consecutiveDays({96, 98, 99}, 100), 2);
    });
  });

  group('Insight Forecast', () {
    final ws = [for (var i = 0; i < 5; i++) WeightEntry(epochDay: 80 + i * 5, weightKg: 70 - i * 0.5, createdAtMillis: 0)];
    test('linear regression projects the goal date', () {
      final f = forecastWeight(ws, 65, 100)!;
      expect(f.slopePerDay, closeTo(-0.1, 1e-9));
      expect(f.trendToday, closeTo(68, 1e-9));
      expect(f.goalDay, 130);
    });
    test('what-if: eating more pushes the date later, wrong direction gives none', () {
      final later = forecastWeight(ws, 65, 100, kcalDelta: 385)!;
      expect(later.goalDay, 160); // -0.1 + 0.05 kg/day
      expect(forecastWeight(ws, 65, 100, kcalDelta: 1000)!.goalDay, isNull);
      expect(forecastWeight(ws.take(1).toList(), 65, 100), isNull);
    });
  });

  group('Harmony, deck, stats, night, water', () {
    test('Harmony picks the macro furthest behind and fitting ideas', () {
      const t = DayTargets(2000, 150, 200, 60);
      final h = harmonize(t: t, kcal: 1200, p: 40, c: 160, f: 40, candidates: const [
        MealIdea(name: 'Chicken salad', serving: '1', kcal: 400, p: 45, c: 10, f: 15),
        MealIdea(name: 'Pasta', serving: '1', kcal: 650, p: 15, c: 110, f: 10),
        MealIdea(name: 'Giant pizza', serving: '1', kcal: 1400, p: 50, c: 150, f: 60),
      ]);
      expect(h.focus, Macro.protein);
      expect(h.remKcal, 800);
      expect(h.ideas.first.name, 'Chicken salad');
      expect(h.ideas.any((m) => m.name == 'Giant pizza'), isFalse);
    });
    test('Quick-Log Deck ranks by frequency then recency, portions scale', () {
      final recent = [food('Oats', 300, at: 9), food('Eggs', 200, at: 8), food('oats', 310, at: 5), food('Tea', 5, at: 7)];
      final top = topFoods(recent);
      expect(top.first.entry.name, 'Oats');
      expect(top.first.count, 2);
      expect(top[1].entry.name, 'Eggs');
      final e = scaledEntry(top.first.entry, 1.5, 101, MealType.snack, 1);
      expect(e.calories, 450);
      expect(e.servingDescription, '1.5 × 1 serving');
    });
    test('Moonlight fasting stats', () {
      const h = 3600000;
      final s = fastStats(const [
        FastSession(startMillis: 0, endMillis: 16 * h, targetHours: 16, presetLabel: '16:8'),
        FastSession(startMillis: 0, endMillis: 12 * h, targetHours: 16, presetLabel: '16:8'),
        FastSession(startMillis: 0, endMillis: 20 * h, targetHours: 18, presetLabel: '18:6'),
      ]);
      expect(s.count, 3);
      expect(s.avgHours, 16);
      expect(s.longestHours, 20);
      expect(s.adherencePct, 67);
      expect(windowLabel(15), '15:9');
    });
    test('Night Guide phases, Light Day sip timing and pace', () {
      expect(nightPhase(12 * 60, 20 * 60, 21 * 60 + 30), NightPhase.day);
      expect(nightPhase(19 * 60, 20 * 60, 21 * 60 + 30), NightPhase.closingSoon);
      expect(nightPhase(20 * 60 + 5, 20 * 60, 21 * 60 + 30), NightPhase.kitchenClosed);
      expect(nightPhase(23 * 60, 20 * 60, 21 * 60 + 30), NightPhase.windDown);
      expect(nightPhase(60, 20 * 60, 21 * 60 + 30), NightPhase.windDown);
      expect(minutesToNextSip(null, 0, 60), 0);
      expect(minutesToNextSip(0, 20 * 60000, 60), 40);
      expect(waterPaceMl(2800, 14), 1400);
      expect(isLowCal(350), isTrue);
      expect(isLowCal(250, meal: false), isFalse);
    });
    test('SkillState JSON round trip', () {
      final st = SkillState(
        recoveryDays: {1, 2},
        sleepHours: {1: 7.5},
        profiles: GoalProfile.seeded(base),
        activeProfileId: 'bulk',
        cheats: {3: 1},
        steps: {4: 9000},
        demoStepDays: {4},
        fastWindows: [14, 20],
        fiberG: {5: 25},
        veggies: {5: 4},
        plantDays: {5},
        combos: [MealCombo('Brekkie', [ComboItem.of(food('Oats', 300))])],
        prep: const [PrepItem('Cook rice', 7, done: true)],
        cutoffMin: 19 * 60,
        windDownDone: {5: 3},
        whatIfKcal: -200,
      );
      final back = SkillState.fromJson(st.toJson());
      expect(back.toJson(), st.toJson());
      expect(back.activeProfile?.name, 'Bulk');
      expect(back.combos.single.kcal, 300);
    });
  });
}
