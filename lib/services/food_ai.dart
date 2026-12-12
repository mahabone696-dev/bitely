import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import 'ai_http.dart';
import 'portion.dart' show EntryLimits;

class FoodEstimate {
  final String dishName, portion;
  final int calories;
  final double proteinG, carbsG, fatG;
  final double? confidence;
  final String? notes;
  final bool isMock;
  const FoodEstimate({
    required this.dishName,
    required this.portion,
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    this.confidence,
    this.notes,
    required this.isMock,
  });
}

/// Average colour + checksum of a photo; drives the deterministic mock.
class ImageFingerprint {
  final int checksum, avgRed, avgGreen, avgBlue;
  const ImageFingerprint(this.checksum, this.avgRed, this.avgGreen, this.avgBlue);
}

class PreparedImage {
  final Uint8List jpeg, thumbnail;
  final ImageFingerprint fingerprint;
  const PreparedImage(this.jpeg, this.thumbnail, this.fingerprint);
}

/// The app only talks to this interface; see [MockFoodEstimator] and [RemoteFoodEstimator].
abstract class FoodEstimator {
  Future<FoodEstimate> estimate(Uint8List jpeg, ImageFingerprint fingerprint);
}

class ImagePrep {
  static const maxEdge = 1024;

  /// Decodes, downsizes to ≤1024 px, re-encodes as JPEG, makes a 320 px thumbnail and fingerprints it.
  static Future<PreparedImage> prepare(Uint8List bytes) => Isolate.run(() => prepareSync(bytes));

  static PreparedImage prepareSync(Uint8List bytes) {
    var im = img.decodeImage(bytes);
    if (im == null) throw const FormatException('Could not read that image');
    im = img.bakeOrientation(im);
    final s = (im.width > im.height ? im.width : im.height) / maxEdge;
    if (s > 1) im = img.copyResize(im, width: (im.width / s).round(), height: (im.height / s).round());
    final jpeg = img.encodeJpg(im, quality: 85);
    final ts = (im.width > im.height ? im.width : im.height) / 320;
    final thumb = img.encodeJpg(ts > 1 ? img.copyResize(im, width: (im.width / ts).round()) : im, quality: 80);
    return PreparedImage(jpeg, thumb, fingerprint(im, jpeg));
  }

  static ImageFingerprint fingerprint(img.Image im, Uint8List jpeg) {
    final small = img.copyResize(im, width: 16, height: 16, interpolation: img.Interpolation.average);
    var r = 0, g = 0, b = 0;
    for (final px in small) {
      r += px.r.toInt();
      g += px.g.toInt();
      b += px.b.toInt();
    }
    return ImageFingerprint(getCrc32(jpeg), r ~/ 256, g ~/ 256, b ~/ 256);
  }
}

class _Dish {
  final String name, portion;
  final int kcal;
  final double p, c, f;
  const _Dish(this.name, this.portion, this.kcal, this.p, this.c, this.f);
}

/// Deterministic, fully offline stand-in for the vision model.
///
/// It does NOT recognise food. It buckets the photo by its dominant colour, then uses the image
/// checksum to pick a dish and portion from a small built-in table. Same photo → same result.
/// Every result is flagged [FoodEstimate.isMock] and badged "DEMO ESTIMATE" in the UI.
class MockFoodEstimator implements FoodEstimator {
  static const _greens = [
    _Dish('Garden salad with vinaigrette', '1 bowl (250 g)', 180, 4, 14, 12),
    _Dish('Avocado toast', '2 slices', 390, 10, 38, 22),
    _Dish('Pesto pasta', '1 plate (300 g)', 560, 16, 68, 24),
    _Dish('Stir-fried greens with garlic', '1 serving (200 g)', 140, 5, 10, 9),
  ];
  static const _reds = [
    _Dish('Spaghetti bolognese', '1 plate (350 g)', 620, 30, 78, 20),
    _Dish('Margherita pizza', '2 slices', 540, 22, 66, 20),
    _Dish('Tomato soup', '1 bowl (300 ml)', 170, 4, 26, 6),
    _Dish('Mixed berry bowl', '1 bowl (200 g)', 120, 2, 28, 1),
  ];
  static const _browns = [
    _Dish('Grilled chicken with rice', '1 plate (380 g)', 610, 45, 70, 14),
    _Dish('Beef burger', '1 burger', 680, 34, 45, 38),
    _Dish('Nasi lemak with egg', '1 plate', 650, 18, 80, 28),
    _Dish('Chocolate chip cookie', '2 cookies', 300, 3, 40, 15),
  ];
  static const _lights = [
    _Dish('Greek yogurt with honey', '1 cup (200 g)', 220, 18, 24, 6),
    _Dish('Scrambled eggs on toast', '2 eggs, 1 slice', 360, 20, 18, 22),
    _Dish('Steamed rice', '1 bowl (200 g)', 260, 5, 57, 0.5),
    _Dish('Oatmeal with banana', '1 bowl', 310, 9, 58, 5),
  ];

  @override
  Future<FoodEstimate> estimate(Uint8List jpeg, ImageFingerprint fp) async => estimateFor(fp);

  FoodEstimate estimateFor(ImageFingerprint fp) {
    final r = fp.avgRed, g = fp.avgGreen, b = fp.avgBlue;
    final bucket = r + g + b > 600
        ? _lights
        : (g > r && g > b)
            ? _greens
            : (r > g + 25 && r > b + 25)
                ? _reds
                : _browns;
    final h = fp.checksum & 0x7fffffff;
    final dish = bucket[h % bucket.length];
    // Portion multiplier in 0.80..1.25, stepped by 0.05, from other checksum bits.
    final scale = 0.80 + ((h ~/ 7) % 10) * 0.05;
    double r1(double x) => (x * 10).round() / 10.0;
    final unit = (scale - 1.0).abs() < 1e-9;
    return FoodEstimate(
      dishName: dish.name,
      portion: unit ? dish.portion : '${dish.portion} × ${scale.toStringAsFixed(2)}',
      calories: (dish.kcal * scale).round(),
      proteinG: r1(dish.p * scale),
      carbsG: r1(dish.c * scale),
      fatG: r1(dish.f * scale),
      notes: 'Demo estimate from the on-device mock. Add an AI key in Settings for real recognition.',
      isMock: true,
    );
  }
}

/// Parses the model's JSON answer into a [FoodEstimate]. Tolerates ```json fences.
class EstimateParser {
  static const systemPrompt =
      '''You are a nutrition assistant. Look at the food photo and estimate nutrition for everything visible on the plate as ONE combined entry.
Respond with ONLY a JSON object, no prose, with these keys:
{"dish_name": string, "portion": string (e.g. "1 plate, ~350 g"), "calories": integer kcal, "protein_g": number, "carbs_g": number, "fat_g": number, "confidence": number 0-1, "notes": string (short)}
If the image does not contain food, return {"dish_name":"Not food","portion":"","calories":0,"protein_g":0,"carbs_g":0,"fat_g":0,"confidence":0,"notes":"No food detected"}.''';

  static String extractJson(String raw) {
    var s = raw.trim();
    for (final p in ['```json', '```']) {
      if (s.startsWith(p)) s = s.substring(p.length);
    }
    if (s.endsWith('```')) s = s.substring(0, s.length - 3);
    s = s.trim();
    final start = s.indexOf('{'), end = s.lastIndexOf('}');
    if (start < 0 || end <= start) throw const FormatException('Model reply did not contain a JSON object');
    return s.substring(start, end + 1);
  }

  static FoodEstimate parse(String raw) {
    final o = jsonDecode(extractJson(raw)) as Map<String, dynamic>;
    // Models sometimes answer "350 kcal", "12.5g", "NaN" or absurd numbers. Take the first number in a string, treat
    // anything non-finite as 0 (NaN.round() would throw), and clamp to the same per-entry limits as manual entry.
    double num_(String k) {
      final v = o[k];
      double? d;
      if (v is num) d = v.toDouble();
      if (v is String) {
        final m = RegExp(r'-?\d+(?:[.,]\d+)?').firstMatch(v);
        d = m == null ? null : double.tryParse(m.group(0)!.replaceAll(',', '.'));
      }
      return d == null || !d.isFinite ? 0 : d;
    }

    double nn(double x, [double max = EntryLimits.maxMacroG]) => x < 0 ? 0 : (x > max ? max : (x * 10).round() / 10.0);
    final name = (o['dish_name'] as String?)?.trim();
    final notes = (o['notes'] as String?)?.trim();
    return FoodEstimate(
      dishName: (name == null || name.isEmpty) ? 'Unknown dish' : name,
      portion: (o['portion'] as String?) ?? '',
      calories: nn(num_('calories'), EntryLimits.maxCalories.toDouble()).round(),
      proteinG: nn(num_('protein_g')),
      carbsG: nn(num_('carbs_g')),
      fatG: nn(num_('fat_g')),
      confidence: o.containsKey('confidence') ? num_('confidence').clamp(0.0, 1.0) : null,
      notes: (notes == null || notes.isEmpty) ? null : notes,
      isMock: false,
    );
  }

  /// Pulls choices[0].message.content out of an OpenAI-compatible chat completion.
  static String contentFromChatCompletion(String body) {
    final o = jsonDecode(body) as Map<String, dynamic>;
    if (o['error'] is Map) throw StateError((o['error'] as Map)['message']?.toString() ?? 'AI error');
    return ((o['choices'] as List).first as Map)['message']['content'] as String;
  }
}

/// Real path. Calls any OpenAI-compatible `POST {base}/chat/completions` with a vision-capable model: the photo goes
/// as a base64 data URL in an `image_url` content part, and the reply is parsed as a JSON nutrition object.
/// The key comes from Settings → AI at runtime; nothing is bundled. Errors surface to the UI (never a silent mock).
class RemoteFoodEstimator implements FoodEstimator {
  RemoteFoodEstimator({required this.baseUrl, required this.model, required this.apiKey, http.Client? client})
      : _client = client ?? http.Client();
  final String baseUrl, model, apiKey;
  final http.Client _client;

  /// [strict] adds `temperature` / `response_format` (and, on Gemini, `reasoning_effort: low` for speed); some newer or
  /// non-OpenAI models reject those, so a 400 that mentions them is retried once without. Gemini 3 ignores `temperature`,
  /// so it is not sent there.
  Map<String, Object?> payload(Uint8List jpeg, {bool strict = true}) {
    final gemini = AiHttp.isGeminiHost(AiHttp.base(baseUrl));
    return {
      'model': model.trim(),
      if (strict && !gemini) 'temperature': 0.2,
      if (strict) 'response_format': {'type': 'json_object'},
      if (strict && gemini) 'reasoning_effort': 'low',
      'messages': [
        {'role': 'system', 'content': EstimateParser.systemPrompt},
        {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': 'Estimate the nutrition of this meal.'},
            {
              'type': 'image_url',
              'image_url': {'url': 'data:image/jpeg;base64,${base64.encode(jpeg)}', if (!gemini) 'detail': 'low'}
            },
          ]
        },
      ],
    };
  }

  /// POST chat/completions with the transient-failure retry policy (up to 3 attempts, exponential back-off + jitter,
  /// `Retry-After` honoured and capped). 400/401/403/404 and 3xx are returned at once.
  Future<http.Response> _post(Map<String, Object?> body) => AiHttp.sendWithRetry(
      _client,
      () => http.Request('POST', AiHttp.endpoint(baseUrl, 'chat/completions'))
        ..headers.addAll({
          'Content-Type': 'application/json',
          if (apiKey.trim().isNotEmpty) 'Authorization': 'Bearer ${apiKey.trim()}',
        })
        ..body = jsonEncode(body),
      timeout: AiHttp.visionTimeout);

  @override
  Future<FoodEstimate> estimate(Uint8List jpeg, ImageFingerprint fingerprint) async {
    if (model.trim().isEmpty) throw StateError('No vision model set. Add one in Settings → AI (for example gemini-3.8-flash).');
    http.Response resp;
    try {
      resp = await _post(payload(jpeg));
      if (resp.statusCode == 400 && RegExp('temperature|response_format|reasoning_effort').hasMatch(resp.body)) {
        resp = await _post(payload(jpeg, strict: false));
      }
    } catch (e) {
      throw AiHttp.friendly('Photo analysis', e);
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) throw AiHttp.httpError('Photo analysis', resp);
    try {
      return EstimateParser.parse(EstimateParser.contentFromChatCompletion(resp.body));
    } on FormatException {
      throw StateError('The AI answered, but not in a format KCALORA could read. Try again, or pick a different vision model.');
    } on TypeError {
      throw StateError('The AI answered, but not in a format KCALORA could read. Try again, or pick a different vision model.');
    }
  }
}
