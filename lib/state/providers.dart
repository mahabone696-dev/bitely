import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/database.dart';
import '../data/profile_vault.dart';
import '../data/secrets.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../services/auth.dart';
import '../services/barcode.dart';
import '../services/billing.dart';
import '../services/food_ai.dart';
import '../services/companion.dart';
import '../services/insights.dart';
import '../services/recipe_import.dart';
import '../services/skills.dart';
import '../services/scan_gate.dart';

/// Overridden in main() / tests once the database is open.
final databaseProvider = Provider<AppDatabase>((ref) => throw UnimplementedError('databaseProvider not overridden'));
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('prefsProvider not overridden'));

/// Where API keys are kept. main() overrides this with the platform keystore; tests get an in-memory store.
final secretStoreProvider = Provider<SecretStore>((ref) => MemorySecretStore());

/// Secrets read from [secretStoreProvider] before the first frame (the store is async, settings are read sync).
final initialSecretsProvider = Provider<Map<String, String>>((ref) => const {});

class SettingsController extends Notifier<UserSettings> {
  @override
  UserSettings build() {
    final p = ref.watch(prefsProvider);
    final s = UserSettings.load(p);
    // Keys still in SharedPreferences (older builds, or written by tests) win once and are moved to the secret store.
    final legacy = {
      for (final k in UserSettings.secretKeys)
        if ((p.getString(k) ?? '').isNotEmpty) k: p.getString(k)!,
    };
    if (legacy.isNotEmpty) {
      Future.microtask(() => _migrateSecrets(p, legacy));
      return s;
    }
    final sec = ref.read(initialSecretsProvider);
    return s.copyWith(aiApiKey: sec['aiApiKey'] ?? s.aiApiKey, aiImageApiKey: sec['aiImageApiKey'] ?? s.aiImageApiKey);
  }

  Future<void> _migrateSecrets(SharedPreferences p, Map<String, String> legacy) async {
    final store = ref.read(secretStoreProvider);
    try {
      for (final e in legacy.entries) {
        await store.write(e.key, e.value);
      }
      for (final k in legacy.keys) {
        await p.remove(k);
      }
    } catch (_) {
      // Keystore unavailable: keep them where they were rather than lose them.
    }
  }

  Future<void> update(UserSettings Function(UserSettings) transform) async {
    final prev = state;
    final next = transform(state);
    state = next;
    await next.save(ref.read(prefsProvider), secrets: false);
    final store = ref.read(secretStoreProvider);
    if (next.aiApiKey != prev.aiApiKey) await store.write('aiApiKey', next.aiApiKey.trim());
    if (next.aiImageApiKey != prev.aiImageApiKey) await store.write('aiImageApiKey', next.aiImageApiKey.trim());
  }

  /// Switches whose data and profile are live. Data rows are scoped by owner in the database; the profile keys in
  /// SharedPreferences are swapped through the [ProfileVault]. With [claim], the current owner's data and profile are
  /// handed to [newOwner] instead (a guest who creates an account keeps what they logged).
  Future<void> _switchTo(int newOwner, UserSettings Function(UserSettings) session, {bool claim = false}) async {
    final p = ref.read(prefsProvider);
    final vault = ProfileVault(p);
    final old = state.owner;
    if (claim && old != newOwner) {
      await ref.read(databaseProvider).reassignOwner(old, newOwner);
      await vault.forget(old);
    } else {
      await vault.switchOwner(old, newOwner);
    }
    // Re-read the (possibly swapped) profile; device settings and the in-memory API keys carry over.
    final fresh = UserSettings.load(p).copyWith(aiApiKey: state.aiApiKey, aiImageApiKey: state.aiImageApiKey);
    await update((_) => session(fresh));
  }

  Future<void> continueAsGuest() => _switchTo(AppDatabase.guestOwner,
      (s) => s.copyWith(isGuest: true, userId: -1, userName: 'Guest', userEmail: '', onboardingSeen: true));

  Future<void> signOut() =>
      _switchTo(AppDatabase.noOwner, (s) => s.copyWith(isGuest: false, userId: -1, userName: '', userEmail: ''));

  Future<void> startSession(UserAccount a) async {
    // A guest creating a brand-new account brings their log along. Signing in to an existing account does not merge.
    final claim = state.isGuest &&
        !ProfileVault(ref.read(prefsProvider)).hasProfile(a.id) &&
        !await ref.read(databaseProvider).hasData(a.id);
    await _switchTo(a.id,
        (s) => s.copyWith(userId: a.id, isGuest: false, userName: a.name, userEmail: a.email, onboardingSeen: true),
        claim: claim);
  }

  /// Deletes the signed-in account, its data and profile from this device, then signs out.
  Future<void> deleteAccount() async {
    final id = state.userId;
    if (id < 0) return;
    final db = ref.read(databaseProvider);
    await db.deleteOwnerData(id);
    await UserRepository(db).delete(id);
    await signOut();
    await ProfileVault(ref.read(prefsProvider)).forget(id);
  }
}

final settingsProvider = NotifierProvider<SettingsController, UserSettings>(SettingsController.new);

/// Pro right now. Store builds also check that the store confirmed the subscription recently (see billing.dart).
final isProProvider = Provider<bool>(
    (ref) => ref.watch(settingsProvider.select((s) => s.proActiveAt(DateTime.now().millisecondsSinceEpoch))));

/// Whose rows the repositories read and write (account id, guest, or nobody). Changing it rebuilds every repository
/// and live query below, so the whole app switches person at once.
final ownerProvider = Provider<int>((ref) => ref.watch(settingsProvider.select((s) => s.owner)));

// Repositories
final foodRepoProvider = Provider((ref) => FoodRepository(ref.watch(databaseProvider), owner: ref.watch(ownerProvider)));
final fastRepoProvider = Provider((ref) => FastRepository(ref.watch(databaseProvider), owner: ref.watch(ownerProvider)));
final waterRepoProvider = Provider((ref) => WaterRepository(ref.watch(databaseProvider), owner: ref.watch(ownerProvider)));
final weightRepoProvider = Provider((ref) => WeightRepository(ref.watch(databaseProvider), owner: ref.watch(ownerProvider)));
final recipeRepoProvider = Provider((ref) => RecipeRepository(ref.watch(databaseProvider), owner: ref.watch(ownerProvider)));
final planRepoProvider = Provider((ref) => MealPlanRepository(ref.watch(databaseProvider), owner: ref.watch(ownerProvider)));
final userRepoProvider = Provider((ref) => UserRepository(ref.watch(databaseProvider)));

// Services
final authProvider = Provider((ref) =>
    AuthService(ref.watch(userRepoProvider), (a) => ref.read(settingsProvider.notifier).startSession(a)));

/// Store builds (release, or `--dart-define=BITELY_BILLING=store`) use Google Play / App Store billing; debug builds and
/// tests use the local simulator.
final billingProvider = Provider<BillingService>((ref) {
  UserSettings read() => ref.read(settingsProvider);
  Future<void> update(UserSettings Function(UserSettings) t) => ref.read(settingsProvider.notifier).update(t);
  if (!useStoreBilling) return MockBillingService(read, update);
  final store = StoreBillingService(read, update);
  ref.onDispose(store.dispose);
  store.start();
  return store;
});

final mockEstimatorProvider = Provider((ref) => MockFoodEstimator());

/// HTTP client for the real AI calls (null = a default client). Overridden with a mock client in tests so no real
/// request is ever made.
final aiHttpClientProvider = Provider<http.Client?>((ref) => null);

/// Real vision model when configured (key or self-hosted base URL), otherwise the offline demo mock.
final estimatorProvider = Provider<FoodEstimator>((ref) {
  final s = ref.watch(settingsProvider);
  if (!s.aiConfigured) return ref.watch(mockEstimatorProvider);
  return RemoteFoodEstimator(baseUrl: s.aiBaseUrl, model: s.aiModel, apiKey: s.aiApiKey, client: ref.watch(aiHttpClientProvider));
});
final barcodeProvider = Provider((ref) => BarcodeLookup());
final recipeImporterProvider = Provider((ref) => RecipeImporter());

// Live queries
final todayProvider = Provider<int>((ref) => todayEpochDay());
final entriesForDayProvider =
    StreamProvider.family<List<FoodEntry>, int>((ref, day) => ref.watch(foodRepoProvider).entriesForDay(day));
final recentEntriesProvider = StreamProvider<List<FoodEntry>>((ref) => ref.watch(foodRepoProvider).recentEntries());
final dailyTotalsProvider = StreamProvider<List<DayTotals>>((ref) => ref.watch(foodRepoProvider).dailyTotals());
final recentFoodsProvider = StreamProvider<List<FoodEntry>>((ref) => ref.watch(foodRepoProvider).recentFoods());
final activeFastProvider = StreamProvider<FastSession?>((ref) => ref.watch(fastRepoProvider).active());
final completedFastsProvider = StreamProvider<List<FastSession>>((ref) => ref.watch(fastRepoProvider).completed());
final waterForDayProvider =
    StreamProvider.family<List<WaterLog>, int>((ref, day) => ref.watch(waterRepoProvider).forDay(day));
final waterTotalsProvider =
    StreamProvider.family<List<DayWater>, int>((ref, from) => ref.watch(waterRepoProvider).dailyTotals(from));
final weightsProvider = StreamProvider<List<WeightEntry>>((ref) => ref.watch(weightRepoProvider).all());
final recipesProvider = StreamProvider<List<RecipeWithIngredients>>((ref) => ref.watch(recipeRepoProvider).all());
final recipeProvider =
    StreamProvider.family<RecipeWithIngredients?, int>((ref, id) => ref.watch(recipeRepoProvider).byId(id));
final planRangeProvider = StreamProvider.family<List<MealPlanItem>, (int, int)>(
    (ref, r) => ref.watch(planRepoProvider).range(r.$1, r.$2));

/// Wall-clock ticker for live timers (fasting). Overridable in tests.
final nowProvider = StreamProvider<int>((ref) async* {
  yield DateTime.now().millisecondsSinceEpoch;
  yield* Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now().millisecondsSinceEpoch);
});

// Companion (Pro)
final companionStoreProvider = Provider((ref) => CompanionStore(ref.watch(prefsProvider)));

class CompanionController extends Notifier<Companion?> {
  @override
  Companion? build() {
    ref.watch(ownerProvider); // reload when another person signs in (their companion was swapped in by ProfileVault)
    return ref.watch(companionStoreProvider).load();
  }

  Future<void> set(Companion? c) async {
    state = c;
    await ref.read(companionStoreProvider).save(c);
  }

  Future<void> rename(String name) async {
    final c = state;
    if (c != null && name.trim().isNotEmpty) await set(c.copyWith(name: name.trim()));
  }
}

final companionProvider = NotifierProvider<CompanionController, Companion?>(CompanionController.new);

final mockCompanionGeneratorProvider = Provider((ref) => MockCompanionGenerator());

/// Real image model when AI is configured in Settings, otherwise the on-device demo.
final companionGeneratorProvider = Provider<CompanionGenerator>((ref) {
  final s = ref.watch(settingsProvider);
  if (!s.imageConfigured) return ref.watch(mockCompanionGeneratorProvider);
  return RemoteCompanionGenerator(baseUrl: s.imageBaseUrl, apiKey: s.imageApiKey, model: s.aiImageModel, client: ref.watch(aiHttpClientProvider));
});

/// Wall clock for time-of-day features (Night Guide, Light Day). Overridable in tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

// Companion Skills (Pro). One skill is active: the chosen companion's.
final skillStoreProvider = Provider((ref) => SkillStore(ref.watch(prefsProvider)));

class SkillController extends Notifier<SkillState> {
  @override
  SkillState build() {
    ref.watch(ownerProvider); // per-person skill data, see ProfileVault
    return ref.watch(skillStoreProvider).load();
  }

  Future<void> update(SkillState Function(SkillState) t) async {
    state = t(state);
    await ref.read(skillStoreProvider).save(state);
  }
}

final skillStateProvider = NotifierProvider<SkillController, SkillState>(SkillController.new);

/// The active skill, or null for free users / no companion chosen.
final activeSkillProvider = Provider<CompanionSkill?>(
    (ref) => activeSkillFor(isPro: ref.watch(isProProvider), companion: ref.watch(companionProvider)));

/// Calorie + macro targets for a day after the active skill's adjustments (Goal Profiles, Recovery, Trailblazer).
final targetsProvider = Provider.family<DayTargets, int>((ref, day) =>
    targetsFor(ref.watch(settingsProvider), ref.watch(activeSkillProvider), ref.watch(skillStateProvider), day));

/// Streak with the active skill's rules (Streak Shield, Recovery Mode, Hard Mode).
final streakInfoProvider = Provider<StreakResult>((ref) {
  final totals = ref.watch(dailyTotalsProvider).value ?? const <DayTotals>[];
  final s = ref.watch(settingsProvider);
  final skill = ref.watch(activeSkillProvider);
  final st = ref.watch(skillStateProvider);
  final today = todayEpochDay();
  final by = {for (final t in totals) t.epochDay: t.calories};
  if (skill == null) return StreakResult(computeStreak(by, s.calorieGoal, today));
  return skillStreak(
    byDay: by,
    goalFor: (d) => targetsFor(s, skill, st, d).kcal,
    today: today,
    shield: skill == CompanionSkill.streakShield,
    relaxed: skill == CompanionSkill.recoveryMode ? st.recoveryDays : const {},
    strict: skill == CompanionSkill.hardMode,
  );
});

/// Current on-target streak (days), for the companion.
final streakProvider = Provider<int>((ref) => ref.watch(streakInfoProvider).streak);

// Photo food scan gating (camera + gallery): one silent free lifetime scan for free users; Pro is unlimited.
final scanGateStoreProvider = Provider((ref) => ScanGateStore(ref.watch(prefsProvider)));

class FreeScanController extends Notifier<bool> {
  @override
  bool build() => ref.watch(scanGateStoreProvider).freeScanUsed;

  /// Called when a free user's photo scan (camera or gallery) produced a result.
  Future<void> markUsed() async {
    state = true;
    await ref.read(scanGateStoreProvider).markFreeScanUsed();
  }
}

final freeScanUsedProvider = NotifierProvider<FreeScanController, bool>(FreeScanController.new);

/// Whether a new photo scan (camera or gallery) may start right now.
final photoScanAllowedProvider =
    Provider<bool>((ref) => photoScanAllowed(isPro: ref.watch(isProProvider), freeScanUsed: ref.watch(freeScanUsedProvider)));

/// Camera / gallery picker for food photos. Overridable in tests.
typedef PhotoPicker = Future<Uint8List?> Function(ImageSource source);

Future<Uint8List?> _platformPicker(ImageSource src) async {
  final x = await ImagePicker().pickImage(source: src, maxWidth: 2048, maxHeight: 2048, imageQuality: 92);
  return x?.readAsBytes();
}

final photoPickerProvider = Provider<PhotoPicker>((ref) => _platformPicker);
