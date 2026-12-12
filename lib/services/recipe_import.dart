import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// A recipe pulled out of a web page. Nutrition is per serving and only present if the page lists it.
class ImportedRecipe {
  final String name;
  final int servings;
  final List<String> ingredients;
  final int? caloriesPerServing;
  final double? proteinPerServing, carbsPerServing, fatPerServing;
  final String sourceUrl;
  const ImportedRecipe(this.name, this.servings, this.ingredients, this.caloriesPerServing, this.proteinPerServing,
      this.carbsPerServing, this.fatPerServing, this.sourceUrl);
}

class RecipeImportError implements Exception {
  const RecipeImportError(this.message);
  final String message;
  factory RecipeImportError.invalidUrl() =>
      const RecipeImportError("That doesn't look like a web address. Paste a full link starting with https://");
  factory RecipeImportError.network(String detail) =>
      RecipeImportError("Couldn't reach the page ($detail). Check your connection and try again, or add the recipe manually.");
  factory RecipeImportError.http(int code) =>
      RecipeImportError('The site answered with error $code. Some sites block apps; you can add this recipe manually.');
  factory RecipeImportError.noRecipe() => const RecipeImportError(
      'No recipe data found on that page. It may not publish structured recipe info, so add it manually.');
  @override
  String toString() => message;
}

/// Extracts schema.org/Recipe data from `<script type="application/ld+json">` blocks. Pure and unit-testable.
class RecipeJsonLd {
  static final _script =
      RegExp(r'''<script[^>]*type\s*=\s*["']application/ld\+json["'][^>]*>(.*?)</script>''', dotAll: true, caseSensitive: false);

  static ImportedRecipe? parse(String html, String url) {
    for (final m in _script.allMatches(html)) {
      var raw = m.group(1)!.trim();
      if (raw.startsWith('<!--')) raw = raw.substring(4);
      if (raw.endsWith('-->')) raw = raw.substring(0, raw.length - 3);
      Object? root;
      try {
        root = jsonDecode(raw.trim());
      } catch (_) {
        continue;
      }
      final r = _find(root);
      if (r == null) continue;
      final out = _toImported(r, url);
      if (out != null) return out;
    }
    return null;
  }

  static bool _isRecipe(Map o) {
    final t = o['@type'];
    if (t is String) return t.toLowerCase() == 'recipe' || t.endsWith('/Recipe');
    if (t is List) return t.any((x) => '$x'.toLowerCase() == 'recipe');
    return false;
  }

  static Map? _find(Object? node) {
    if (node is Map) {
      if (_isRecipe(node)) return node;
      return _find(node['@graph']) ?? _find(node['mainEntity']);
    }
    if (node is List) {
      for (final n in node) {
        final r = _find(n);
        if (r != null) return r;
      }
    }
    return null;
  }

  static ImportedRecipe? _toImported(Map o, String url) {
    final name = clean('${o['name'] ?? ''}');
    if (name.isEmpty) return null;
    final ing = o['recipeIngredient'] ?? o['ingredients'];
    final ingredients = ing is List
        ? ing.map((e) => clean('$e')).where((s) => s.isNotEmpty).toList()
        : ing is String
            ? ing.split('\n').map(clean).where((s) => s.isNotEmpty).toList()
            : <String>[];
    final n = o['nutrition'] is Map ? o['nutrition'] as Map : null;
    String? f(String k) => n == null || n[k] == null ? null : '${n[k]}';
    return ImportedRecipe(name, parseYield(o['recipeYield']), ingredients, number(f('calories'))?.round(),
        number(f('proteinContent')), number(f('carbohydrateContent')), number(f('fatContent')), url);
  }

  static int parseYield(Object? v) {
    String? s;
    if (v is List) {
      s = v.map((e) => '$e').where((e) => number(e) != null).firstOrNull;
    } else if (v != null) {
      s = '$v';
    }
    final n = number(s);
    return n == null ? 1 : n.round().clamp(1, 100);
  }

  /// First number in a string like "250 kcal" or "12.5 g".
  static double? number(String? s) {
    if (s == null) return null;
    final m = RegExp(r'\d+(?:[.,]\d+)?').firstMatch(s);
    return m == null ? null : double.tryParse(m.group(0)!.replaceAll(',', '.'));
  }

  static String clean(String s) => s
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#039;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ')
      .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.tryParse(m.group(1)!) ?? 32))
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

class RecipeImporter {
  RecipeImporter([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;

  static const maxPageBytes = 4 * 1024 * 1024;

  Future<ImportedRecipe> import(String rawUrl) async {
    var url = rawUrl.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) url = 'https://$url';
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.host.contains('.') || url.contains(' ')) throw RecipeImportError.invalidUrl();
    http.Response resp;
    try {
      resp = await _client.get(uri, headers: {
        'User-Agent':
            'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124 Mobile Safari/537.36 KCALORA/0.1',
        'Accept': 'text/html,application/xhtml+xml',
      }).timeout(const Duration(seconds: 25));
    } on SocketException {
      throw RecipeImportError.network('no internet or unknown site');
    } on TimeoutException {
      throw RecipeImportError.network('timed out');
    } on http.ClientException catch (e) {
      throw RecipeImportError.network(e.message);
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) throw RecipeImportError.http(resp.statusCode);
    // Recipe pages are well under 2 MB; scanning a huge download (a video, an archive) with the JSON-LD regex would
    // stall the phone. Only the first [maxPageBytes] are parsed (JSON-LD sits in <head> or early in <body>).
    final bytes = resp.bodyBytes.length > maxPageBytes ? resp.bodyBytes.sublist(0, maxPageBytes) : resp.bodyBytes;
    final html = utf8.decode(bytes, allowMalformed: true);
    return RecipeJsonLd.parse(html, url) ?? (throw RecipeImportError.noRecipe());
  }
}
