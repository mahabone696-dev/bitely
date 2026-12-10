import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../data/settings.dart' show isGeminiUrl, isOpenAiUrl;

/// Shared helpers for the two real-AI calls (photo → calories, selfie → portrait).
/// Provider-agnostic: anything that speaks the OpenAI REST shape works. Nothing here knows a key; the key comes
/// from Settings → AI at call time and is only ever sent as `Authorization: Bearer …` to the configured base URL.
class AiHttp {
  /// `https://host/v1/` → `https://host/v1`.
  static String base(String url) {
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  /// Provider detection by host. Gemini's OpenAI-compatible layer has no `/images/edits`, only `/images/generations`.
  static bool isOpenAiHost(String url) => isOpenAiUrl(url);
  static bool isGeminiHost(String url) => isGeminiUrl(url);

  /// A clear, user-facing message for a non-2xx answer.
  static StateError httpError(String what, http.Response r) {
    String? msg;
    try {
      final o = jsonDecode(r.body);
      final e = o is Map ? o['error'] : null;
      msg = e is Map ? e['message']?.toString() : (e is String ? e : (o is Map ? o['message']?.toString() : null));
    } catch (_) {}
    final hint = switch (r.statusCode) {
      401 => ' Check the API key in Settings → AI.',
      403 => ' The key may not have access to this model (image models usually need a paid plan or account verification).',
      404 => ' Check the base URL and the model name in Settings → AI.',
      429 => ' Rate limit or quota reached on your AI account.',
      _ => '',
    };
    return StateError('$what failed (HTTP ${r.statusCode})${msg != null && msg.isNotEmpty ? ': $msg' : ''}.$hint');
  }

  /// Turns transport failures into readable messages; passes everything else through.
  static Object friendly(String what, Object e) {
    if (e is TimeoutException) return StateError('$what timed out. Check your connection or try again.');
    if (e is SocketException || e is http.ClientException || e is HandshakeException) {
      return StateError('$what could not reach the AI server. Check the base URL in Settings → AI and your connection.');
    }
    return e;
  }

  /// Free connectivity/auth check: `GET {base}/models`. Returns a one-line human result. Never bills anything.
  static Future<String> testConnection(String baseUrl, String apiKey, {http.Client? client}) async {
    final c = client ?? http.Client();
    try {
      final r = await c
          .get(Uri.parse('${base(baseUrl)}/models'), headers: {if (apiKey.trim().isNotEmpty) 'Authorization': 'Bearer ${apiKey.trim()}'})
          .timeout(const Duration(seconds: 20));
      if (r.statusCode >= 200 && r.statusCode < 300) return 'Connected: the server accepted your key.';
      if (r.statusCode == 404) return 'Reached the server, but it has no /models list (that can be fine). Try a photo to confirm.';
      return httpError('Connection test', r).message;
    } catch (e) {
      final f = friendly('Connection test', e);
      return f is StateError ? f.message : '$f';
    } finally {
      if (client == null) c.close();
    }
  }
}
