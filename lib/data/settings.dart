import 'package:shared_preferences/shared_preferences.dart';

/// Build-time AI config (never commit a real key): flutter run --dart-define=BITELY_AI_KEY=...
const kAiBaseUrl = String.fromEnvironment('BITELY_AI_BASE_URL', defaultValue: 'https://api.openai.com/v1');
const kAiModel = String.fromEnvironment('BITELY_AI_MODEL', defaultValue: 'gpt-4o-mini');
const kAiKey = String.fromEnvironment('BITELY_AI_KEY');

/// Everything the user configures, persisted in SharedPreferences (mirrors native UserSettings).
class UserSettings {
  final int calorieGoal, proteinGoalG, carbsGoalG, fatGoalG, waterGoalMl;
  final double weightGoalKg;
  final String aiBaseUrl, aiModel, aiApiKey;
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
  });

  bool get signedIn => userId >= 0 || isGuest;
  bool get aiConfigured =>
      !forceMock && aiBaseUrl.trim().isNotEmpty && (aiApiKey.trim().isNotEmpty || !aiBaseUrl.contains('api.openai.com'));

  UserSettings copyWith({
    int? calorieGoal, int? proteinGoalG, int? carbsGoalG, int? fatGoalG, int? waterGoalMl, double? weightGoalKg,
    String? aiBaseUrl, String? aiModel, String? aiApiKey, bool? forceMock,
    bool? onboardingSeen, int? userId, bool? isGuest, String? userName, String? userEmail,
    bool? goalsConfigured, String? sex, int? birthYear, double? heightCm, double? weightKg, int? activity,
    String? direction, double? rateKgPerWeek, bool? imperial,
    bool? isPro, String? proPlan, int? proSinceMillis, int? trialEndsMillis,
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
      );

  static UserSettings load(SharedPreferences p) {
    const d = UserSettings();
    return UserSettings(
      calorieGoal: p.getInt('calorieGoal') ?? d.calorieGoal,
      proteinGoalG: p.getInt('proteinGoalG') ?? d.proteinGoalG,
      carbsGoalG: p.getInt('carbsGoalG') ?? d.carbsGoalG,
      fatGoalG: p.getInt('fatGoalG') ?? d.fatGoalG,
      waterGoalMl: p.getInt('waterGoalMl') ?? d.waterGoalMl,
      weightGoalKg: p.getDouble('weightGoalKg') ?? d.weightGoalKg,
      aiBaseUrl: p.getString('aiBaseUrl') ?? d.aiBaseUrl,
      aiModel: p.getString('aiModel') ?? d.aiModel,
      aiApiKey: p.getString('aiApiKey') ?? d.aiApiKey,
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
    );
  }

  Future<void> save(SharedPreferences p) async {
    await Future.wait([
      p.setInt('calorieGoal', calorieGoal),
      p.setInt('proteinGoalG', proteinGoalG),
      p.setInt('carbsGoalG', carbsGoalG),
      p.setInt('fatGoalG', fatGoalG),
      p.setInt('waterGoalMl', waterGoalMl),
      p.setDouble('weightGoalKg', weightGoalKg),
      p.setString('aiBaseUrl', aiBaseUrl),
      p.setString('aiModel', aiModel),
      p.setString('aiApiKey', aiApiKey),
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
    ]);
  }
}
