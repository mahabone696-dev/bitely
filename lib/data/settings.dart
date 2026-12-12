import 'package:shared_preferences/shared_preferences.dart';

/// AI defaults: Google Gemini through its OpenAI-compatible endpoint (free-tier text/vision models), so a user only has to
/// paste a key. The release build ships NO key: kAiKey is empty unless a developer passes
/// `--dart-define=BITELY_AI_KEY=...` to their own debug run. Users enter their key in Settings → AI (stored on-device).
const kGeminiBaseUrl = 'https://generativelanguage.googleapis.com/v1beta/openai/';
const kOpenAiBaseUrl = 'https://api.openai.com/v1';

/// Vision model for photo → calories. `gemini-2.5-flash` is deprecated (auto-routed to gemini-3.5-flash-lite since
/// 1 Dec 2026); `gemini-3.8-flash` is the current Flash model and is free of charge on the Gemini API free tier.
const kGeminiVisionModel = 'gemini-3.8-flash';

/// Image model for companion portraits. Gemini image generation is PAID (no free tier on the API).
/// `gemini-2.5-flash-image` is deprecated (shutdown 2027-03-15); `gemini-3.1-flash-lite-image` is the cheapest current one.
const kGeminiImageModel = 'gemini-3.1-flash-lite-image';

const kAiBaseUrl = String.fromEnvironment('BITELY_AI_BASE_URL', defaultValue: kGeminiBaseUrl);
const kAiModel = String.fromEnvironment('BITELY_AI_MODEL', defaultValue: kGeminiVisionModel);
const kAiKey = String.fromEnvironment('BITELY_AI_KEY');

/// Image model for the real selfie → companion path.
const kImageModel = String.fromEnvironment('BITELY_IMAGE_MODEL', defaultValue: kGeminiImageModel);

/// Hosts that always need a key (a custom/self-hosted URL may run without one).
bool isGeminiUrl(String url) => url.contains('generativelanguage.googleapis.com');
bool isOpenAiUrl(String url) => url.contains('api.openai.com');
bool aiHostNeedsKey(String url) =>
    isGeminiUrl(url) || isOpenAiUrl(url) || url.contains('aistudio.google.com') || url.contains('ai.google.dev');

/// Everything the user configures, persisted in SharedPreferences (mirrors native UserSettings).
class UserSettings {
  final int calorieGoal, proteinGoalG, carbsGoalG, fatGoalG, waterGoalMl;
  final double weightGoalKg;
  final String aiBaseUrl, aiModel, aiApiKey;
  /// Image generation can use its own endpoint/key/model; empty base URL / key = reuse the main ones.
  final String aiImageModel, aiImageBaseUrl, aiImageApiKey;
  final bool forceMock;
  // session / onboarding
  final bool onboardingSeen;
  final int userId; // -1 = nobody
  final bool isGuest;
  final String userName, userEmail;
  // body profile (always stored metric)
  final bool goalsConfigured;
  final String sex; // male | female
  final int birthYear;
  final double heightCm, weightKg;
  final int activity;
  final String direction; // lose | maintain | gain
  final double rateKgPerWeek;
  final bool imperial;
  // subscription (local; see services/billing.dart)
  final bool isPro;
  final String proPlan;
  final int proSinceMillis, trialEndsMillis;
  /// Store builds: Pro stays on until this time unless the store re-confirms the subscription (0 = no expiry, mock
  /// builds). Each confirmed purchase / restore pushes it forward, so Pro survives being offline for a while but
  /// lapses once a subscription is cancelled and no longer restorable.
  final int proValidUntilMillis;

  const UserSettings({
    this.calorieGoal = 2000,
    this.proteinGoalG = 120,
    this.carbsGoalG = 220,
    this.fatGoalG = 65,
    this.waterGoalMl = 2500,
    this.weightGoalKg = 0,
    this.aiBaseUrl = kAiBaseUrl,
    this.aiModel = kAiModel,
    this.aiApiKey = kAiKey,
    this.aiImageModel = kImageModel,
    this.aiImageBaseUrl = '',
    this.aiImageApiKey = '',
    this.forceMock = false,
    this.onboardingSeen = false,
    this.userId = -1,
    this.isGuest = false,
    this.userName = '',
    this.userEmail = '',
    this.goalsConfigured = false,
    this.sex = '',
    this.birthYear = 0,
    this.heightCm = 0,
    this.weightKg = 0,
    this.activity = 1,
    this.direction = 'lose',
    this.rateKgPerWeek = 0.5,
    this.imperial = false,
    this.isPro = false,
    this.proPlan = '',
    this.proSinceMillis = 0,
    this.trialEndsMillis = 0,
    this.proValidUntilMillis = 0,
  });

  /// Pro right now: purchased and, for store builds, confirmed recently enough.
  bool proActiveAt(int nowMillis) => isPro && (proValidUntilMillis == 0 || nowMillis < proValidUntilMillis);

  /// Whose data is shown: the account id, the guest, or nobody (see AppDatabase.guestOwner / noOwner).
  int get owner => userId >= 0 ? userId : (isGuest ? 0 : -1);

  bool get signedIn => userId >= 0 || isGuest;
  static bool _ready(String url, String key, String model) =>
      url.trim().isNotEmpty && model.trim().isNotEmpty && (key.trim().isNotEmpty || !aiHostNeedsKey(url));

  /// Effective image endpoint/key (fall back to the main ones).
  String get imageBaseUrl => aiImageBaseUrl.trim().isEmpty ? aiBaseUrl : aiImageBaseUrl;
  String get imageApiKey => aiImageApiKey.trim().isEmpty ? aiApiKey : aiImageApiKey;

  /// Real photo→calorie path is on (otherwise the "Demo" mock runs). The stock OpenAI host needs a key; a custom
  /// base URL (self-hosted / gateway) may run without one. Same for the Gemini host.
  bool get aiConfigured => !forceMock && _ready(aiBaseUrl, aiApiKey, aiModel);

  /// Real selfie→portrait path is on (otherwise the on-device "Demo" companion picker runs).
  bool get imageConfigured => !forceMock && _ready(imageBaseUrl, imageApiKey, aiImageModel);

  UserSettings copyWith({
    int? calorieGoal, int? proteinGoalG, int? carbsGoalG, int? fatGoalG, int? waterGoalMl, double? weightGoalKg,
    String? aiBaseUrl, String? aiModel, String? aiApiKey, String? aiImageModel, String? aiImageBaseUrl, String? aiImageApiKey, bool? forceMock,
    bool? onboardingSeen, int? userId, bool? isGuest, String? userName, String? userEmail,
    bool? goalsConfigured, String? sex, int? birthYear, double? heightCm, double? weightKg, int? activity,
    String? direction, double? rateKgPerWeek, bool? imperial,
    bool? isPro, String? proPlan, int? proSinceMillis, int? trialEndsMillis, int? proValidUntilMillis,
  }) =>
      UserSettings(
        calorieGoal: calorieGoal ?? this.calorieGoal,
        proteinGoalG: proteinGoalG ?? this.proteinGoalG,
        carbsGoalG: carbsGoalG ?? this.carbsGoalG,
        fatGoalG: fatGoalG ?? this.fatGoalG,
        waterGoalMl: waterGoalMl ?? this.waterGoalMl,
        weightGoalKg: weightGoalKg ?? this.weightGoalKg,
        aiBaseUrl: aiBaseUrl ?? this.aiBaseUrl,
        aiModel: aiModel ?? this.aiModel,
        aiApiKey: aiApiKey ?? this.aiApiKey,
        aiImageModel: aiImageModel ?? this.aiImageModel,
        aiImageBaseUrl: aiImageBaseUrl ?? this.aiImageBaseUrl,
        aiImageApiKey: aiImageApiKey ?? this.aiImageApiKey,
        forceMock: forceMock ?? this.forceMock,
        onboardingSeen: onboardingSeen ?? this.onboardingSeen,
        userId: userId ?? this.userId,
        isGuest: isGuest ?? this.isGuest,
        userName: userName ?? this.userName,
        userEmail: userEmail ?? this.userEmail,
        goalsConfigured: goalsConfigured ?? this.goalsConfigured,
        sex: sex ?? this.sex,
        birthYear: birthYear ?? this.birthYear,
        heightCm: heightCm ?? this.heightCm,
        weightKg: weightKg ?? this.weightKg,
        activity: activity ?? this.activity,
        direction: direction ?? this.direction,
        rateKgPerWeek: rateKgPerWeek ?? this.rateKgPerWeek,
        imperial: imperial ?? this.imperial,
        isPro: isPro ?? this.isPro,
        proPlan: proPlan ?? this.proPlan,
        proSinceMillis: proSinceMillis ?? this.proSinceMillis,
        trialEndsMillis: trialEndsMillis ?? this.trialEndsMillis,
        proValidUntilMillis: proValidUntilMillis ?? this.proValidUntilMillis,
      );

  static UserSettings load(SharedPreferences p) {
    const d = UserSettings();
    // Older builds defaulted to OpenAI and saved those untouched defaults to disk. The first time this build loads such
    // settings (marker absent, no key ever entered, values exactly the old OpenAI defaults), use the Gemini defaults.
    final legacyOpenAiDefaults = !(p.getBool('aiDefaultsV2') ?? false) &&
        (p.getString('aiApiKey') ?? '').isEmpty &&
        (p.getString('aiImageApiKey') ?? '').isEmpty &&
        p.getString('aiBaseUrl') == kOpenAiBaseUrl &&
        const {'gpt-4o', 'gpt-4o-mini'}.contains(p.getString('aiModel')) &&
        const {'gpt-image-1', null}.contains(p.getString('aiImageModel') ?? p.getString('companion_image_model')) &&
        (p.getString('aiImageBaseUrl') ?? '').isEmpty;
    return UserSettings(
      calorieGoal: p.getInt('calorieGoal') ?? d.calorieGoal,
      proteinGoalG: p.getInt('proteinGoalG') ?? d.proteinGoalG,
      carbsGoalG: p.getInt('carbsGoalG') ?? d.carbsGoalG,
      fatGoalG: p.getInt('fatGoalG') ?? d.fatGoalG,
      waterGoalMl: p.getInt('waterGoalMl') ?? d.waterGoalMl,
      weightGoalKg: p.getDouble('weightGoalKg') ?? d.weightGoalKg,
      aiBaseUrl: legacyOpenAiDefaults ? d.aiBaseUrl : (p.getString('aiBaseUrl') ?? d.aiBaseUrl),
      aiModel: legacyOpenAiDefaults ? d.aiModel : (p.getString('aiModel') ?? d.aiModel),
      aiApiKey: p.getString('aiApiKey') ?? d.aiApiKey,
      // companion_image_model: where the image model lived before it moved into Settings → AI
      aiImageModel: legacyOpenAiDefaults ? d.aiImageModel : (p.getString('aiImageModel') ?? p.getString('companion_image_model') ?? d.aiImageModel),
      aiImageBaseUrl: p.getString('aiImageBaseUrl') ?? d.aiImageBaseUrl,
      aiImageApiKey: p.getString('aiImageApiKey') ?? d.aiImageApiKey,
      forceMock: p.getBool('forceMock') ?? d.forceMock,
      onboardingSeen: p.getBool('onboardingSeen') ?? d.onboardingSeen,
      userId: p.getInt('userId') ?? d.userId,
      isGuest: p.getBool('isGuest') ?? d.isGuest,
      userName: p.getString('userName') ?? d.userName,
      userEmail: p.getString('userEmail') ?? d.userEmail,
      goalsConfigured: p.getBool('goalsConfigured') ?? d.goalsConfigured,
      sex: p.getString('sex') ?? d.sex,
      birthYear: p.getInt('birthYear') ?? d.birthYear,
      heightCm: p.getDouble('heightCm') ?? d.heightCm,
      weightKg: p.getDouble('weightKg') ?? d.weightKg,
      activity: p.getInt('activity') ?? d.activity,
      direction: p.getString('direction') ?? d.direction,
      rateKgPerWeek: p.getDouble('rateKgPerWeek') ?? d.rateKgPerWeek,
      imperial: p.getBool('imperial') ?? d.imperial,
      isPro: p.getBool('isPro') ?? d.isPro,
      proPlan: p.getString('proPlan') ?? d.proPlan,
      proSinceMillis: p.getInt('proSinceMillis') ?? d.proSinceMillis,
      trialEndsMillis: p.getInt('trialEndsMillis') ?? d.trialEndsMillis,
      proValidUntilMillis: p.getInt('proValidUntilMillis') ?? d.proValidUntilMillis,
    );
  }

  /// Keys holding API keys. The app keeps these in the platform keystore (see data/secrets.dart), not in
  /// SharedPreferences; [save] only writes them when [secrets] is true (tests and the one-time migration path).
  static const secretKeys = ['aiApiKey', 'aiImageApiKey'];

  /// Keys that belong to the signed-in person rather than the device (see data/profile_vault.dart).
  static const profileKeys = [
    'calorieGoal', 'proteinGoalG', 'carbsGoalG', 'fatGoalG', 'waterGoalMl', 'weightGoalKg', 'goalsConfigured', 'sex',
    'birthYear', 'heightCm', 'weightKg', 'activity', 'direction', 'rateKgPerWeek', 'imperial',
  ];

  Future<void> save(SharedPreferences p, {bool secrets = true}) async {
    await Future.wait([
      if (secrets) p.setString('aiApiKey', aiApiKey) else p.remove('aiApiKey'),
      if (secrets) p.setString('aiImageApiKey', aiImageApiKey) else p.remove('aiImageApiKey'),
      p.setInt('calorieGoal', calorieGoal),
      p.setInt('proteinGoalG', proteinGoalG),
      p.setInt('carbsGoalG', carbsGoalG),
      p.setInt('fatGoalG', fatGoalG),
      p.setInt('waterGoalMl', waterGoalMl),
      p.setDouble('weightGoalKg', weightGoalKg),
      p.setString('aiBaseUrl', aiBaseUrl),
      p.setString('aiModel', aiModel),
      p.setBool('aiDefaultsV2', true),
      p.setString('aiImageModel', aiImageModel),
      p.setString('aiImageBaseUrl', aiImageBaseUrl),
      p.setBool('forceMock', forceMock),
      p.setBool('onboardingSeen', onboardingSeen),
      p.setInt('userId', userId),
      p.setBool('isGuest', isGuest),
      p.setString('userName', userName),
      p.setString('userEmail', userEmail),
      p.setBool('goalsConfigured', goalsConfigured),
      p.setString('sex', sex),
      p.setInt('birthYear', birthYear),
      p.setDouble('heightCm', heightCm),
      p.setDouble('weightKg', weightKg),
      p.setInt('activity', activity),
      p.setString('direction', direction),
      p.setDouble('rateKgPerWeek', rateKgPerWeek),
      p.setBool('imperial', imperial),
      p.setBool('isPro', isPro),
      p.setString('proPlan', proPlan),
      p.setInt('proSinceMillis', proSinceMillis),
      p.setInt('trialEndsMillis', trialEndsMillis),
      p.setInt('proValidUntilMillis', proValidUntilMillis),
    ]);
  }
}
