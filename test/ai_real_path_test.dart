// Real-AI path: with a base URL + key + model configured the app calls the OpenAI-compatible endpoints with the
// right payload; without a key it stays on the on-device demo mock. All HTTP is mocked: no network, no cost.
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:io';

import 'package:bitely/app.dart';
import 'package:bitely/core/router.dart';
import 'package:bitely/data/database.dart';
import 'package:bitely/data/settings.dart';
import 'package:bitely/services/ai_http.dart';
import 'package:bitely/services/companion.dart';
import 'package:bitely/services/food_ai.dart';
import 'package:bitely/state/providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:bitely/data/models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:bitely/screens/log.dart';

const _fakeKey = 'test-key-not-real-123';
final _jpeg = Uint8List.fromList(List.generate(64, (i) => i * 3 % 256));
const _fp = ImageFingerprint(7, 100, 120, 90);

String _chatReply(Map<String, Object?> nutrition, {bool fenced = false}) {
  final content = fenced ? '```json\n${jsonEncode(nutrition)}\n```' : jsonEncode(nutrition);
  return jsonEncode({
    'choices': [
      {'message': {'role': 'assistant', 'content': content}}
    ]
  });
}

const _salad = {
  'dish_name': 'Chicken Caesar salad',
  'portion': '1 bowl, ~320 g',
  'calories': 410,
  'protein_g': 32.5,
  'carbs_g': 14,
  'fat_g': 25,
  'confidence': 0.82,
  'notes': 'Dressing estimated',
};

Future<void> _loadFonts() async {
  Future<ByteData> f(String path) async => ByteData.view((await File(path).readAsBytes()).buffer);
  for (final (family, files) in [
    ('Inter', ['inter_400', 'inter_500', 'inter_600', 'inter_700']),
    ('InterDisplay', ['inter_display_600', 'inter_display_700', 'inter_display_800']),
    ('BitelySymbols', ['symbols_fallback', 'symbols_fallback_bold']),
  ]) {
    final l = FontLoader(family);
    for (final f0 in files) {
      l.addFont(f('assets/fonts/$f0.ttf'));
    }
    await l.load();
  }
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/home/box/flutter';
  final icons = FontLoader('MaterialIcons')..addFont(f('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 80)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  sqfliteFfiInit();
  setUpAll(_loadFonts);
  // Retry back-off never really waits in tests; individual tests record the waits they care about.
  setUp(() => AiHttp.delay = (_) async {});
  tearDown(() => AiHttp.delay = Future<void>.delayed);

  group('settings → which path runs', () {
    test('defaults: no key → demo mock for BOTH features, nothing configured', () {
      const s = UserSettings();
      expect(kAiKey, isEmpty, reason: 'the build must never carry a key');
      expect(s.aiApiKey, isEmpty);
      expect(s.aiConfigured, isFalse);
      expect(s.imageConfigured, isFalse);
      // Gemini is the out-of-the-box provider; only a key has to be pasted.
      expect(s.aiBaseUrl, 'https://generativelanguage.googleapis.com/v1beta/openai/');
      expect(s.aiModel, 'gemini-3.8-flash');
      expect(s.aiImageModel, 'gemini-3.1-flash-lite-image');
      expect(s.aiImageBaseUrl, isEmpty);
      expect(s.imageBaseUrl, s.aiBaseUrl);
    });

    Future<ProviderContainer> container(Map<String, Object> prefs, {http.Client? client}) async {
      SharedPreferences.setMockInitialValues(prefs);
      final p = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(p), aiHttpClientProvider.overrideWithValue(client)]);
      addTearDown(c.dispose);
      return c;
    }

    test('no key → mock estimator + mock companion', () async {
      final c = await container({});
      expect(c.read(estimatorProvider), isA<MockFoodEstimator>());
      expect(c.read(companionGeneratorProvider), isA<MockCompanionGenerator>());
      final r = await c.read(estimatorProvider).estimate(_jpeg, _fp);
      expect(r.isMock, isTrue);
    });

    test('key set → remote estimator + remote generator', () async {
      final c = await container({'aiApiKey': _fakeKey});
      expect(c.read(estimatorProvider), isA<RemoteFoodEstimator>());
      expect(c.read(companionGeneratorProvider), isA<RemoteCompanionGenerator>());
    });

    test('"Always use demo mock" wins even with a key', () async {
      final c = await container({'aiApiKey': _fakeKey, 'forceMock': true});
      expect(c.read(estimatorProvider), isA<MockFoodEstimator>());
      expect(c.read(companionGeneratorProvider), isA<MockCompanionGenerator>());
    });

    test('empty model → stays on demo (cannot call without a model)', () async {
      final c = await container({'aiApiKey': _fakeKey, 'aiModel': '', 'aiImageModel': ''});
      expect(c.read(estimatorProvider), isA<MockFoodEstimator>());
      expect(c.read(companionGeneratorProvider), isA<MockCompanionGenerator>());
    });

    test('custom (self-hosted) base URL works without a key; stock OpenAI URL does not', () {
      expect(const UserSettings(aiBaseUrl: 'http://192.168.1.5:11434/v1').aiConfigured, isTrue);
      expect(const UserSettings(aiBaseUrl: 'https://api.openai.com/v1').aiConfigured, isFalse);
      expect(const UserSettings().aiConfigured, isFalse, reason: 'Gemini host without a key = demo');
      expect(const UserSettings(aiApiKey: 'k').aiConfigured, isTrue);
    });

    test('image server falls back to the main URL/key and can be overridden', () {
      const a = UserSettings(aiBaseUrl: 'https://llm.example/v1', aiApiKey: 'k1');
      expect(a.imageBaseUrl, 'https://llm.example/v1');
      expect(a.imageApiKey, 'k1');
      const b = UserSettings(aiBaseUrl: 'https://llm.example/v1', aiApiKey: 'k1', aiImageBaseUrl: 'https://img.example/v1', aiImageApiKey: 'k2');
      expect(b.imageBaseUrl, 'https://img.example/v1');
      expect(b.imageApiKey, 'k2');
      expect(b.imageConfigured, isTrue);
    });

    test('image model saved by the older companion screen is carried over; settings round-trip', () async {
      SharedPreferences.setMockInitialValues({'companion_image_model': 'my-image-model'});
      final p = await SharedPreferences.getInstance();
      expect(UserSettings.load(p).aiImageModel, 'my-image-model');
      await const UserSettings(aiBaseUrl: 'https://x/v1', aiApiKey: 'k', aiModel: 'm', aiImageModel: 'im', aiImageBaseUrl: 'https://i/v1', aiImageApiKey: 'ik').save(p);
      final back = UserSettings.load(p);
      expect([back.aiBaseUrl, back.aiApiKey, back.aiModel, back.aiImageModel, back.aiImageBaseUrl, back.aiImageApiKey],
          ['https://x/v1', 'k', 'm', 'im', 'https://i/v1', 'ik']);
    });
  });

  group('photo → calories (chat completions + vision)', () {
    test('POSTs to {base}/chat/completions with bearer key, model and base64 image; parses the JSON result', () async {
      late http.Request seen;
      final client = MockClient((req) async {
        seen = req;
        return http.Response(_chatReply(_salad), 200);
      });
      final est = RemoteFoodEstimator(baseUrl: 'https://llm.example/v1/', model: 'gpt-4o', apiKey: _fakeKey, client: client);
      final r = await est.estimate(_jpeg, _fp);

      expect(seen.method, 'POST');
      expect(seen.url.toString(), 'https://llm.example/v1/chat/completions');
      expect(seen.headers['Authorization'], 'Bearer $_fakeKey');
      expect(seen.headers['Content-Type'], contains('application/json'));
      final body = jsonDecode(seen.body) as Map<String, dynamic>;
      expect(body['model'], 'gpt-4o');
      expect(body['response_format'], {'type': 'json_object'});
      final msgs = body['messages'] as List;
      expect(msgs.first['role'], 'system');
      final parts = msgs.last['content'] as List;
      final image = parts.firstWhere((p) => p['type'] == 'image_url')['image_url']['url'] as String;
      expect(image, 'data:image/jpeg;base64,${base64.encode(_jpeg)}');

      expect(r.isMock, isFalse);
      expect(r.dishName, 'Chicken Caesar salad');
      expect(r.calories, 410);
      expect(r.proteinG, 32.5);
      expect(r.carbsG, 14);
      expect(r.fatG, 25);
      expect(r.confidence, closeTo(0.82, 1e-9));
    });

    test('tolerates ```json fences', () async {
      final client = MockClient((_) async => http.Response(_chatReply(_salad, fenced: true), 200));
      final r = await RemoteFoodEstimator(baseUrl: 'https://h/v1', model: 'm', apiKey: 'k', client: client).estimate(_jpeg, _fp);
      expect(r.calories, 410);
    });

    test('no Authorization header when the key is empty (self-hosted)', () async {
      late http.Request seen;
      final client = MockClient((req) async {
        seen = req;
        return http.Response(_chatReply(_salad), 200);
      });
      await RemoteFoodEstimator(baseUrl: 'http://localhost:11434/v1', model: 'llava', apiKey: '', client: client).estimate(_jpeg, _fp);
      expect(seen.headers.containsKey('Authorization'), isFalse);
      expect(seen.url.toString(), 'http://localhost:11434/v1/chat/completions');
    });

    test('HTTP 401 → clear error, never a mock result', () async {
      final client = MockClient((_) async => http.Response('{"error":{"message":"Incorrect API key provided"}}', 401));
      final est = RemoteFoodEstimator(baseUrl: 'https://h/v1', model: 'm', apiKey: 'bad', client: client);
      await expectLater(
          est.estimate(_jpeg, _fp),
          throwsA(isA<StateError>().having((e) => e.message, 'message', allOf(contains('401'), contains('Incorrect API key'), contains('Settings → AI')))));
    });

    test('400 about temperature / response_format → retried once without them', () async {
      final bodies = <Map<String, dynamic>>[];
      final client = MockClient((req) async {
        final b = jsonDecode(req.body) as Map<String, dynamic>;
        bodies.add(b);
        if (b.containsKey('temperature')) {
          return http.Response('{"error":{"message":"Unsupported value: \'temperature\' does not support 0.2"}}', 400);
        }
        return http.Response(_chatReply(_salad), 200);
      });
      final r = await RemoteFoodEstimator(baseUrl: 'https://h/v1', model: 'gpt-5', apiKey: 'k', client: client).estimate(_jpeg, _fp);
      expect(bodies.length, 2);
      expect(bodies.last.containsKey('temperature'), isFalse);
      expect(bodies.last.containsKey('response_format'), isFalse);
      expect(r.calories, 410);
    });

    test('network failure → readable error', () async {
      final client = MockClient((_) async => throw const SocketException('no route'));
      await expectLater(
          RemoteFoodEstimator(baseUrl: 'https://h/v1', model: 'm', apiKey: 'k', client: client).estimate(_jpeg, _fp),
          throwsA(isA<StateError>().having((e) => e.message, 'message', contains('could not reach the AI server'))));
    });

    test('a reply that is not nutrition JSON → readable error', () async {
      final client = MockClient((_) async => http.Response(jsonEncode({'choices': [{'message': {'content': 'Looks tasty!'}}]}), 200));
      await expectLater(
          RemoteFoodEstimator(baseUrl: 'https://h/v1', model: 'm', apiKey: 'k', client: client).estimate(_jpeg, _fp),
          throwsA(isA<StateError>().having((e) => e.message, 'message', contains('not in a format'))));
    });

    test('empty model name → error before any request', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      });
      await expectLater(RemoteFoodEstimator(baseUrl: 'https://h/v1', model: ' ', apiKey: 'k', client: client).estimate(_jpeg, _fp), throwsStateError);
      expect(calls, 0);
    });
  });

  group('selfie → portrait (image edits)', () {
    final pngBytes = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, 1, 2, 3]);

    test('POSTs multipart to {base}/images/edits with model, prompt and the selfie as image/jpeg; uses b64_json', () async {
      late http.BaseRequest seen;
      late String bodyText;
      final client = MockClient.streaming((req, stream) async {
        seen = req;
        bodyText = latin1.decode(await stream.toBytes());
        return http.StreamedResponse(Stream.value(utf8.encode(jsonEncode({'data': [{'b64_json': base64.encode(pngBytes)}]}))), 200);
      });
      final g = await RemoteCompanionGenerator(baseUrl: 'https://img.example/v1/', apiKey: _fakeKey, model: 'gpt-image-1', client: client).generate(_jpeg, _fp);

      expect(seen.method, 'POST');
      expect(seen.url.toString(), 'https://img.example/v1/images/edits');
      expect(seen.headers['Authorization'], 'Bearer $_fakeKey');
      expect(seen.headers['content-type'], startsWith('multipart/form-data'));
      expect(bodyText, contains('name="model"\r\n\r\ngpt-image-1'));
      expect(bodyText, contains('name="prompt"'));
      expect(bodyText, contains(RemoteCompanionGenerator.prompt));
      expect(bodyText, contains('name="size"\r\n\r\n1024x1024'));
      expect(bodyText, contains('name="quality"\r\n\r\nmedium'));
      expect(bodyText, contains('name="image"; filename="selfie.jpg"'));
      expect(bodyText, contains('content-type: image/jpeg'));
      expect(g.isMock, isFalse);
      expect(g.portraitPng, pngBytes);
    });

    test('non gpt-image model → no quality field; no key → no Authorization', () {
      final req = RemoteCompanionGenerator(baseUrl: 'https://h/v1', apiKey: '', model: 'dall-e-2').buildRequest(_jpeg);
      expect(req.fields.containsKey('quality'), isFalse);
      expect(req.headers.containsKey('Authorization'), isFalse);
      expect(req.fields['model'], 'dall-e-2');
    });

    test('data[0].url is downloaded', () async {
      final png = await RemoteCompanionGenerator.portraitFromResponse(
          jsonEncode({'data': [{'url': 'https://cdn.example/p.png'}]}), MockClient((r) async => http.Response.bytes(pngBytes, 200)));
      expect(png, pngBytes);
    });

    test('HTTP 403 → clear error mentioning verification; never a mock portrait', () async {
      final client = MockClient.streaming((req, stream) async {
        await stream.drain<void>();
        return http.StreamedResponse(Stream.value(utf8.encode('{"error":{"message":"Your organization must be verified"}}')), 403);
      });
      await expectLater(
          RemoteCompanionGenerator(baseUrl: 'https://h/v1', apiKey: 'k', model: 'gpt-image-1', client: client).generate(_jpeg, _fp),
          throwsA(isA<StateError>().having((e) => e.message, 'message', allOf(contains('403'), contains('must be verified'), contains('verification')))));
    });

    test('200 without an image → readable error', () async {
      final client = MockClient.streaming((req, stream) async {
        await stream.drain<void>();
        return http.StreamedResponse(Stream.value(utf8.encode('{"data":[]}')), 200);
      });
      await expectLater(
          RemoteCompanionGenerator(baseUrl: 'https://h/v1', apiKey: 'k', model: 'm', client: client).generate(_jpeg, _fp),
          throwsA(isA<StateError>().having((e) => e.message, 'message', contains('without a usable picture'))));
    });
  });

  group('Gemini (default provider)', () {
    const gemini = 'https://generativelanguage.googleapis.com/v1beta/openai/';

    test('vision: POST …/v1beta/openai/chat/completions, Bearer key, Gemini model, base64 image, no temperature/detail', () async {
      late http.Request seen;
      final client = MockClient((req) async {
        seen = req;
        return http.Response(_chatReply(_salad), 200);
      });
      final r = await RemoteFoodEstimator(baseUrl: gemini, model: 'gemini-3.8-flash', apiKey: _fakeKey, client: client).estimate(_jpeg, _fp);
      expect(seen.url.toString(), 'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions');
      expect(seen.headers['Authorization'], 'Bearer $_fakeKey');
      final body = jsonDecode(seen.body) as Map<String, dynamic>;
      expect(body['model'], 'gemini-3.8-flash');
      expect(body.containsKey('temperature'), isFalse);
      expect(body['reasoning_effort'], 'low');
      expect(body['response_format'], {'type': 'json_object'});
      final parts = (body['messages'] as List).last['content'] as List;
      final img = parts.firstWhere((p) => p['type'] == 'image_url')['image_url'] as Map;
      expect(img['url'], 'data:image/jpeg;base64,${base64.encode(_jpeg)}');
      expect(img.containsKey('detail'), isFalse);
      expect(r.isMock, isFalse);
      expect(r.calories, 410);
    });

    test('vision: a 400 about reasoning_effort is retried once without it', () async {
      final bodies = <Map<String, dynamic>>[];
      final client = MockClient((req) async {
        final b = jsonDecode(req.body) as Map<String, dynamic>;
        bodies.add(b);
        return b.containsKey('reasoning_effort')
            ? http.Response('{"error":{"message":"Unknown field reasoning_effort"}}', 400)
            : http.Response(_chatReply(_salad), 200);
      });
      await RemoteFoodEstimator(baseUrl: gemini, model: 'gemini-3.8-flash', apiKey: _fakeKey, client: client).estimate(_jpeg, _fp);
      expect(bodies.length, 2);
      expect(bodies.last.containsKey('reasoning_effort'), isFalse);
    });

    test('portraits: Gemini host → /images/generations (JSON, prompt only), never /images/edits, selfie not sent', () async {
      late http.BaseRequest seen;
      late String body;
      final png = Uint8List.fromList([137, 80, 78, 71, 1, 2, 3]);
      final client = MockClient.streaming((req, stream) async {
        seen = req;
        body = utf8.decode(await stream.toBytes());
        return http.StreamedResponse(Stream.value(utf8.encode(jsonEncode({'data': [{'b64_json': base64.encode(png)}]}))), 200);
      });
      final g = await RemoteCompanionGenerator(baseUrl: gemini, apiKey: _fakeKey, model: 'gemini-3.1-flash-lite-image', client: client).generate(_jpeg, _fp);
      expect(seen.url.toString(), 'https://generativelanguage.googleapis.com/v1beta/openai/images/generations');
      expect(seen.headers['Authorization'], 'Bearer $_fakeKey');
      final j = jsonDecode(body) as Map<String, dynamic>;
      expect(j['model'], 'gemini-3.1-flash-lite-image');
      expect(j['n'], 1);
      expect(j['response_format'], 'b64_json');
      expect(j['size'], '1024x1024');
      expect(j['prompt'], RemoteCompanionGenerator.archetypePrompt(g.species));
      expect(body.contains(base64.encode(_jpeg)), isFalse, reason: 'the selfie is not uploaded to Gemini');
      expect(g.isMock, isFalse);
      expect(g.portraitPng, png);
      expect(g.notice, contains('not sent'));
    });

    test('portraits: archetype prompts are original, per species', () {
      final prompts = {for (final sp in CompanionSpecies.values) RemoteCompanionGenerator.archetypePrompt(sp)};
      expect(prompts.length, CompanionSpecies.values.length);
      for (final p in prompts) {
        expect(p, contains('Original'));
        expect(p.toLowerCase(), isNot(contains('wisemeal')));
      }
    });

    for (final code in [400, 403, 429]) {
      test('portraits: free-tier key refused ($code) → demo companion + clear paid-plan notice (not silent)', () async {
        final client = MockClient.streaming((req, stream) async {
          await stream.drain<void>();
          return http.StreamedResponse(Stream.value(utf8.encode('{"error":{"message":"image generation is not available on the free tier"}}')), code);
        });
        final g = await RemoteCompanionGenerator(baseUrl: gemini, apiKey: _fakeKey, model: 'gemini-3.1-flash-lite-image', client: client).generate(_jpeg, _fp);
        expect(g.isMock, isTrue);
        expect(g.portraitPng, isNull);
        expect(g.notice, allOf(contains('paid Gemini API plan'), contains('$code')));
      });
    }

    test('portraits: Gemini 401 (bad key) still throws; OpenAI 403 still throws (no silent fallback there)', () async {
      http.Client c(int code) => MockClient.streaming((req, stream) async {
            await stream.drain<void>();
            return http.StreamedResponse(Stream.value(utf8.encode('{"error":{"message":"nope"}}')), code);
          });
      await expectLater(RemoteCompanionGenerator(baseUrl: gemini, apiKey: 'k', model: 'm', client: c(401)).generate(_jpeg, _fp), throwsStateError);
      await expectLater(RemoteCompanionGenerator(baseUrl: 'https://api.openai.com/v1', apiKey: 'k', model: 'm', client: c(403)).generate(_jpeg, _fp), throwsStateError);
    });

    test('routing per provider: OpenAI/other → /images/edits (multipart); Gemini → /images/generations', () {
      expect(RemoteCompanionGenerator(baseUrl: 'https://api.openai.com/v1', apiKey: 'k', model: 'gpt-image-1').usesGenerations, isFalse);
      expect(RemoteCompanionGenerator(baseUrl: 'https://llm.example/v1', apiKey: 'k', model: 'm').usesGenerations, isFalse);
      expect(RemoteCompanionGenerator(baseUrl: gemini, apiKey: 'k', model: 'm').usesGenerations, isTrue);
      expect(RemoteCompanionGenerator(baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai', apiKey: 'k', model: 'm').buildGenerationRequest(CompanionSpecies.mage).url.toString(),
          'https://generativelanguage.googleapis.com/v1beta/openai/images/generations');
    });

    test('no key → demo mock for both features through the providers (Gemini defaults)', () async {
      SharedPreferences.setMockInitialValues({});
      final p = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(p)]);
      addTearDown(c.dispose);
      expect(c.read(settingsProvider).aiBaseUrl, gemini);
      expect(c.read(estimatorProvider), isA<MockFoodEstimator>());
      expect(c.read(companionGeneratorProvider), isA<MockCompanionGenerator>());
    });

    test('with a key: Gemini defaults flow into the real estimator and the real generator', () async {
      SharedPreferences.setMockInitialValues({'aiApiKey': _fakeKey});
      final p = await SharedPreferences.getInstance();
      late http.BaseRequest seen;
      final client = MockClient.streaming((req, stream) async {
        seen = req;
        await stream.drain<void>();
        return http.StreamedResponse(Stream.value(utf8.encode(jsonEncode({'choices': [{'message': {'content': jsonEncode(_salad)}}]}))), 200);
      });
      final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(p), aiHttpClientProvider.overrideWithValue(client)]);
      addTearDown(c.dispose);
      await c.read(estimatorProvider).estimate(_jpeg, _fp);
      expect(seen.url.toString(), 'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions');
      final g = c.read(companionGeneratorProvider) as RemoteCompanionGenerator;
      expect(g.usesGenerations, isTrue);
      expect(g.model, 'gemini-3.1-flash-lite-image');
    });

    test('upgrade: untouched old OpenAI defaults saved by earlier builds move to Gemini; a real OpenAI setup is kept', () async {
      SharedPreferences.setMockInitialValues({'aiBaseUrl': 'https://api.openai.com/v1', 'aiModel': 'gpt-4o', 'aiApiKey': ''});
      var p = await SharedPreferences.getInstance();
      final up = UserSettings.load(p);
      expect([up.aiBaseUrl, up.aiModel, up.aiImageModel], [kGeminiBaseUrl, kGeminiVisionModel, kGeminiImageModel]);
      await up.save(p);
      // after one save the marker is set: choosing OpenAI on purpose (no key yet) now sticks
      await up.copyWith(aiBaseUrl: 'https://api.openai.com/v1', aiModel: 'gpt-4o', aiImageModel: 'gpt-image-1').save(p);
      expect(UserSettings.load(p).aiBaseUrl, 'https://api.openai.com/v1');
      SharedPreferences.setMockInitialValues({'aiBaseUrl': 'https://api.openai.com/v1', 'aiModel': 'gpt-4o', 'aiApiKey': _fakeKey});
      p = await SharedPreferences.getInstance();
      expect(UserSettings.load(p).aiBaseUrl, 'https://api.openai.com/v1', reason: 'user with a key keeps OpenAI');
    });
  });

  group('URL building and redirects', () {
    const good = 'https://generativelanguage.googleapis.com/v1beta/openai';

    test('endpoint(): exactly one slash, with or without a trailing slash on the base', () {
      for (final base in ['$good/', good, '$good//', '  $good/  ', '$good/chat/completions', '$good/models/', 'generativelanguage.googleapis.com/v1beta/openai/', 'http://generativelanguage.googleapis.com/v1beta/openai/']) {
        for (final path in ['chat/completions', '/chat/completions', 'images/generations', 'models', 'images/edits']) {
          final u = AiHttp.endpoint(base, path).toString();
          expect(u, '$good/${path.replaceAll(RegExp(r'^/+'), '')}', reason: 'base "$base" path "$path"');
          expect(u.substring(8).contains('//'), isFalse, reason: 'no double slash in $u');
        }
      }
      expect(AiHttp.endpoint('https://api.openai.com/v1/', 'chat/completions').toString(), 'https://api.openai.com/v1/chat/completions');
      expect(AiHttp.endpoint('http://localhost:11434/v1', 'chat/completions').toString(), 'http://localhost:11434/v1/chat/completions');
      expect(kGeminiBaseUrl.endsWith('/'), isTrue, reason: 'the default keeps its trailing slash');
    });

    test('Google web pages (AI Studio) are mapped to the Gemini API address and flagged in Settings', () {
      for (final u in ['https://aistudio.google.com/apikey', 'https://aistudio.google.com/', 'https://ai.google.dev/gemini-api/docs', 'aistudio.google.com']) {
        expect(AiHttp.endpoint(u, 'chat/completions').toString(), '$good/chat/completions', reason: u);
        expect(AiHttp.baseUrlProblem(u), contains('Google web page'));
      }
      expect(AiHttp.baseUrlProblem(kGeminiBaseUrl), isNull);
      expect(AiHttp.baseUrlProblem('https://api.openai.com/v1'), isNull);
      expect(AiHttp.baseUrlProblem(''), isNotNull);
      expect(const UserSettings(aiBaseUrl: 'https://aistudio.google.com/apikey').aiConfigured, isFalse, reason: 'still needs a key');
    });

    for (final base in [kGeminiBaseUrl, 'https://generativelanguage.googleapis.com/v1beta/openai']) {
      test('vision call URL is exact for base "$base"; requests do not follow redirects', () async {
        late http.Request seen;
        final client = MockClient((req) async {
          seen = req;
          return http.Response(_chatReply(_salad), 200);
        });
        await RemoteFoodEstimator(baseUrl: base, model: 'gemini-3.8-flash', apiKey: _fakeKey, client: client).estimate(_jpeg, _fp);
        expect(seen.url.toString(), 'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions');
        expect(seen.followRedirects, isFalse);
      });

      test('portrait URL is exact for base "$base"', () async {
        late http.BaseRequest seen;
        final client = MockClient.streaming((req, stream) async {
          seen = req;
          await stream.drain<void>();
          return http.StreamedResponse(Stream.value(utf8.encode('{"data":[{"b64_json":"iVBORw=="}]}')), 200);
        });
        await RemoteCompanionGenerator(baseUrl: base, apiKey: _fakeKey, model: 'm', client: client).generate(_jpeg, _fp);
        expect(seen.url.toString(), 'https://generativelanguage.googleapis.com/v1beta/openai/images/generations');
      });

      test('Test connection URL is exact for base "$base"', () async {
        late http.Request seen;
        final client = MockClient((r) async {
          seen = r;
          return http.Response('{"data":[]}', 200);
        });
        expect(await AiHttp.testConnection(base, _fakeKey, client: client), startsWith('Connected'));
        expect(seen.url.toString(), 'https://generativelanguage.googleapis.com/v1beta/openai/models');
        expect(seen.followRedirects, isFalse);
      });
    }

    test('a pasted AI Studio page address still reaches the real endpoint', () async {
      late http.Request seen;
      final client = MockClient((req) async {
        seen = req;
        return http.Response(_chatReply(_salad), 200);
      });
      await RemoteFoodEstimator(baseUrl: 'https://aistudio.google.com/apikey', model: 'gemini-3.8-flash', apiKey: _fakeKey, client: client).estimate(_jpeg, _fp);
      expect(seen.url.toString(), 'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions');
    });

    test('a 302 from a wrong host is NOT followed (key stays put) and becomes a clear message', () async {
      var calls = 0;
      final client = MockClient((req) async {
        calls++;
        return http.Response('', 302, headers: {'location': 'https://accounts.google.com/ServiceLogin?x=1'});
      });
      await expectLater(
          RemoteFoodEstimator(baseUrl: 'https://my-gateway.example/v1', model: 'm', apiKey: _fakeKey, client: client).estimate(_jpeg, _fp),
          throwsA(isA<StateError>().having(
              (e) => e.message, 'message', allOf(contains('HTTP 302'), contains('redirected to accounts.google.com'), contains('Settings → AI'), contains(kGeminiBaseUrl)))));
      expect(calls, 1, reason: 'no redirect loop, no second request');
    });

    test('302 on portraits and on Test connection give the same clear message (no silent fallback)', () async {
      http.Client redirect() => MockClient.streaming((req, stream) async {
            await stream.drain<void>();
            return http.StreamedResponse(const Stream.empty(), 302, headers: {'location': 'https://accounts.google.com/x'});
          });
      await expectLater(
          RemoteCompanionGenerator(baseUrl: kGeminiBaseUrl, apiKey: 'k', model: 'm', client: redirect()).generate(_jpeg, _fp),
          throwsA(isA<StateError>().having((e) => e.message, 'message', contains('redirected'))));
      final msg = await AiHttp.testConnection('https://my-gateway.example/v1', 'k',
          client: MockClient((r) async => http.Response('', 302, headers: {'location': 'https://accounts.google.com/x'})));
      expect(msg, allOf(contains('HTTP 302'), contains('redirected')));
    });

    test("Gemini's array-wrapped error body is shown (it used to be dropped)", () async {
      final client = MockClient((_) async => http.Response('[{"error":{"code":400,"message":"Please pass a valid API key","status":"INVALID_ARGUMENT"}}]', 400));
      await expectLater(
          RemoteFoodEstimator(baseUrl: kGeminiBaseUrl, model: 'gemini-3.8-flash', apiKey: 'bad', client: client).estimate(_jpeg, _fp),
          throwsA(isA<StateError>().having((e) => e.message, 'message', allOf(contains('HTTP 400'), contains('Please pass a valid API key')))));
    });
  });

  group('retry with back-off (transient failures only)', () {
    late List<Duration> waits;
    setUp(() {
      waits = [];
      AiHttp.delay = (d) async => waits.add(d);
    });

    const overload = '[{"error":{"code":503,"message":"This model is currently experiencing high demand. Spikes in demand are usually temporary. Please try again later.","status":"UNAVAILABLE"}}]';
    const okBody = '{"choices":[{"message":{"role":"assistant","content":"{\\"dish_name\\":\\"Chicken Caesar salad\\",\\"portion\\":\\"1 bowl\\",\\"calories\\":410,\\"protein_g\\":32.5,\\"carbs_g\\":14,\\"fat_g\\":25}"}}]}';

    /// Answers with [codes] in order (an int = HTTP status, an Object = thrown error); the last entry repeats.
    (http.Client, List<String>) script(List<Object> steps, {Map<String, String> headers = const {}, String? ok}) {
      final urls = <String>[];
      var i = 0;
      final c = MockClient.streaming((req, stream) async {
        await stream.drain<void>();
        urls.add(req.url.toString());
        final step = steps[min(i, steps.length - 1)];
        i++;
        if (step is! int) throw step;
        final body = step == 200 ? (ok ?? okBody) : (step == 503 ? overload : '{"error":{"message":"nope $step"}}');
        return http.StreamedResponse(Stream.value(utf8.encode(body)), step, headers: headers);
      });
      return (c, urls);
    }

    RemoteFoodEstimator est(http.Client c) => RemoteFoodEstimator(baseUrl: kGeminiBaseUrl, model: 'gemini-3.8-flash', apiKey: _fakeKey, client: c);
    RemoteCompanionGenerator gen(http.Client c, {String base = kGeminiBaseUrl}) => RemoteCompanionGenerator(baseUrl: base, apiKey: _fakeKey, model: 'm', client: c);
    final pngBody = jsonEncode({'data': [{'b64_json': base64.encode(_jpeg)}]});

    for (final code in [503, 429, 500, 502, 504]) {
      test('photo: HTTP $code then 200 → retried once and succeeds', () async {
        final (c, urls) = script([code, 200]);
        final r = await est(c).estimate(_jpeg, _fp);
        expect(r.calories, 410);
        expect(urls.length, 2);
        expect(urls.toSet(), {'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions'});
        expect(waits.length, 1);
      });

      test('portrait: HTTP $code twice, then 200 → succeeds on the 3rd attempt', () async {
        final (c, urls) = script([code, code, 200], ok: pngBody);
        final g = await gen(c, base: 'https://api.openai.com/v1').generate(_jpeg, _fp);
        expect(g.isMock, isFalse);
        expect(urls.length, 3);
        expect(urls.every((u) => u == 'https://api.openai.com/v1/images/edits'), isTrue, reason: 'multipart request rebuilt for each attempt');
        expect(waits.length, 2);
      });
    }

    test('photo: transient network errors (timeout, connection reset, client exception) are retried', () async {
      for (final err in <Object>[TimeoutException('t'), const SocketException('Connection reset by peer'), http.ClientException('Connection closed')]) {
        waits.clear();
        final (c, urls) = script([err, 200]);
        final r = await est(c).estimate(_jpeg, _fp);
        expect(r.calories, 410, reason: '$err');
        expect(urls.length, 2, reason: '$err');
      }
    });

    test('photo: network errors on every attempt → 3 attempts, then the clear "could not reach" message', () async {
      final (c, urls) = script([const SocketException('Connection reset by peer')]);
      await expectLater(est(c).estimate(_jpeg, _fp), throwsA(isA<StateError>().having((e) => e.message, 'm', contains('could not reach the AI server'))));
      expect(urls.length, 3);
      expect(waits.length, 2);
    });

    test('photo: 503 on every attempt → exactly 3 attempts, then the clear 503 message with the Google text', () async {
      final (c, urls) = script([503]);
      await expectLater(
          est(c).estimate(_jpeg, _fp),
          throwsA(isA<StateError>().having((e) => e.message, 'm', allOf(startsWith('Photo analysis failed (HTTP 503)'), contains('currently experiencing high demand')))));
      expect(urls.length, 3);
      expect(waits.length, 2);
    });

    test('portrait (OpenAI route): 503 on every attempt → 3 attempts, then the clear 503 message', () async {
      final (c, urls) = script([503]);
      await expectLater(gen(c, base: 'https://api.openai.com/v1').generate(_jpeg, _fp),
          throwsA(isA<StateError>().having((e) => e.message, 'm', allOf(contains('Portrait generation failed (HTTP 503)'), contains('high demand')))));
      expect(urls.length, 3);
    });

    test('portrait (Gemini route): 503 is retried; a final 503 is an error, not the paid-plan demo fallback', () async {
      final (c, urls) = script([503]);
      await expectLater(gen(c).generate(_jpeg, _fp), throwsA(isA<StateError>().having((e) => e.message, 'm', contains('HTTP 503'))));
      expect(urls.length, 3);
      expect(urls.first, 'https://generativelanguage.googleapis.com/v1beta/openai/images/generations');
    });

    for (final code in [400, 401, 403, 404, 301, 302, 307]) {
      test('photo + portrait: HTTP $code fails fast (1 request, no wait)', () async {
        final (c1, u1) = script([code]);
        await expectLater(est(c1).estimate(_jpeg, _fp), throwsStateError);
        expect(u1.length, 1);
        final (c2, u2) = script([code]);
        await expectLater(gen(c2, base: 'https://api.openai.com/v1').generate(_jpeg, _fp), throwsStateError);
        expect(u2.length, 1);
        expect(waits, isEmpty);
      });
    }

    test('back-off: exponential ≈0.5 s then ≈1.5 s, each with up to 25 % jitter', () async {
      final (c, _) = script([503]);
      await expectLater(est(c).estimate(_jpeg, _fp), throwsStateError);
      expect(waits.length, 2);
      expect(waits[0].inMilliseconds, inInclusiveRange(500, 625));
      expect(waits[1].inMilliseconds, inInclusiveRange(1500, 1875));
    });

    test('Retry-After (seconds) is honoured and capped at 10 s', () async {
      final (c1, _) = script([503, 200], headers: {'retry-after': '2'});
      await est(c1).estimate(_jpeg, _fp);
      expect(waits, [const Duration(seconds: 2)]);
      waits.clear();
      final (c2, _) = script([429, 200], headers: {'retry-after': '120'});
      await est(c2).estimate(_jpeg, _fp);
      expect(waits, [const Duration(seconds: 10)]);
    });

    test('Retry-After as an HTTP date is honoured and capped; garbage falls back to back-off', () {
      final now = DateTime.utc(2026, 12, 10, 10, 0, 0);
      final soon = HttpDate.format(now.add(const Duration(seconds: 4)));
      final late = HttpDate.format(now.add(const Duration(minutes: 5)));
      expect(AiHttp.retryDelay(0, retryAfter: late).inSeconds, lessThanOrEqualTo(10), reason: 'a future HTTP date is capped at 10 s');
      expect(AiHttp.parseRetryAfter(soon, now: now), const Duration(seconds: 4));
      expect(AiHttp.parseRetryAfter(late, now: now), const Duration(minutes: 5));
      expect(AiHttp.parseRetryAfter('soon-ish'), isNull);
      expect(AiHttp.retryDelay(0, retryAfter: 'soon-ish', random: Random(1)).inMilliseconds, inInclusiveRange(500, 625));
      expect(AiHttp.retryDelay(1, retryAfter: '0'), Duration.zero);
    });

    test('Test connection stays a single quick attempt even on 503', () async {
      final (c, urls) = script([503]);
      final msg = await AiHttp.testConnection(kGeminiBaseUrl, _fakeKey, client: c);
      expect(msg, contains('503'));
      expect(urls.length, 1);
      expect(waits, isEmpty);
    });
  });

  group('test connection', () {
    test('GET {base}/models with the key; reports success / 401 without billing anything', () async {
      late http.Request seen;
      final ok = MockClient((r) async {
        seen = r;
        return http.Response('{"data":[]}', 200);
      });
      expect(await AiHttp.testConnection('https://h/v1/', _fakeKey, client: ok), startsWith('Connected'));
      expect(seen.method, 'GET');
      expect(seen.url.toString(), 'https://h/v1/models');
      expect(seen.headers['Authorization'], 'Bearer $_fakeKey');
      final bad = MockClient((r) async => http.Response('{"error":{"message":"nope"}}', 401));
      expect(await AiHttp.testConnection('https://h/v1', 'x', client: bad), allOf(contains('401'), contains('API key')));
    });
  });

  group('Add food screen, real mode (full UI path: settings → provider → estimator → screen)', () {
    late Uint8List photo;
    setUpAll(() => photo = File('test/assets_sample.jpg').readAsBytesSync());

    Future<(AppDatabase, SharedPreferences)> boot(Map<String, Object> ai) async {
      SharedPreferences.setMockInitialValues({});
      final db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      final prefs = await SharedPreferences.getInstance();
      final base = const UserSettings(onboardingSeen: true, userId: 1, goalsConfigured: true, isPro: true);
      await base.copyWith(
        aiApiKey: ai['key'] as String?,
        aiBaseUrl: ai['base'] as String?,
        aiModel: ai['model'] as String?,
      ).save(prefs);
      return (db, prefs);
    }

    Future<void> pump(WidgetTester t, AppDatabase db, SharedPreferences prefs, http.Client client) async {
      t.view.physicalSize = const Size(1080, 2340);
      t.view.devicePixelRatio = 2.625;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
          aiHttpClientProvider.overrideWithValue(client),
          routerProvider.overrideWith((ref) => buildRouter(ref, initialLocation: '/log?day=${todayEpochDay()}')),
          photoPickerProvider.overrideWithValue((_) async => photo),
        ],
        child: const BitelyApp(),
      ));
      await settle(t);
    }

    testWidgets('key set: hits the configured endpoint, shows "AI estimate", no Demo banner', (t) async {
      late (AppDatabase, SharedPreferences) b;
      await t.runAsync(() async => b = await boot({'key': _fakeKey, 'base': 'https://llm.example/v1', 'model': 'gpt-4o'}));
      final urls = <String>[];
      final client = MockClient((req) async {
        urls.add(req.url.toString());
        return http.Response(_chatReply(_salad), 200);
      });
      await pump(t, b.$1, b.$2, client);
      expect(find.byType(LogScreen), findsOneWidget);
      expect(find.text('Demo mode'), findsNothing);
      await t.tap(find.text('Take photo'));
      await settle(t);
      expect(urls, ['https://llm.example/v1/chat/completions']);
      expect(find.text('AI estimate'), findsOneWidget);
      expect(find.text('Demo estimate'), findsNothing);
      expect(find.text('Chicken Caesar salad'), findsWidgets);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(b.$1.close);
    });

    testWidgets('key set but the call fails: error text shown, NO mock estimate', (t) async {
      late (AppDatabase, SharedPreferences) b;
      await t.runAsync(() async => b = await boot({'key': _fakeKey, 'base': 'https://llm.example/v1', 'model': 'gpt-4o'}));
      final client = MockClient((_) async => http.Response('{"error":{"message":"You exceeded your current quota"}}', 429));
      await pump(t, b.$1, b.$2, client);
      await t.tap(find.text('Take photo'));
      await settle(t);
      expect(find.textContaining('429'), findsOneWidget);
      expect(find.textContaining('exceeded your current quota'), findsOneWidget);
      expect(find.text('Demo estimate'), findsNothing);
      expect(find.text('AI estimate'), findsNothing);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(b.$1.close);
    });

    testWidgets('no key: demo banner + mock estimate, zero HTTP calls', (t) async {
      late (AppDatabase, SharedPreferences) b;
      await t.runAsync(() async => b = await boot({}));
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      });
      await pump(t, b.$1, b.$2, client);
      expect(find.text('Demo mode'), findsOneWidget);
      await t.tap(find.text('Take photo'));
      await settle(t);
      expect(find.text('Demo estimate'), findsOneWidget);
      expect(calls, 0);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(b.$1.close);
    });
  });
}
