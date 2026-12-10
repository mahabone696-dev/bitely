import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/settings.dart' show kImageModel;
import 'ai_http.dart';
import 'food_ai.dart';

export '../data/settings.dart' show kImageModel;

enum CompanionKind { human, spirit }

/// Preset companions: original neon portraits bundled in assets/art (450x600 JPGs on near-black).
/// Humans are listed first in the picker, then the spirits. All characters are original to Bitely.
enum CompanionSpecies {
  knight('Knight', 'Steady and encouraging, never leaves a quest unfinished', CompanionKind.human, 'assets/art/companion_knight.jpg', 'Steady Guardian', 0xFFB6FF3B),
  mage('Mage', 'Wise and playful, sees the magic in small habits', CompanionKind.human, 'assets/art/companion_mage.jpg', 'Playful Sage', 0xFF9B6BFF),
  ranger('Ranger', 'Nimble and outdoorsy, lives for streaks and fresh air', CompanionKind.human, 'assets/art/companion_ranger.jpg', 'Streak Scout', 0xFF8CFF4A),
  healer('Healer', 'Gentle and caring, keeps an eye on rest and recovery', CompanionKind.human, 'assets/art/companion_healer.jpg', 'Recovery Guide', 0xFF7FE7FF),
  god('God', 'Noble and uplifting, sees the hero in you', CompanionKind.human, 'assets/art/companion_god.jpg', 'Noble Mentor', 0xFFFFC94A),
  goddess('Goddess', 'Radiant and nurturing, celebrates every small win', CompanionKind.human, 'assets/art/companion_goddess.jpg', 'Radiant Muse', 0xFFFF5FD2),
  demon('Demon', 'Mischievous and bold, all tough love (the friendly kind)', CompanionKind.human, 'assets/art/companion_demon.jpg', 'Tough-love Coach', 0xFFFF3B5C),
  elfRanger('Elf Ranger', 'Calm and graceful, keeps a patient, steady pace', CompanionKind.human, 'assets/art/companion_elf_ranger.jpg', 'Calm Pacer', 0xFF2EE59D),
  elfMystic('Elf Mystic', 'Serene and wise, reads the rhythm of your days', CompanionKind.human, 'assets/art/companion_elf_mystic.jpg', 'Rhythm Seer', 0xFF5B8CFF),
  sprig('Sprig', 'A leafy meadow sprite', CompanionKind.spirit, 'assets/art/companion_sprig.jpg', 'Sprout Spirit', 0xFFA8FF3B),
  puff('Puff', 'A drifting cloud spirit', CompanionKind.spirit, 'assets/art/companion_puff.jpg', 'Cloud Spirit', 0xFF6FE3FF),
  nib('Nib', 'A brave little acorn', CompanionKind.spirit, 'assets/art/companion_nib.jpg', 'Acorn Buddy', 0xFFFFC94A),
  glim('Glim', 'A lantern wisp with a warm glow', CompanionKind.spirit, 'assets/art/companion_glim.jpg', 'Lantern Wisp', 0xFFFFA94D);

  const CompanionSpecies(this.label, this.blurb, this.kind, this.asset, this.role, this.neon);
  final String label, blurb, asset;
  /// Short role tag shown under the name in the picker.
  final String role;
  /// Signature neon colour (ARGB) used for the portrait's glow border.
  final int neon;
  final CompanionKind kind;
  static CompanionSpecies parse(String? s) => values.firstWhere((v) => v.name == s, orElse: () => sprig);

  bool get isHuman => kind == CompanionKind.human;

  /// Picker order: humans first, then spirits.
  static List<CompanionSpecies> get pickerOrder => [
        ...values.where((v) => v.kind == CompanionKind.human),
        ...values.where((v) => v.kind == CompanionKind.spirit),
      ];
}

/// preset = one of the bundled companions; demo = picked on-device from a selfie (mock); ai = generated portrait.
enum CompanionSource { preset, demo, ai }

class Companion {
  final String name;
  final CompanionSpecies species;
  /// Body colour (ARGB) – derived from the selfie in demo mode.
  final int bodyColor;
  final CompanionSource source;
  /// Generated portrait (AI path only), saved in the app's documents folder.
  final String? imagePath;
  final int createdAtMillis;
  const Companion({
    required this.name,
    required this.species,
    required this.bodyColor,
    required this.source,
    this.imagePath,
    required this.createdAtMillis,
  });

  bool get isDemo => source == CompanionSource.demo;

  /// A bundled preset, ready to use.
  factory Companion.preset(CompanionSpecies sp, {String? name}) => Companion(
      name: name ?? sp.label,
      species: sp,
      bodyColor: presetGlow[sp] ?? 0xFFFFE3A0,
      source: CompanionSource.preset,
      createdAtMillis: DateTime.now().millisecondsSinceEpoch);

  /// Glow colour for presets: the species' signature neon.
  static Map<CompanionSpecies, int> get presetGlow => {for (final sp in CompanionSpecies.values) sp: sp.neon};


  Companion copyWith({String? name, CompanionSpecies? species, int? bodyColor, CompanionSource? source}) => Companion(
      name: name ?? this.name,
      species: species ?? this.species,
      bodyColor: bodyColor ?? this.bodyColor,
      source: source ?? this.source,
      imagePath: imagePath,
      createdAtMillis: createdAtMillis);

  Map<String, Object?> toJson() => {
        'name': name,
        'species': species.name,
        'bodyColor': bodyColor,
        'source': source.name,
        'imagePath': imagePath,
        'createdAtMillis': createdAtMillis,
      };

  static Companion? fromJson(Object? o) {
    if (o is! Map) return null;
    return Companion(
      name: (o['name'] as String?) ?? 'Sprig',
      species: CompanionSpecies.parse(o['species'] as String?),
      bodyColor: (o['bodyColor'] as num?)?.toInt() ?? 0xFFB9DFA0,
      source: CompanionSource.values.firstWhere((v) => v.name == o['source'], orElse: () => CompanionSource.preset),
      imagePath: o['imagePath'] as String?,
      createdAtMillis: (o['createdAtMillis'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Saves the companion in shared_preferences so it survives restarts.
class CompanionStore {
  CompanionStore(this._p);
  final SharedPreferences _p;
  static const _key = 'companion_v1';
  static const _modelKey = 'companion_image_model';

  Companion? load() {
    final raw = _p.getString(_key);
    if (raw == null) return null;
    try {
      return Companion.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(Companion? c) async => c == null ? _p.remove(_key) : _p.setString(_key, jsonEncode(c.toJson()));
  String get imageModel => _p.getString(_modelKey) ?? kImageModel;
  Future<void> setImageModel(String m) => _p.setString(_modelKey, m.trim());
}

/// Result of turning a selfie into a companion.
class GeneratedCompanion {
  final CompanionSpecies species;
  final int bodyColor;
  final Uint8List? portraitPng;
  final bool isMock;
  /// Shown to the user when something worth knowing happened (for example the paid image API was not available).
  final String? notice;
  const GeneratedCompanion({required this.species, required this.bodyColor, this.portraitPng, required this.isMock, this.notice});
}

abstract class CompanionGenerator {
  Future<GeneratedCompanion> generate(Uint8List jpeg, ImageFingerprint fingerprint);
}

/// On-device DEMO: no network, no model. Picks one of the preset companions from the photo's checksum and
/// takes a soft pastel of the photo's average colour for its glow. Always badged "Demo" in the UI.
class MockCompanionGenerator implements CompanionGenerator {
  @override
  Future<GeneratedCompanion> generate(Uint8List jpeg, ImageFingerprint fp) async => generateFor(fp);

  GeneratedCompanion generateFor(ImageFingerprint fp) {
    final h = fp.checksum & 0x7fffffff;
    final species = CompanionSpecies.values[h % CompanionSpecies.values.length];
    return GeneratedCompanion(species: species, bodyColor: pastel(fp.avgRed, fp.avgGreen, fp.avgBlue), isMock: true);
  }

  /// Pushes any colour toward a soft pastel (hue kept, saturation ~0.45, lightness ~0.74).
  static int pastel(int r, int g, int b) {
    final rf = r / 255, gf = g / 255, bf = b / 255;
    final mx = [rf, gf, bf].reduce((a, c) => a > c ? a : c), mn = [rf, gf, bf].reduce((a, c) => a < c ? a : c);
    var hue = 0.0;
    final d = mx - mn;
    if (d > 1e-6) {
      if (mx == rf) {
        hue = ((gf - bf) / d) % 6;
      } else if (mx == gf) {
        hue = (bf - rf) / d + 2;
      } else {
        hue = (rf - gf) / d + 4;
      }
      hue *= 60;
      if (hue < 0) hue += 360;
    } else {
      hue = 95; // grey photo → meadow green
    }
    const s = 0.45, l = 0.74;
    final c = (1 - (2 * l - 1).abs()) * s;
    final x = c * (1 - ((hue / 60) % 2 - 1).abs());
    final m = l - c / 2;
    final (r1, g1, b1) = switch (hue) {
      < 60 => (c, x, 0.0),
      < 120 => (x, c, 0.0),
      < 180 => (0.0, c, x),
      < 240 => (0.0, x, c),
      < 300 => (x, 0.0, c),
      _ => (c, 0.0, x),
    };
    int to(double v) => ((v + m) * 255).round().clamp(0, 255);
    return 0xFF000000 | (to(r1) << 16) | (to(g1) << 8) | to(b1);
  }
}

/// Real path. Which image API is used depends on the configured provider:
///  * OpenAI-style endpoints: `POST {base}/images/edits` (multipart) with the selfie as the `image` part.
///  * Gemini (host `generativelanguage.googleapis.com`): its OpenAI-compatible layer has NO image-edit route, only
///    `POST {base}/images/generations` (JSON: model, prompt, n, size, response_format). The selfie therefore cannot be
///    sent; the portrait is generated from the companion archetype's style prompt alone (no face is used, nothing about
///    the selfie is uploaded). Gemini image models are paid-only on the API, so a free-tier key gets a 4xx; in that case
///    the on-device demo companion is returned together with a notice (never silently).
/// Uses the image base URL / key / model from Settings → AI; nothing is hardcoded.
class RemoteCompanionGenerator implements CompanionGenerator {
  RemoteCompanionGenerator({required this.baseUrl, required this.apiKey, required this.model, http.Client? client})
      : _client = client ?? http.Client();
  final String baseUrl, apiKey, model;
  final http.Client _client;

  static const prompt =
      'Turn the person in this photo into an ORIGINAL fantasy companion portrait: premium digital painting, '
      'chest-up framing, dramatic rim lighting with a neon lime-to-teal glow, deep near-black background, '
      'subtle magical particles, confident friendly expression, no text. Keep their hair colour and general vibe. '
      'Do not copy or reference any existing film, game or brand characters, logos or trademarks.';

  /// Prompt-only variant for providers that cannot take the selfie (Gemini compat): describes the archetype.
  static String archetypePrompt(CompanionSpecies sp) {
    final who = sp.isHuman ? 'a ${sp.label.toLowerCase()} character' : 'a cute ${sp.label.toLowerCase()} spirit creature (${sp.blurb.toLowerCase()})';
    return 'Original fantasy companion portrait of $who: ${sp.blurb}. Premium digital painting, chest-up framing, '
        'dramatic rim lighting with a neon glow, deep near-black background, subtle magical particles, '
        'friendly confident expression, no text. Entirely original character design: do not copy or reference any '
        'existing film, game or brand characters, logos or trademarks.';
  }

  bool get usesGenerations => AiHttp.isGeminiHost(AiHttp.base(baseUrl));

  /// The multipart request for the OpenAI-style edit route (exposed for tests).
  http.MultipartRequest buildRequest(Uint8List jpeg) {
    final req = http.MultipartRequest('POST', AiHttp.endpoint(baseUrl, 'images/edits'))
      ..fields['model'] = model.trim()
      ..fields['prompt'] = prompt
      ..fields['size'] = '1024x1024'
      ..fields['n'] = '1'
      // gpt-image-* accepts quality; other models (dall-e-2, third-party) may reject unknown fields.
      ..files.add(http.MultipartFile.fromBytes('image', jpeg, filename: 'selfie.jpg', contentType: MediaType('image', 'jpeg')));
    if (model.trim().startsWith('gpt-image')) req.fields['quality'] = 'medium';
    if (apiKey.trim().isNotEmpty) req.headers['Authorization'] = 'Bearer ${apiKey.trim()}';
    return req;
  }

  /// The JSON request for the generations route (Gemini compat); exposed for tests.
  http.Request buildGenerationRequest(CompanionSpecies sp) => http.Request('POST', AiHttp.endpoint(baseUrl, 'images/generations'))
    ..headers['Content-Type'] = 'application/json'
    ..headers.addAll({if (apiKey.trim().isNotEmpty) 'Authorization': 'Bearer ${apiKey.trim()}'})
    ..body = jsonEncode({
      'model': model.trim(),
      'prompt': archetypePrompt(sp),
      'n': 1,
      'size': '1024x1024',
      'response_format': 'b64_json',
    });

  static const _paidNotice =
      'Gemini image generation needs a paid Gemini API plan (the free tier has no image models), so KCALORA picked a companion on this phone instead. Enable billing on your Gemini key to get painted portraits.';

  @override
  Future<GeneratedCompanion> generate(Uint8List jpeg, ImageFingerprint fp) async {
    if (model.trim().isEmpty) throw StateError('No image model set. Add one in Settings → AI (for example $kImageModel).');
    final mock = MockCompanionGenerator().generateFor(fp); // species + colour (and the fallback if image access is missing)
    http.Response resp;
    try {
      final req = usesGenerations ? buildGenerationRequest(mock.species) : buildRequest(jpeg);
      req.followRedirects = false;
      resp = await http.Response.fromStream(await _client.send(req).timeout(const Duration(seconds: 180)));
    } catch (e) {
      throw AiHttp.friendly('Portrait generation', e);
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      // Gemini: a free-tier / unbilled key is refused for image models (400/403/429). Say so and keep the demo companion.
      if (usesGenerations && const {400, 403, 429}.contains(resp.statusCode)) {
        final detail = AiHttp.httpError('Portrait generation', resp).message;
        return GeneratedCompanion(species: mock.species, bodyColor: mock.bodyColor, isMock: true, notice: '$_paidNotice\n($detail)');
      }
      throw AiHttp.httpError('Portrait generation', resp);
    }
    final Uint8List png;
    try {
      png = await portraitFromResponse(resp.body, _client);
    } on FormatException {
      throw StateError('The image server answered without a usable picture. Check the image model in Settings → AI.');
    } catch (e) {
      throw AiHttp.friendly('Portrait download', e);
    }
    return GeneratedCompanion(
        species: mock.species,
        bodyColor: mock.bodyColor,
        portraitPng: png,
        isMock: false,
        notice: usesGenerations ? 'Painted from the ${mock.species.label} style. Gemini cannot use your selfie here, so your photo was not sent.' : null);
  }

  /// Accepts `data[0].b64_json` or `data[0].url`.
  static Future<Uint8List> portraitFromResponse(String body, http.Client client) async {
    final o = jsonDecode(body) as Map<String, dynamic>;
    final d = (o['data'] as List?)?.cast<Map>().firstOrNull;
    if (d == null) throw const FormatException('No image in the response');
    if (d['b64_json'] is String) return base64.decode(d['b64_json'] as String);
    if (d['url'] is String) {
      final r = await client.get(Uri.parse(d['url'] as String)).timeout(const Duration(seconds: 60));
      if (r.statusCode == 200) return r.bodyBytes;
    }
    throw const FormatException('No image in the response');
  }
}

// ---------------------------------------------------------------------------------------------------------
// Reactions: a tiny state machine from today's progress → mood + a friendly line.

enum CompanionMood { sleepy, idle, cheer, goalHit, celebrate, nudge }

enum CompanionFocus { none, calories, protein, water, fasting, streak, logging }

class CompanionSignals {
  final int kcal, kcalGoal, waterMl, waterGoal, entriesToday, streak, hour;
  final double proteinG;
  final int proteinGoal;
  final bool fastActive;
  /// 0..1+ progress of the running fast.
  final double fastProgress;
  const CompanionSignals({
    required this.kcal,
    required this.kcalGoal,
    required this.proteinG,
    required this.proteinGoal,
    required this.waterMl,
    required this.waterGoal,
    required this.entriesToday,
    required this.streak,
    required this.hour,
    this.fastActive = false,
    this.fastProgress = 0,
  });
}

class CompanionReaction {
  final CompanionMood mood;
  final CompanionFocus focus;
  final String line;
  const CompanionReaction(this.mood, this.focus, this.line);
}

CompanionReaction reactTo(CompanionSignals s, {String name = 'Sprig', CompanionSpecies species = CompanionSpecies.sprig}) {
  final kcalHit = s.kcalGoal > 0 && s.kcal >= s.kcalGoal * 0.9 && s.kcal <= s.kcalGoal * 1.05;
  final over = s.kcalGoal > 0 && s.kcal > s.kcalGoal * 1.05;
  final waterHit = s.waterGoal > 0 && s.waterMl >= s.waterGoal;
  final proteinHit = s.proteinGoal > 0 && s.proteinG >= s.proteinGoal;
  final pct = (s.fastProgress * 100).clamp(0, 99).round();
  CompanionReaction r(CompanionMood m, CompanionFocus f, String key) =>
      CompanionReaction(m, f, voiceLine(species, key, name: name, streak: s.streak, pct: pct));

  if (kcalHit && s.streak >= 3) return r(CompanionMood.celebrate, CompanionFocus.streak, 'celebrate_streak');
  if (kcalHit && (waterHit || proteinHit)) return r(CompanionMood.celebrate, CompanionFocus.calories, 'celebrate_multi');
  if (kcalHit) return r(CompanionMood.goalHit, CompanionFocus.calories, 'goal_calories');
  if (s.fastActive && s.fastProgress >= 1) return r(CompanionMood.goalHit, CompanionFocus.fasting, 'goal_fasting');
  if (waterHit) return r(CompanionMood.goalHit, CompanionFocus.water, 'goal_water');
  if (proteinHit) return r(CompanionMood.goalHit, CompanionFocus.protein, 'goal_protein');
  if (over) return r(CompanionMood.nudge, CompanionFocus.calories, 'over');
  if (s.entriesToday == 0) {
    if (s.hour < 6 || s.hour >= 22) return r(CompanionMood.sleepy, CompanionFocus.none, 'sleepy');
    if (s.hour >= 13) return r(CompanionMood.nudge, CompanionFocus.logging, 'nudge_log');
    return r(CompanionMood.idle, CompanionFocus.logging, 'morning');
  }
  if (s.hour >= 17 && s.waterGoal > 0 && s.waterMl < s.waterGoal * 0.5) return r(CompanionMood.nudge, CompanionFocus.water, 'nudge_water');
  if (s.streak >= 3) return r(CompanionMood.cheer, CompanionFocus.streak, 'cheer_streak');
  if (s.fastActive) return r(CompanionMood.cheer, CompanionFocus.fasting, 'cheer_fast');
  if (s.kcalGoal > 0 && s.kcal >= s.kcalGoal * 0.5) return r(CompanionMood.cheer, CompanionFocus.calories, 'cheer_half');
  return r(CompanionMood.idle, CompanionFocus.calories, 'start');
}

/// Default voice (the forest spirits), used when a personality has no line of its own.
const _spiritVoice = {
  'celebrate_streak': '{streak} days on target! {name} is doing a happy little dance.',
  'celebrate_multi': 'Calories on target and more goals done. What a day!',
  'goal_calories': 'Calorie goal reached. Perfectly balanced!',
  'goal_fasting': 'Fast complete! Time for something nourishing.',
  'goal_water': 'Water goal done. I feel like a fresh spring!',
  'goal_protein': 'Protein goal hit. Strong as an old oak!',
  'over': "A little over today, and that's okay. Tomorrow is a fresh page.",
  'sleepy': 'Zzz… see you at breakfast.',
  'nudge_log': "Haven't seen a meal yet. Shall we log one together?",
  'morning': "Good morning! What's for breakfast?",
  'nudge_water': "Let's sip some water. I'm feeling a bit thirsty!",
  'cheer_streak': "{streak}-day streak! Let's keep it glowing.",
  'cheer_fast': 'Fasting is going well. {pct}% of the way there!',
  'cheer_half': 'Over halfway there and looking good.',
  'start': 'Nice start. One bite at a time!',
  'streak_week': 'A whole week on target! {name} is so proud of you.',
  'streak_some': '{streak} days in a row. Keep that little flame going!',
  'mostly': 'On target most days. Steady steps!',
  'none_yet': "Let's aim for one on-target day. I'll cheer you on!",
  'learning': 'Every logged day helps us learn. Onward!',
  'logged': 'Tasty and tracked!',
};

/// Personality flavour for the RPG companions (same moods, their own words).
const _voices = <CompanionSpecies, Map<String, String>>{
  CompanionSpecies.god: {
    'celebrate_streak': '{streak} days on target. Even the heavens take notice!',
    'celebrate_multi': 'Every goal fulfilled today. Truly legendary.',
    'goal_calories': 'Calorie goal reached. Balance worthy of the gods.',
    'goal_fasting': 'Fast complete. Your discipline shines. Now, feast wisely.',
    'goal_water': 'Water goal done. Pure as a mountain spring.',
    'goal_protein': 'Protein goal hit. Strength fit for a hero.',
    'over': 'A little past the mark today. Rise again tomorrow; heroes always do.',
    'sleepy': "Rest now. Tomorrow's dawn awaits your return.",
    'nudge_log': 'No offering logged yet. Shall we record your first meal?',
    'morning': 'A new dawn! Begin it with a good breakfast.',
    'nudge_water': 'Even heroes must drink. Take some water.',
    'cheer_streak': '{streak}-day streak. Your legend grows.',
    'cheer_fast': 'Fast {pct}% complete. Hold steady, hero.',
    'cheer_half': 'Halfway there. Keep rising.',
    'start': 'Every legend begins with a single step.',
    'streak_week': 'Seven days on target. A tale worth telling!',
    'streak_some': '{streak} days strong. Keep writing your legend.',
    'none_yet': 'Your first on-target day awaits. Claim it.',
    'logged': 'Recorded in the annals!',
  },
  CompanionSpecies.goddess: {
    'celebrate_streak': '{streak} days on target. You are glowing!',
    'celebrate_multi': 'So many goals blooming at once. Beautiful work.',
    'goal_calories': 'Calorie goal reached. Lovely balance today.',
    'goal_fasting': 'Fast complete. Nourish yourself gently now.',
    'goal_water': 'Water goal done. Radiant and refreshed!',
    'goal_protein': 'Protein goal hit. Growing stronger every day.',
    'over': "A little over today, and that's alright. Every day is a new bloom.",
    'sleepy': 'Sleep softly. The stars are watching over you.',
    'nudge_log': "Have you eaten yet? Let's nourish you.",
    'morning': 'Good morning, sunshine. Shall we start with breakfast?',
    'nudge_water': 'A sip of water would make you sparkle.',
    'cheer_streak': '{streak}-day streak. Keep blossoming!',
    'cheer_fast': 'Fast {pct}% done. You are doing wonderfully.',
    'cheer_half': "Halfway there, and you're shining.",
    'start': 'Every little step is worth celebrating.',
    'streak_week': 'A whole week on target. I am so proud of you!',
    'streak_some': '{streak} days in a row. Your garden is growing.',
    'none_yet': "Let's grow one on-target day together.",
    'logged': 'Logged with love!',
  },
  CompanionSpecies.demon: {
    'celebrate_streak': "{streak} days on target? Fine, I'm impressed. Don't let it go to your head.",
    'celebrate_multi': 'Calories AND more goals? Who are you and what did you do with my slacker?',
    'goal_calories': 'Calorie goal reached. Hmph. Not bad at all.',
    'goal_fasting': "Fast complete. You actually did it. Go eat something good, you've earned it.",
    'goal_water': 'Water goal done. Even I need to stay hydrated down here.',
    'goal_protein': 'Protein goal hit. Look at those muscles. Mischievously strong!',
    'over': 'Overdid it a bit, huh? Shake it off. Tomorrow we get even.',
    'sleepy': 'Go to bed. Even troublemakers need their sleep.',
    'nudge_log': "No meals logged? Don't make me come up there. Log one!",
    'morning': "Rise and shine, mortal. Breakfast won't log itself.",
    'nudge_water': "Drink some water already. I'm watching you.",
    'cheer_streak': "{streak}-day streak. Don't you dare break it.",
    'cheer_fast': 'Fast {pct}% done. No sneaky snacks!',
    'cheer_half': "Halfway. Keep going, I'm not letting you quit.",
    'start': "Alright, let's cause some (healthy) trouble.",
    'streak_week': 'A full week? Okay, okay. You win this round.',
    'streak_some': '{streak} days in a row. Keep the fire burning.',
    'none_yet': "Zero on-target days. Let's fix that. Today.",
    'logged': 'Logged. See? That was easy.',
  },
  CompanionSpecies.elfRanger: {
    'celebrate_streak': '{streak} days on target. Like a river, steady and strong.',
    'celebrate_multi': 'Every path walked well today. Gracefully done.',
    'goal_calories': 'Calorie goal reached. In perfect harmony.',
    'goal_fasting': 'Fast complete. Rest and replenish, friend.',
    'goal_water': 'Water goal done. Clear as a forest stream.',
    'goal_protein': 'Protein goal hit. Strong roots make tall trees.',
    'over': 'We strayed from the path a little. The forest is patient, and so am I.',
    'sleepy': 'The forest sleeps. Rest well until the morning birdsong.',
    'nudge_log': 'No meal yet today. Shall we pause and eat?',
    'morning': 'Morning mist is lifting. A calm breakfast to begin?',
    'nudge_water': 'Pause by the stream and take a drink.',
    'cheer_streak': '{streak}-day streak. Patient steps go far.',
    'cheer_fast': 'Fast {pct}% done. Breathe and keep your pace.',
    'cheer_half': 'Halfway along the path. Graceful progress.',
    'start': 'A calm first step. The journey is long and lovely.',
    'streak_week': 'A full week on target. The forest sings for you.',
    'streak_some': '{streak} days in a row. Steady as the old oaks.',
    'none_yet': "Let's find one on-target day, at a gentle pace.",
    'logged': 'Noted, quietly and well.',
  },
  CompanionSpecies.elfMystic: {
    'celebrate_streak': '{streak} days on target. The stars align in your favour.',
    'celebrate_multi': 'Many goals in harmony today. A rare and lovely balance.',
    'goal_calories': 'Calorie goal reached. Balance, as the old songs say.',
    'goal_fasting': 'Fast complete. The moon turns; now nourish yourself.',
    'goal_water': 'Water goal done. Water remembers kindness.',
    'goal_protein': 'Protein goal hit. Strength gathered, quietly.',
    'over': 'A little over today. Every season has its turning; tomorrow renews.',
    'sleepy': 'Dream deeply. Wisdom gathers in rest.',
    'nudge_log': 'The day grows long without a meal. Let us mend that.',
    'morning': 'A new day unfolds. Begin with something nourishing.',
    'nudge_water': 'Your spirit asks for water. Listen to it.',
    'cheer_streak': '{streak}-day streak. A rhythm worth keeping.',
    'cheer_fast': 'Fast {pct}% done. Stillness is its own strength.',
    'cheer_half': "Halfway through the day's weaving. Serene progress.",
    'start': 'Small rituals shape great journeys.',
    'streak_week': 'A full week on target. The old ones would be proud.',
    'streak_some': '{streak} days in a row. Your rhythm grows clear.',
    'none_yet': 'One on-target day is the first verse. Let us write it.',
    'logged': 'Written in the leaves.',
  },
  // Steady / encouraging.
  CompanionSpecies.knight: {
    'celebrate_streak': '{streak} days held the line! A true champion of the realm.',
    'celebrate_multi': 'Every target conquered today. I salute you!',
    'goal_calories': 'Calorie goal reached. Steady and true, as always.',
    'goal_fasting': 'Fast complete! Well endured. Now, a hearty meal.',
    'goal_water': 'Water goal done. A well-watered knight never falters.',
    'goal_protein': 'Protein goal hit. Armour-strong!',
    'over': "We went a step past the mark. No matter; tomorrow we ride again.",
    'sleepy': 'Rest well. I shall keep watch until breakfast.',
    'nudge_log': 'No meal logged yet. Shall we march to the kitchen together?',
    'morning': 'Good morning! A strong quest starts with breakfast.',
    'nudge_water': 'Even knights need water. Raise a cup with me!',
    'cheer_streak': '{streak}-day streak. Hold the line!',
    'cheer_fast': 'The fast holds firm: {pct}% done. Steady now.',
    'cheer_half': "Halfway through today's quest. Onward!",
    'start': 'A good first step. I am right beside you.',
    'streak_week': 'Seven days unbroken! The whole kingdom cheers.',
    'streak_some': '{streak} days strong. Let us keep the banner flying.',
    'none_yet': "Our first on-target day awaits. Let's claim it together.",
    'logged': 'Logged and accounted for. Well done!',
  },
  // Wise / playful.
  CompanionSpecies.mage: {
    'celebrate_streak': '{streak} days on target. That is a spell of real power!',
    'celebrate_multi': 'Calories, and more goals besides? Pure alchemy!',
    'goal_calories': 'Calorie goal reached: perfectly balanced, like a good potion.',
    'goal_fasting': 'Fast complete! The hourglass is empty. Time for a feast.',
    'goal_water': 'Water goal done. Even magic runs on water, you know.',
    'goal_protein': 'Protein goal hit. A most potent ingredient!',
    'over': "The cauldron overflowed a little. Every recipe teaches us something.",
    'sleepy': 'The stars are out… even mages need sleep. Zzz.',
    'nudge_log': 'My crystal ball shows no meals yet. Shall we fix that?',
    'morning': 'Good morning! Breakfast is the first ingredient of the day.',
    'nudge_water': 'A sip of water clears the mind. Try it!',
    'cheer_streak': '{streak}-day streak. The enchantment grows stronger.',
    'cheer_fast': 'The fasting spell is {pct}% cast. Patience, apprentice.',
    'cheer_half': 'Halfway there. The potion is starting to glow.',
    'start': 'Small habits are the oldest magic of all.',
    'streak_week': 'A week-long enchantment! I am thoroughly impressed.',
    'streak_some': '{streak} days woven together. Keep the spell going!',
    'none_yet': 'Let us brew one on-target day. Then another.',
    'logged': 'Inscribed in the spellbook!',
  },
  // Nimble / outdoorsy (streaks and activity).
  CompanionSpecies.ranger: {
    'celebrate_streak': "{streak} days on the trail without a misstep! Let's keep running.",
    'celebrate_multi': 'Calories on target and more goals bagged. What a summit!',
    'goal_calories': "Calorie goal reached. Right on the trail marker!",
    'goal_fasting': 'Fast complete! Time to refuel for the next trek.',
    'goal_water': "Canteen's full and so are you. Water goal done!",
    'goal_protein': 'Protein goal hit. Legs ready for the next hill!',
    'over': "We wandered off the path a bit. We'll find it again tomorrow.",
    'sleepy': 'Campfire is low… rest up for the morning trail.',
    'nudge_log': "No meals spotted on the trail yet. Let's track one!",
    'morning': 'Sun is up! Fuel up for the day ahead.',
    'nudge_water': 'Long trail today. Time for a water stop!',
    'cheer_streak': "{streak}-day streak. Don't break stride!",
    'cheer_fast': 'Fast going well: {pct}% of the trail behind us.',
    'cheer_half': 'Halfway up the mountain. Great pace!',
    'start': "Every trail starts with one step. Let's go!",
    'streak_week': 'A full week on target! You could out-run the wind.',
    'streak_some': "{streak} days in a row. Keep the tracks coming!",
    'none_yet': "Let's mark our first on-target day on the map.",
    'logged': 'Tracked it! Onward to the next stop.',
  },
  // Gentle / caring (rest and recovery).
  CompanionSpecies.healer: {
    'celebrate_streak': '{streak} days of caring for yourself. I am so proud of you.',
    'celebrate_multi': 'You looked after yourself in so many ways today. Wonderful.',
    'goal_calories': 'Calorie goal reached. Your body thanks you.',
    'goal_fasting': 'Fast complete. Be gentle and nourish yourself now.',
    'goal_water': 'Water goal done. Hydrated and glowing!',
    'goal_protein': 'Protein goal hit. Good for recovery and strength.',
    'over': "A little over today, and that's perfectly okay. Be kind to yourself.",
    'sleepy': 'Time to rest. Good sleep is part of the journey.',
    'nudge_log': "Have you eaten yet? Let's make sure you're nourished.",
    'morning': 'Good morning. A gentle breakfast is a lovely start.',
    'nudge_water': 'A little water would do you good. Let\'s take a sip.',
    'cheer_streak': '{streak}-day streak. Steady care, steady progress.',
    'cheer_fast': 'Fast {pct}% done. Listen to your body as you go.',
    'cheer_half': "Halfway there. You're doing beautifully.",
    'start': 'One gentle step at a time.',
    'streak_week': 'A whole week of self-care. That is truly healing.',
    'streak_some': '{streak} days in a row. Rest and rhythm, well kept.',
    'none_yet': "Let's aim for one on-target day, at your own pace.",
    'logged': 'Logged. Thank you for taking care of yourself.',
  },
};

/// The line for [key] in [species]' voice, falling back to the spirits' voice.
String voiceLine(CompanionSpecies species, String key, {String name = '', int streak = 0, int pct = 0}) {
  final t = _voices[species]?[key] ?? _spiritVoice[key] ?? '';
  return t.replaceAll('{name}', name).replaceAll('{streak}', '$streak').replaceAll('{pct}', '$pct');
}

/// Insights view: reacts to the streak and how many days hit the target.
CompanionReaction reactToStreak(
    {required int streak, required int onTargetDays, required int days, String name = 'Sprig', CompanionSpecies species = CompanionSpecies.sprig}) {
  CompanionReaction r(CompanionMood m, CompanionFocus f, String key) =>
      CompanionReaction(m, f, voiceLine(species, key, name: name, streak: streak));
  if (streak >= 7) return r(CompanionMood.celebrate, CompanionFocus.streak, 'streak_week');
  if (streak >= 3) return r(CompanionMood.cheer, CompanionFocus.streak, 'streak_some');
  if (days > 0 && onTargetDays >= (days / 2).ceil()) return r(CompanionMood.cheer, CompanionFocus.calories, 'mostly');
  if (onTargetDays == 0) return r(CompanionMood.nudge, CompanionFocus.calories, 'none_yet');
  return r(CompanionMood.idle, CompanionFocus.calories, 'learning');
}

/// Short line for the "logged!" toast, in the companion's voice.
String loggedLine(String mealLabel, [CompanionSpecies species = CompanionSpecies.sprig]) {
  final meal = switch (mealLabel.toLowerCase()) {
    'breakfast' => 'Breakfast',
    'lunch' => 'Lunch',
    'dinner' => 'Dinner',
    _ => 'Snack',
  };
  return '$meal logged. ${voiceLine(species, 'logged')}';
}
