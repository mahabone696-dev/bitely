import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'food_ai.dart';

/// Image model for the real selfie → companion path. Override with --dart-define=BITELY_IMAGE_MODEL=...
const kImageModel = String.fromEnvironment('BITELY_IMAGE_MODEL', defaultValue: 'gpt-image-1');

/// Four ORIGINAL Bitely forest-spirit companions. They're drawn in code (widgets/companion.dart);
/// none of them is based on a character from an existing film, game or brand.
enum CompanionSpecies {
  sprig('Sprig', 'A round meadow sprite with a leaf on top'),
  puff('Puff', 'A drifting cloud spirit'),
  nib('Nib', 'A brave little acorn'),
  glim('Glim', 'A lantern wisp with a warm glow');

  const CompanionSpecies(this.label, this.blurb);
  final String label, blurb;
  static CompanionSpecies parse(String? s) => values.firstWhere((v) => v.name == s, orElse: () => sprig);
}

enum CompanionSource { demo, ai }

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

  Companion copyWith({String? name, CompanionSpecies? species, int? bodyColor}) => Companion(
      name: name ?? this.name,
      species: species ?? this.species,
      bodyColor: bodyColor ?? this.bodyColor,
      source: source,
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
      source: o['source'] == 'ai' ? CompanionSource.ai : CompanionSource.demo,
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
  const GeneratedCompanion({required this.species, required this.bodyColor, this.portraitPng, required this.isMock});
}

abstract class CompanionGenerator {
  Future<GeneratedCompanion> generate(Uint8List jpeg, ImageFingerprint fingerprint);
}

/// On-device DEMO: no network, no model. Picks one of the original sprites from the photo's checksum
/// and tints it with a soft pastel version of the photo's average colour. Always badged "Demo" in the UI.
class MockCompanionGenerator implements CompanionGenerator {
  @override
  Future<GeneratedCompanion> generate(Uint8List jpeg, ImageFingerprint fp) async => generateFor(fp);

  GeneratedCompanion generateFor(ImageFingerprint fp) {
    final h = fp.checksum & 0x7fffffff;
    final species = CompanionSpecies.values[h % CompanionSpecies.values.length];
    return GeneratedCompanion(species: species, bodyColor: pastel(fp.avgRed, fp.avgGreen, fp.avgBlue), isMock: true);
  }

  /// Pushes any colour toward a light, storybook pastel (hue kept, saturation ~0.45, lightness ~0.74).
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

/// Real path: an OpenAI-compatible image-edit endpoint (POST {base}/images/edits, multipart) with the selfie.
/// Uses the base URL + key from Settings; nothing is hardcoded. Only runs when the user has configured AI.
class RemoteCompanionGenerator implements CompanionGenerator {
  RemoteCompanionGenerator({required this.baseUrl, required this.apiKey, required this.model, http.Client? client})
      : _client = client ?? http.Client();
  final String baseUrl, apiKey, model;
  final http.Client _client;

  static const prompt =
      'Turn the person in this photo into an ORIGINAL cute storybook companion character: soft hand-painted '
      'watercolour look, warm pastel meadow colours, cosy fantasy forest-spirit feel, rounded chibi proportions, '
      'friendly smile, full body, plain warm cream background, no text. Keep their hair colour and general vibe. '
      'Do not copy or reference any existing film, game or brand characters, logos or trademarks.';

  @override
  Future<GeneratedCompanion> generate(Uint8List jpeg, ImageFingerprint fp) async {
    final base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final req = http.MultipartRequest('POST', Uri.parse('$base/images/edits'))
      ..fields['model'] = model
      ..fields['prompt'] = prompt
      ..fields['size'] = '1024x1024'
      ..fields['n'] = '1'
      ..files.add(http.MultipartFile.fromBytes('image', jpeg, filename: 'selfie.jpg'));
    if (apiKey.trim().isNotEmpty) req.headers['Authorization'] = 'Bearer ${apiKey.trim()}';
    final resp = await http.Response.fromStream(await _client.send(req).timeout(const Duration(seconds: 120)));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      String? msg;
      try {
        msg = (jsonDecode(resp.body)['error'] as Map)['message']?.toString();
      } catch (_) {}
      throw StateError('Image generation failed (${resp.statusCode})${msg != null ? ': $msg' : ''}');
    }
    final png = await portraitFromResponse(resp.body, _client);
    final mock = MockCompanionGenerator().generateFor(fp); // keeps a matching sprite + colour for small spots
    return GeneratedCompanion(species: mock.species, bodyColor: mock.bodyColor, portraitPng: png, isMock: false);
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

CompanionReaction reactTo(CompanionSignals s, {String name = 'Sprig'}) {
  final kcalHit = s.kcalGoal > 0 && s.kcal >= s.kcalGoal * 0.9 && s.kcal <= s.kcalGoal * 1.05;
  final over = s.kcalGoal > 0 && s.kcal > s.kcalGoal * 1.05;
  final waterHit = s.waterGoal > 0 && s.waterMl >= s.waterGoal;
  final proteinHit = s.proteinGoal > 0 && s.proteinG >= s.proteinGoal;

  if (kcalHit && s.streak >= 3) {
    return CompanionReaction(CompanionMood.celebrate, CompanionFocus.streak,
        '${s.streak} days on target! $name is doing a happy little dance.');
  }
  if (kcalHit && (waterHit || proteinHit)) {
    return const CompanionReaction(CompanionMood.celebrate, CompanionFocus.calories,
        'Calories on target and more goals done. What a day!');
  }
  if (kcalHit) return const CompanionReaction(CompanionMood.goalHit, CompanionFocus.calories, 'Calorie goal reached. Perfectly balanced!');
  if (s.fastActive && s.fastProgress >= 1) {
    return const CompanionReaction(CompanionMood.goalHit, CompanionFocus.fasting, 'Fast complete! Time for something nourishing.');
  }
  if (waterHit) return const CompanionReaction(CompanionMood.goalHit, CompanionFocus.water, 'Water goal done. I feel like a fresh spring!');
  if (proteinHit) return const CompanionReaction(CompanionMood.goalHit, CompanionFocus.protein, 'Protein goal hit. Strong as an old oak!');
  if (over) {
    return const CompanionReaction(CompanionMood.nudge, CompanionFocus.calories,
        "A little over today, and that's okay. Tomorrow is a fresh page.");
  }
  if (s.entriesToday == 0) {
    if (s.hour < 6 || s.hour >= 22) return const CompanionReaction(CompanionMood.sleepy, CompanionFocus.none, 'Zzz… see you at breakfast.');
    if (s.hour >= 13) {
      return const CompanionReaction(CompanionMood.nudge, CompanionFocus.logging, "Haven't seen a meal yet. Shall we log one together?");
    }
    return const CompanionReaction(CompanionMood.idle, CompanionFocus.logging, "Good morning! What's for breakfast?");
  }
  if (s.hour >= 17 && s.waterGoal > 0 && s.waterMl < s.waterGoal * 0.5) {
    return const CompanionReaction(CompanionMood.nudge, CompanionFocus.water, "Let's sip some water. I'm feeling a bit thirsty!");
  }
  if (s.streak >= 3) {
    return CompanionReaction(CompanionMood.cheer, CompanionFocus.streak, '${s.streak}-day streak! Let\'s keep it glowing.');
  }
  if (s.fastActive) {
    final pct = (s.fastProgress * 100).clamp(0, 99).round();
    return CompanionReaction(CompanionMood.cheer, CompanionFocus.fasting, 'Fasting is going well. $pct% of the way there!');
  }
  if (s.kcalGoal > 0 && s.kcal >= s.kcalGoal * 0.5) {
    return const CompanionReaction(CompanionMood.cheer, CompanionFocus.calories, 'Over halfway there and looking good.');
  }
  return const CompanionReaction(CompanionMood.idle, CompanionFocus.calories, 'Nice start. One bite at a time!');
}

/// Insights view: reacts to the streak and how many days hit the target.
CompanionReaction reactToStreak({required int streak, required int onTargetDays, required int days, String name = 'Sprig'}) {
  if (streak >= 7) return CompanionReaction(CompanionMood.celebrate, CompanionFocus.streak, 'A whole week on target! $name is so proud of you.');
  if (streak >= 3) return CompanionReaction(CompanionMood.cheer, CompanionFocus.streak, '$streak days in a row. Keep that little flame going!');
  if (days > 0 && onTargetDays >= (days / 2).ceil()) {
    return const CompanionReaction(CompanionMood.cheer, CompanionFocus.calories, 'On target most days. Steady steps!');
  }
  if (onTargetDays == 0) {
    return const CompanionReaction(CompanionMood.nudge, CompanionFocus.calories, "Let's aim for one on-target day. I'll cheer you on!");
  }
  return const CompanionReaction(CompanionMood.idle, CompanionFocus.calories, 'Every logged day helps us learn. Onward!');
}

/// Short line for the "logged!" toast.
String loggedLine(String mealLabel) => switch (mealLabel.toLowerCase()) {
      'breakfast' => 'Breakfast logged. A bright start!',
      'lunch' => 'Lunch logged. Keep the adventure going!',
      'dinner' => 'Dinner logged. Cosy evening ahead.',
      _ => 'Snack logged. Tasty and tracked!',
    };
