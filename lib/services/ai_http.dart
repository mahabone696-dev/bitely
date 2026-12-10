import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../data/settings.dart' show isGeminiUrl, isOpenAiUrl, kGeminiBaseUrl;

/// Shared helpers for the two real-AI calls (photo → calories, selfie → portrait).
/// Provider-agnostic: anything that speaks the OpenAI REST shape works. Nothing here knows a key; the key comes
/// from Settings → AI at call time and is only ever sent as `Authorization: Bearer …` to the configured base URL.
class AiHttp {
  /// Google web pages people paste by mistake (for example the AI Studio "get API key" page). They answer API calls with a
  /// 302 to a Google sign-in page, never with JSON. They are mapped to the real Gemini API address.
  static const _googleWebHosts = {'aistudio.google.com', 'ai.google.dev', 'makersuite.google.com', 'console.cloud.google.com', 'google.com', 'www.google.com'};
  static const _endpointSuffixes = ['chat/completions', 'images/generations', 'images/edits', 'models'];

  /// Cleans a base URL typed or pasted into Settings:
  ///  * trims, adds `https://` when missing and upgrades `http://` for Gemini/OpenAI hosts,
  ///  * drops query/fragment, collapses `//` in the path and removes trailing slashes,
  ///  * strips a pasted endpoint such as `/chat/completions`,
  ///  * maps Google web pages (aistudio.google.com …) to the Gemini API address.
  /// `https://host/v1/` and `https://host/v1` both give `https://host/v1`.
  static String base(String url) {
    var u = url.trim();
    if (u.isEmpty) return '';
    if (!u.contains('://')) u = 'https://$u';
    final uri = Uri.tryParse(u);
    if (uri == null || uri.host.isEmpty) return u.replaceAll(RegExp(r'/+$'), '');
    if (_googleWebHosts.contains(uri.host.toLowerCase())) return base(kGeminiBaseUrl);
    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    for (final suf in _endpointSuffixes) {
      final parts = suf.split('/');
      if (segs.length >= parts.length && segs.sublist(segs.length - parts.length).join('/') == parts.join('/')) {
        segs.removeRange(segs.length - parts.length, segs.length);
        break;
      }
    }
    final scheme = (uri.scheme == 'http' && (isGeminiUrl(uri.host) || isOpenAiUrl(uri.host))) ? 'https' : uri.scheme;
    return Uri(scheme: scheme, host: uri.host, port: uri.hasPort ? uri.port : null, pathSegments: segs).toString();
  }

  /// `{base}/{path}` with exactly one slash between them, whatever the base looks like.
  /// Gemini: `…/v1beta/openai/` + `chat/completions` → `https://generativelanguage.googleapis.com/v1beta/openai/chat/completions`.
  static Uri endpoint(String baseUrl, String path) {
    final b = base(baseUrl);
    final p = path.replaceAll(RegExp(r'^/+'), '');
    return Uri.parse('$b/$p');
  }

  /// A problem with the base URL worth telling the user about before any call is made (null = looks fine).
  static String? baseUrlProblem(String url) {
    final u = url.trim();
    if (u.isEmpty) return 'Enter the API address (the Gemini button fills it in).';
    final uri = Uri.tryParse(u.contains('://') ? u : 'https://$u');
    if (uri == null || uri.host.isEmpty || !uri.host.contains('.') && uri.host != 'localhost') return 'This does not look like a web address.';
    if (_googleWebHosts.contains(uri.host.toLowerCase())) {
      return 'That is a Google web page, not the API address. KCALORA will use $kGeminiBaseUrl instead.';
    }
    return null;
  }

  /// Provider detection by host. Gemini's OpenAI-compatible layer has no `/images/edits`, only `/images/generations`.
  static bool isOpenAiHost(String url) => isOpenAiUrl(url);
  static bool isGeminiHost(String url) => isGeminiUrl(url);

  /// POST/GET without following redirects. A redirect from an API endpoint means the address is wrong (a web page), and
  /// following it would also re-send the API key to another host. The caller turns 3xx into a clear message.
  static Future<http.Response> send(http.Client client, String method, Uri uri,
      {Map<String, String> headers = const {}, String? body, Duration timeout = const Duration(seconds: 60)}) async {
    final req = http.Request(method, uri)
      ..followRedirects = false
      ..headers.addAll(headers);
    if (body != null) req.body = body;
    return http.Response.fromStream(await client.send(req).timeout(timeout));
  }

  /// A clear, user-facing message for a non-2xx answer.
  static StateError httpError(String what, http.Response r) {
    if (r.statusCode >= 300 && r.statusCode < 400) {
      final loc = r.headers['location'];
      final host = loc == null ? null : Uri.tryParse(loc)?.host;
      return StateError('$what failed (HTTP ${r.statusCode}): the server redirected to ${host == null || host.isEmpty ? 'another page' : host} '
          'instead of answering. The API base URL in Settings → AI is probably a web page. Tap the Gemini or OpenAI button to reset it '
          '(Gemini: $kGeminiBaseUrl).');
    }
    String? msg;
    try {
      var o = jsonDecode(r.body);
      if (o is List && o.isNotEmpty) o = o.first; // Gemini wraps errors in a JSON array: [{"error":{…}}]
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
      final r = await send(c, 'GET', endpoint(baseUrl, 'models'),
          headers: {if (apiKey.trim().isNotEmpty) 'Authorization': 'Bearer ${apiKey.trim()}'}, timeout: const Duration(seconds: 20));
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
